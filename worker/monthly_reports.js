import { all, safeJson, nowIso } from './db.js';
import { normalizeB2bRole } from './b2b_registrations.js';
import { buildXlsxWorkbook, XLSX_MIME_TYPE } from './xlsx_builder.js';

export const MONTHLY_REPORT_TYPES = [
  { id: 'complete_monthly', label: 'Complete Monthly Master Report (All-in-One)' },
  { id: 'leads_generated', label: 'Monthly Total Leads Generated' },
  { id: 'disbursed_cases', label: 'Monthly Disbursed Cases' },
  { id: 'sanctioned_cases', label: 'Monthly Sanctioned Cases' },
  { id: 'channel_disbursement', label: 'Monthly Disbursement by Channel (DSA, Banker, Connector/Partner)' },
  { id: 'pipeline_funnel', label: 'Monthly Pipeline Status & Loan Product Breakdown' },
  { id: 'employee_performance', label: 'Monthly Employee Calling & Targets Report' },
  { id: 'monthly_registrations', label: 'Monthly New B2B & Customer Registrations' },
];

const MONTH_NAMES = [
  'All Months',
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

export function parseAmountNumber(raw) {
  if (typeof raw === 'number' && Number.isFinite(raw)) return raw;
  const cleaned = String(raw ?? '0').replace(/[^0-9.]/g, '');
  const n = Number(cleaned);
  return Number.isFinite(n) ? n : 0;
}

/**
 * Checks whether an ISO/date string falls into the requested (year, month)
 * window using IST (+05:30) calendar boundaries. `month === 0` matches the entire year.
 */
export function matchesIstMonth(isoValue, year, month) {
  if (!isoValue) return false;
  const dt = new Date(isoValue);
  if (Number.isNaN(dt.getTime())) return false;
  const ist = new Date(dt.getTime() + 330 * 60 * 1000);
  if (ist.getUTCFullYear() !== year) return false;
  if (month > 0 && (ist.getUTCMonth() + 1) !== month) return false;
  return true;
}

export function classifyReferrerChannel(loan, usersById) {
  const rid = String(loan.referrer_id || '').trim();
  const rName = String(loan.referrer_name || '').trim().toLowerCase();
  if (!rid || rid.toLowerCase() === 'direct' || rName.startsWith('direct')) return 'Direct';
  if (rid.toLowerCase() === 'website') return 'Website';
  if (rid.toLowerCase() === 'whatsapp') return 'WhatsApp';
  if (rid.toLowerCase() === 'admin') return 'Admin';

  const u = usersById && usersById.get(rid);
  const rawRole = (u && u.role) ? u.role : '';
  if (rawRole) {
    const norm = normalizeB2bRole(rawRole);
    if (norm === 'dsa') return 'DSA';
    if (norm === 'banker') return 'Banker';
    if (norm === 'customer') return 'Customer';
    return 'Connector / Partner';
  }
  if (rName.includes('(dsa)')) return 'DSA';
  if (rName.includes('(banker)')) return 'Banker';
  if (rName.includes('(connector)') || rName.includes('(partner)') || rName.includes('(builder)') || rName.includes('(broker)')) {
    return 'Connector / Partner';
  }
  if (rName.includes('(customer)')) return 'Customer';
  return 'Other / Direct';
}

function highlightRow(cells) {
  const arr = [...cells];
  arr._highlight = true;
  return arr;
}

function formatDateIst(isoValue) {
  if (!isoValue) return '';
  const dt = new Date(isoValue);
  if (Number.isNaN(dt.getTime())) return String(isoValue);
  const ist = new Date(dt.getTime() + 330 * 60 * 1000);
  const y = ist.getUTCFullYear();
  const m = String(ist.getUTCMonth() + 1).padStart(2, '0');
  const d = String(ist.getUTCDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

export function buildMonthlyReportWorkbook({ reportType, year, month, loans, dailyLeads, referrals, users, targets }) {
  const periodLabel = month > 0 ? `${MONTH_NAMES[month]} ${year}` : `Full Year ${year}`;
  const usersById = new Map();
  for (const u of users || []) {
    if (u && u.id) usersById.set(String(u.id), u);
  }

  const monthLoansCreated = (loans || []).filter((l) => matchesIstMonth(l.submitted_at || l.created_at, year, month));
  const monthDailyLeads = (dailyLeads || []).filter((d) => matchesIstMonth(d.created_at, year, month));
  const monthReferrals = (referrals || []).filter((r) => matchesIstMonth(r.created_at, year, month));
  const monthRegistrations = (users || []).filter((u) => {
    const r = String(u.role || '').trim().toLowerCase();
    if (r === 'admin' || r === 'staff') return false;
    return matchesIstMonth(u.created_at || u.updated_at, year, month);
  });

  const isDisbursedStatus = (s) => {
    const st = String(s || '').trim().toLowerCase();
    return st === 'disbursed' || st === 'partially disbursed' || st === 'disbursed but query pending';
  };
  const isSanctionedStatus = (s) => String(s || '').trim().toLowerCase() === 'sanctioned';

  const monthDisbursedLoans = (loans || []).filter((l) =>
    isDisbursedStatus(l.status) && matchesIstMonth(l.updated_at || l.submitted_at, year, month)
  );
  const monthSanctionedLoans = (loans || []).filter((l) =>
    isSanctionedStatus(l.status) && matchesIstMonth(l.updated_at || l.submitted_at, year, month)
  );

  // Channel disbursement breakdown
  const channelOrder = ['DSA', 'Banker', 'Connector / Partner', 'Customer', 'Direct', 'Website', 'WhatsApp', 'Admin', 'Other / Direct'];
  const channelStats = new Map();
  for (const ch of channelOrder) channelStats.set(ch, { count: 0, volume: 0 });
  const partnerMap = new Map();

  let totalDisbursedVol = 0;
  for (const l of monthDisbursedLoans) {
    const amt = parseAmountNumber(l.loan_amount);
    totalDisbursedVol += amt;
    const ch = classifyReferrerChannel(l, usersById);
    if (!channelStats.has(ch)) channelStats.set(ch, { count: 0, volume: 0 });
    const entry = channelStats.get(ch);
    entry.count += 1;
    entry.volume += amt;

    const u = l.referrer_id ? usersById.get(String(l.referrer_id)) : null;
    const partnerKey = u ? String(u.id) : (String(l.referrer_name || ch).trim() || ch);
    const partnerLabel = u
      ? `${u.name || u.email || u.id}`
      : (String(l.referrer_name || ch).trim() || ch);
    if (!partnerMap.has(partnerKey)) {
      partnerMap.set(partnerKey, {
        partnerId: (u && u.custom_id) ? u.custom_id : '',
        name: partnerLabel,
        channel: ch,
        mobile: (u && u.mobile) ? u.mobile : '',
        cases: 0,
        volume: 0,
      });
    }
    const p = partnerMap.get(partnerKey);
    p.cases += 1;
    p.volume += amt;
  }

  let totalSanctionedVol = 0;
  for (const l of monthSanctionedLoans) totalSanctionedVol += parseAmountNumber(l.loan_amount);

  // Helper sheet builders
  const buildExecutiveSummarySheet = () => {
    const dsaStat = channelStats.get('DSA') || { count: 0, volume: 0 };
    const bankerStat = channelStats.get('Banker') || { count: 0, volume: 0 };
    const connectorStat = channelStats.get('Connector / Partner') || { count: 0, volume: 0 };

    return {
      name: 'Executive Summary',
      headers: ['Metric', 'Period', 'Count / Value', 'Amount (INR)'],
      rows: [
        ['Report Period', periodLabel, nowIso().slice(0, 10), ''],
        ['Total Leads Generated (Pipeline + Daily + Referrals)', periodLabel, monthLoansCreated.length + monthDailyLeads.length + monthReferrals.length, ''],
        ['Loan Pipeline Leads Created', periodLabel, monthLoansCreated.length, Math.round(monthLoansCreated.reduce((s, l) => s + parseAmountNumber(l.loan_amount), 0))],
        ['Daily Calling Leads Added', periodLabel, monthDailyLeads.length, Math.round(monthDailyLeads.reduce((s, l) => s + parseAmountNumber(l.loan_amount), 0))],
        ['Partner Referrals Submitted', periodLabel, monthReferrals.length, Math.round(monthReferrals.reduce((s, r) => s + parseAmountNumber(r.estimated_amount), 0))],
        highlightRow(['Monthly Disbursed Cases (Total)', periodLabel, monthDisbursedLoans.length, Math.round(totalDisbursedVol)]),
        ['Monthly Sanctioned Cases', periodLabel, monthSanctionedLoans.length, Math.round(totalSanctionedVol)],
        ['Disbursement via DSA', periodLabel, dsaStat.count, Math.round(dsaStat.volume)],
        ['Disbursement via Banker', periodLabel, bankerStat.count, Math.round(bankerStat.volume)],
        ['Disbursement via Connector / Partner', periodLabel, connectorStat.count, Math.round(connectorStat.volume)],
        ['New B2B & Customer Registrations', periodLabel, monthRegistrations.length, ''],
      ],
    };
  };

  const buildLeadsGeneratedSheet = () => {
    const rows = [];
    for (const l of monthLoansCreated) {
      rows.push([
        'Loan Pipeline',
        l.lead_id || l.id || '',
        l.full_name || '',
        l.mobile_number || '',
        l.loan_type || '',
        Math.round(parseAmountNumber(l.loan_amount)),
        l.status || 'Pending',
        l.referrer_name || classifyReferrerChannel(l, usersById),
        classifyReferrerChannel(l, usersById),
        l.login_company_name || '',
        formatDateIst(l.submitted_at || l.created_at),
      ]);
    }
    for (const d of monthDailyLeads) {
      rows.push([
        'Daily Leads Desk',
        d.lead_id || d.id || '',
        d.name || '',
        d.mobile_no || '',
        d.loan_type || '',
        Math.round(parseAmountNumber(d.loan_amount)),
        d.status || 'New',
        d.referred_by || 'Direct',
        'Calling Desk',
        d.assigned_to_name || 'Unassigned',
        formatDateIst(d.created_at),
      ]);
    }
    for (const r of monthReferrals) {
      const refUser = r.referrer_id ? usersById.get(String(r.referrer_id)) : null;
      rows.push([
        'App Referral',
        r.lead_id || r.id || '',
        r.friend_name || '',
        r.friend_mobile || '',
        r.loan_type || '',
        Math.round(parseAmountNumber(r.estimated_amount)),
        r.status || 'Invited',
        refUser ? (refUser.name || refUser.email || r.referrer_id) : (r.referrer_id || ''),
        refUser ? normalizeB2bRole(refUser.role).toUpperCase() : 'Partner',
        '',
        formatDateIst(r.created_at),
      ]);
    }
    const totalAmt = rows.reduce((s, r) => s + (typeof r[5] === 'number' ? r[5] : 0), 0);
    rows.push(highlightRow(['TOTAL', '', `${rows.length} Leads`, '', '', Math.round(totalAmt), '', '', '', '', periodLabel]));

    return {
      name: 'Total Leads Generated',
      headers: ['Source', 'Lead ID', 'Customer Name', 'Mobile', 'Loan Type', 'Loan Amount (INR)', 'Status', 'Referrer', 'Channel', 'Bank / Assignee', 'Created Date'],
      rows,
    };
  };

  const buildLoanCasesSheet = (name, casesList) => {
    const rows = casesList.map((l) => {
      const ch = classifyReferrerChannel(l, usersById);
      const extraLogins = Array.isArray(l.additional_company_logins)
        ? l.additional_company_logins
        : safeJson(l.additional_company_logins, []);
      const extraStr = (Array.isArray(extraLogins) && extraLogins.length > 0)
        ? extraLogins.map((e) => `${e.company_name || ''}${e.status ? ` (${e.status})` : ''}`).filter(Boolean).join('; ')
        : '';
      return [
        l.lead_id || l.id || '',
        l.full_name || '',
        l.mobile_number || '',
        l.loan_type || '',
        Math.round(parseAmountNumber(l.loan_amount)),
        l.status || '',
        l.login_company_name || '',
        l.bank_executive_name || '',
        extraStr,
        l.referrer_name || ch,
        ch,
        l.applicant_cibil != null ? Number(l.applicant_cibil) : '',
        formatDateIst(l.submitted_at),
        formatDateIst(l.updated_at || l.submitted_at),
      ];
    });
    const sum = rows.reduce((s, r) => s + (typeof r[4] === 'number' ? r[4] : 0), 0);
    rows.push(highlightRow(['TOTAL', `${casesList.length} Cases`, '', '', Math.round(sum), '', '', '', '', '', '', '', '', periodLabel]));
    return {
      name,
      headers: ['Lead ID', 'Applicant Name', 'Mobile', 'Loan Type', 'Loan Amount (INR)', 'Status', 'Primary Bank / Company', 'Bank Executive', 'Additional Logins', 'Referrer', 'Channel', 'CIBIL', 'Submitted Date', 'Updated Date'],
      rows,
    };
  };

  const buildChannelSummarySheets = () => {
    const summaryRows = [];
    for (const [ch, st] of channelStats.entries()) {
      if (st.count === 0 && !['DSA', 'Banker', 'Connector / Partner', 'Customer', 'Direct'].includes(ch)) continue;
      const sharePct = totalDisbursedVol > 0 ? Number(((st.volume / totalDisbursedVol) * 100).toFixed(2)) : 0;
      summaryRows.push([ch, st.count, Math.round(st.volume), `${sharePct}%`]);
    }
    summaryRows.push(highlightRow(['TOTAL DISBURSED', monthDisbursedLoans.length, Math.round(totalDisbursedVol), '100%']));

    const leaderboardRows = Array.from(partnerMap.values())
      .sort((a, b) => b.volume - a.volume)
      .map((p, idx) => [idx + 1, p.partnerId, p.name, p.channel, p.mobile, p.cases, Math.round(p.volume)]);
    leaderboardRows.push(highlightRow(['', '', 'TOTAL', '', '', monthDisbursedLoans.length, Math.round(totalDisbursedVol)]));

    return [
      {
        name: 'Channel Disbursement',
        headers: ['Channel (DSA / Banker / Connector)', 'Disbursed Cases', 'Total Volume (INR)', 'Share %'],
        rows: summaryRows,
      },
      {
        name: 'Partner Leaderboard',
        headers: ['Rank', 'Partner ID', 'Partner / Referrer Name', 'Channel', 'Mobile', 'Disbursed Cases', 'Total Disbursed (INR)'],
        rows: leaderboardRows,
      },
      buildLoanCasesSheet('Disbursed Cases Detail', monthDisbursedLoans),
    ];
  };

  const buildPipelineFunnelSheets = () => {
    const statusMap = new Map();
    const productMap = new Map();
    for (const l of monthLoansCreated) {
      const st = String(l.status || 'Pending').trim();
      const prod = String(l.loan_type || 'Other').trim();
      const amt = parseAmountNumber(l.loan_amount);
      if (!statusMap.has(st)) statusMap.set(st, { count: 0, vol: 0 });
      statusMap.get(st).count += 1;
      statusMap.get(st).vol += amt;
      if (!productMap.has(prod)) productMap.set(prod, { count: 0, vol: 0, disbursedCount: 0, disbursedVol: 0 });
      const pm = productMap.get(prod);
      pm.count += 1;
      pm.vol += amt;
      if (isDisbursedStatus(st)) {
        pm.disbursedCount += 1;
        pm.disbursedVol += amt;
      }
    }
    const statusRows = Array.from(statusMap.entries()).map(([k, v]) => [k, v.count, Math.round(v.vol)]);
    statusRows.push(highlightRow(['TOTAL', monthLoansCreated.length, Math.round(statusRows.reduce((s, r) => s + r[2], 0))]));

    const prodRows = Array.from(productMap.entries()).map(([k, v]) => [k, v.count, Math.round(v.vol), v.disbursedCount, Math.round(v.disbursedVol)]);
    prodRows.push(highlightRow([
      'TOTAL',
      monthLoansCreated.length,
      Math.round(prodRows.reduce((s, r) => s + r[2], 0)),
      prodRows.reduce((s, r) => s + r[3], 0),
      Math.round(prodRows.reduce((s, r) => s + r[4], 0)),
    ]));

    return [
      { name: 'Status Funnel', headers: ['Loan Stage / Status', 'Applications', 'Total Amount (INR)'], rows: statusRows },
      { name: 'Loan Product Mix', headers: ['Loan Product', 'Total Leads', 'Requested Volume (INR)', 'Disbursed Cases', 'Disbursed Volume (INR)'], rows: prodRows },
    ];
  };

  const buildEmployeePerformanceSheet = () => {
    const staffUsers = (users || []).filter((u) => String(u.role || '').toLowerCase() === 'staff');
    const empStats = new Map();
    for (const s of staffUsers) {
      empStats.set(String(s.id), {
        name: s.name || s.email || s.id,
        email: s.email || '',
        designation: s.designation || 'Relationship Executive',
        assignedLeads: 0,
        calledOrActive: 0,
        converted: 0,
        convertedVol: 0,
        targetLeads: 0,
        targetConv: 0,
        targetVol: 0,
      });
    }
    for (const d of monthDailyLeads) {
      const aid = String(d.assigned_to || '').trim();
      if (!aid) continue;
      if (!empStats.has(aid)) {
        empStats.set(aid, {
          name: d.assigned_to_name || aid,
          email: '',
          designation: 'Staff',
          assignedLeads: 0,
          calledOrActive: 0,
          converted: 0,
          convertedVol: 0,
          targetLeads: 0,
          targetConv: 0,
          targetVol: 0,
        });
      }
      const st = empStats.get(aid);
      st.assignedLeads += 1;
      const statusL = String(d.status || '').toLowerCase();
      if (statusL !== 'new') st.calledOrActive += 1;
      if (statusL === 'converted' || d.converted_loan_id) {
        st.converted += 1;
        st.convertedVol += parseAmountNumber(d.loan_amount);
      }
    }
    for (const t of targets || []) {
      if (!matchesIstMonth(t.start_date || t.created_at, year, month)) continue;
      const eid = String(t.employee_id || '').trim();
      if (empStats.has(eid)) {
        const st = empStats.get(eid);
        st.targetLeads += Number(t.target_leads) || 0;
        st.targetConv += Number(t.target_conversions) || 0;
        st.targetVol += Number(t.target_loan_amount) || 0;
      }
    }
    const rows = Array.from(empStats.values()).map((e) => [
      e.name,
      e.designation,
      e.email,
      e.assignedLeads,
      e.calledOrActive,
      e.converted,
      Math.round(e.convertedVol),
      e.targetLeads,
      e.targetConv,
      Math.round(e.targetVol),
    ]);
    return {
      name: 'Employee Performance',
      headers: ['Employee Name', 'Designation', 'Email', 'Assigned Leads', 'Contacted / Active', 'Converted', 'Converted Volume (INR)', 'Target Leads', 'Target Conversions', 'Target Volume (INR)'],
      rows,
    };
  };

  const buildRegistrationsSheet = () => {
    const rows = monthRegistrations.map((u) => [
      u.custom_id || '',
      u.name || '',
      normalizeB2bRole(u.role || 'customer').toUpperCase(),
      u.mobile || '',
      u.email || '',
      u.company || '',
      u.kyc_completed ? 'VERIFIED' : 'PENDING',
      u.bank_details_completed ? 'VERIFIED' : 'PENDING',
      formatDateIst(u.created_at || u.updated_at),
    ]);
    rows.push(highlightRow(['TOTAL', `${rows.length} Users`, '', '', '', '', '', '', periodLabel]));
    return {
      name: 'New Registrations',
      headers: ['Partner ID', 'Name', 'Role', 'Mobile', 'Email', 'Company / Bank', 'KYC Status', 'Bank Status', 'Registered Date'],
      rows,
    };
  };

  let sheets;
  switch (reportType) {
    case 'leads_generated':
      sheets = [buildLeadsGeneratedSheet()];
      break;
    case 'disbursed_cases':
      sheets = [buildLoanCasesSheet('Disbursed Cases', monthDisbursedLoans)];
      break;
    case 'sanctioned_cases':
      sheets = [buildLoanCasesSheet('Sanctioned Cases', monthSanctionedLoans)];
      break;
    case 'channel_disbursement':
      sheets = buildChannelSummarySheets();
      break;
    case 'pipeline_funnel':
      sheets = buildPipelineFunnelSheets();
      break;
    case 'employee_performance':
      sheets = [buildEmployeePerformanceSheet()];
      break;
    case 'monthly_registrations':
      sheets = [buildRegistrationsSheet()];
      break;
    case 'complete_monthly':
    default:
      sheets = [
        buildExecutiveSummarySheet(),
        ...buildChannelSummarySheets(),
        buildLoanCasesSheet('Sanctioned Cases', monthSanctionedLoans),
        buildLeadsGeneratedSheet(),
        ...buildPipelineFunnelSheets(),
        buildEmployeePerformanceSheet(),
        buildRegistrationsSheet(),
      ];
      break;
  }

  return buildXlsxWorkbook(sheets);
}

export function registerMonthlyReportRoutes(app, deps) {
  const { requireAdmin, verifyAdminRequest, signFileKey, verifyFileKey, readJson, ensureLoanSchema } = deps;

  app.post('/api/v1/admin/reports/monthly/export-link', requireAdmin, async function (c) {
    const body = await readJson(c);
    const now = new Date();
    const ist = new Date(now.getTime() + 330 * 60 * 1000);
    const year = Math.max(2020, Math.min(2100, Number(body.year) || ist.getUTCFullYear()));
    const rawMonth = body.month === 0 || body.month === '0' ? 0 : (Number(body.month) || (ist.getUTCMonth() + 1));
    const month = Math.max(0, Math.min(12, rawMonth));
    const rawType = String(body.reportType || body.type || 'complete_monthly').trim();
    const validType = MONTHLY_REPORT_TYPES.some((t) => t.id === rawType) ? rawType : 'complete_monthly';

    const key = `export/monthly-report/${validType}/${year}/${month}`;
    const signed = await signFileKey(key, c.env.SESSION_SECRET || '', 300);
    return c.json({
      url: `/api/v1/admin/reports/monthly/export?type=${encodeURIComponent(validType)}&year=${year}&month=${month}&exp=${signed.exp}&sig=${signed.sig}`,
      expiresIn: 300,
      reportType: validType,
      year,
      month,
    });
  });

  app.get('/api/v1/admin/reports/monthly/export', async function (c) {
    const rawType = String(c.req.query('type') || 'complete_monthly').trim();
    const validType = MONTHLY_REPORT_TYPES.some((t) => t.id === rawType) ? rawType : 'complete_monthly';
    const year = Math.max(2020, Math.min(2100, Number(c.req.query('year')) || new Date().getUTCFullYear()));
    const rawMonth = c.req.query('month') === '0' ? 0 : (Number(c.req.query('month')) || (new Date().getUTCMonth() + 1));
    const month = Math.max(0, Math.min(12, rawMonth));

    let allowed = await verifyAdminRequest(c);
    if (!allowed) {
      const key = `export/monthly-report/${validType}/${year}/${month}`;
      allowed = await verifyFileKey(key, c.env.SESSION_SECRET || '', c.req.query('exp'), c.req.query('sig'));
    }
    if (!allowed) return c.json({ error: 'Unauthorized' }, 401);

    await ensureLoanSchema(c.env);

    const [loans, dailyLeads, referrals, users, targets] = await Promise.all([
      all(c.env, 'SELECT * FROM loan_applications ORDER BY submitted_at DESC').catch(() => []),
      all(c.env, 'SELECT * FROM daily_leads ORDER BY created_at DESC').catch(() => []),
      all(c.env, 'SELECT * FROM referrals ORDER BY created_at DESC').catch(() => []),
      all(c.env, 'SELECT id, name, role, email, mobile, company, designation, custom_id, kyc_completed, bank_details_completed, created_at, updated_at FROM users').catch(() => []),
      all(c.env, 'SELECT * FROM employee_targets').catch(() => []),
    ]);

    const xlsxBytes = buildMonthlyReportWorkbook({
      reportType: validType,
      year,
      month,
      loans,
      dailyLeads,
      referrals,
      users,
      targets,
    });

    const periodTag = month > 0 ? `${year}-${String(month).padStart(2, '0')}` : `${year}-full-year`;
    const filename = `dhankund_${validType}_${periodTag}.xlsx`;

    return new Response(xlsxBytes, {
      headers: {
        'Content-Type': XLSX_MIME_TYPE,
        'Content-Disposition': `attachment; filename="${filename}"`,
        'Cache-Control': 'private, no-store',
      },
    });
  });
}
