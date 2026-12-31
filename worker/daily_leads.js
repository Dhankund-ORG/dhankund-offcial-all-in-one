// Daily Leads module (CRM-only quick lead intake, attachments & call recordings,
// rich filtering, and one-click conversion into Loan Pipelines).

import { all, first, run, insertRow, updateRow, safeJson, nowIso, randomId } from './db.js';
import { isSafeFileKey, normalizeFileKey } from './files.js';
import { parseSpreadsheetBuffer, extractDailyLeadsFromRows, cleanPhoneCell } from './spreadsheet.js';

export const DAILY_LEAD_STATUSES = [
  'New',
  'Follow-up',
  'Interested',
  'Not Interested',
  'Converted',
];

export const DAILY_LEAD_ATTACHMENT_KINDS = ['document', 'call_recording'];
export const MAX_LEAD_ATTACHMENTS = 25;
export const DEFAULT_GREETING_APP_LINK = 'https://play.google.com/store/apps/details?id=com.dhankund.banker';
export const GREETING_LINK_SETTING_KEY = 'daily_lead_greeting_link';

let dailyLeadsSchemaEnsured = false;
let crmSettingsSchemaEnsured = false;

export async function ensureCrmSettingsSchema(env) {
  if (crmSettingsSchemaEnsured || !env || !env.DB) return;
  try {
    await run(env, `CREATE TABLE IF NOT EXISTS crm_settings (
      key TEXT PRIMARY KEY,
      value TEXT,
      updated_by TEXT,
      updated_at TEXT
    )`);
    crmSettingsSchemaEnsured = true;
  } catch (err) {
    console.error('ensureCrmSettingsSchema warning:', err && err.message);
  }
}

export function normalizeGreetingLink(rawUrl) {
  const value = String(rawUrl == null ? '' : rawUrl).trim();
  if (!value) return { url: DEFAULT_GREETING_APP_LINK };
  if (value.length > 1024) return { error: 'Greeting link must be 1024 characters or fewer' };
  if (!/^https?:\/\/[^\s]+$/i.test(value)) {
    return { error: 'Greeting link must start with https:// or http:// and contain no spaces' };
  }
  return { url: value };
}

export async function ensureDailyLeadsSchema(env) {
  if (dailyLeadsSchemaEnsured || !env || !env.DB) return;
  try {
    await run(env, `CREATE TABLE IF NOT EXISTS daily_leads (
      id TEXT PRIMARY KEY,
      lead_id TEXT,
      name TEXT NOT NULL,
      mobile_no TEXT NOT NULL,
      alternate_mobile_no TEXT,
      loan_amount TEXT,
      loan_type TEXT,
      referred_by TEXT,
      description TEXT,
      next_followup_at TEXT,
      status TEXT NOT NULL DEFAULT 'New',
      attachments_json TEXT,
      converted_loan_id TEXT,
      converted_at TEXT,
      created_by TEXT,
      created_by_name TEXT,
      assigned_to TEXT,
      assigned_to_name TEXT,
      assigned_at TEXT,
      created_at TEXT,
      updated_at TEXT
    )`);
    try {
      const cols = await all(env, 'PRAGMA table_info(daily_leads)');
      const colNames = new Set((cols || []).map(function (c) { return String(c.name || '').toLowerCase(); }));
      if (colNames.size > 0 && !colNames.has('assigned_to_name')) {
        await run(env, 'ALTER TABLE daily_leads ADD COLUMN assigned_to_name TEXT');
      }
      if (colNames.size > 0 && !colNames.has('assigned_at')) {
        await run(env, 'ALTER TABLE daily_leads ADD COLUMN assigned_at TEXT');
      }
      if (colNames.size > 0 && !colNames.has('alternate_mobile_no')) {
        await run(env, 'ALTER TABLE daily_leads ADD COLUMN alternate_mobile_no TEXT');
      }
    } catch (migErr) {
      console.error('ensureDailyLeadsSchema column migration warning:', migErr && migErr.message);
    }
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_daily_leads_status ON daily_leads (status)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_daily_leads_followup ON daily_leads (next_followup_at)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_daily_leads_created ON daily_leads (created_at)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_daily_leads_mobile ON daily_leads (mobile_no)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_daily_leads_assigned ON daily_leads (assigned_to)');
    try {
      await run(env, 'CREATE INDEX IF NOT EXISTS idx_daily_leads_alt_mobile ON daily_leads (alternate_mobile_no)');
    } catch (_) {}
    dailyLeadsSchemaEnsured = true;
  } catch (err) {
    console.error('ensureDailyLeadsSchema warning:', err && err.message);
  }
}

export function resetDailyLeadsSchemaCache() {
  dailyLeadsSchemaEnsured = false;
  crmSettingsSchemaEnsured = false;
}

export function normalizeStatus(raw) {
  const s = String(raw == null ? '' : raw).trim().toLowerCase();
  for (const status of DAILY_LEAD_STATUSES) {
    if (status.toLowerCase() === s) return status;
  }
  return 'New';
}

export function isValidAttachmentUrl(rawUrl) {
  const u = String(rawUrl == null ? '' : rawUrl).trim();
  if (!u || u.length > 1024) return false;
  if (u.startsWith('/api/v1/download/')) {
    const encoded = u.slice('/api/v1/download/'.length).split('?')[0];
    try {
      return isSafeFileKey(normalizeFileKey(decodeURIComponent(encoded)));
    } catch (_) {
      return isSafeFileKey(normalizeFileKey(encoded));
    }
  }
  if (/^https?:\/\//i.test(u)) return true;
  return false;
}

export function normalizeAttachments(raw) {
  if (!Array.isArray(raw)) return [];
  const out = [];
  for (const item of raw) {
    if (!item || typeof item !== 'object') continue;
    const url = String(item.url || '').trim();
    if (!isValidAttachmentUrl(url)) continue;
    const kindRaw = String(item.kind || 'document').trim().toLowerCase();
    const kind = DAILY_LEAD_ATTACHMENT_KINDS.includes(kindRaw) ? kindRaw : 'document';
    const name = String(item.name || (kind === 'call_recording' ? 'Call Recording' : 'Document')).trim().slice(0, 180);
    const mime = String(item.mime || '').trim().slice(0, 120) || null;
    const sizeNum = Number(item.size);
    const size = Number.isFinite(sizeNum) && sizeNum >= 0 ? Math.floor(sizeNum) : null;
    out.push({
      id: String(item.id || randomId()),
      kind: kind,
      name: name,
      url: url,
      mime: mime,
      size: size,
      uploaded_at: String(item.uploaded_at || nowIso()),
    });
    if (out.length >= MAX_LEAD_ATTACHMENTS) break;
  }
  return out;
}

export function normalizeDailyLeadInput(body, options) {
  const opts = options || {};
  const b = body && typeof body === 'object' ? body : {};
  const name = b.name != null ? String(b.name).trim().slice(0, 160) : undefined;
  const mobileNo = b.mobile_no != null
    ? String(b.mobile_no).trim().slice(0, 32)
    : (b.mobile != null ? String(b.mobile).trim().slice(0, 32) : undefined);
  const rawAltMobile = b.alternate_mobile_no !== undefined
    ? b.alternate_mobile_no
    : (b.alternate_mobile !== undefined ? b.alternate_mobile : b.alt_mobile);
  const altMobileNo = rawAltMobile !== undefined
    ? String(rawAltMobile == null ? '' : rawAltMobile).trim().slice(0, 32)
    : undefined;

  if (!opts.partial) {
    if (!name) return { error: 'Lead name is required' };
    if (!mobileNo) return { error: 'Mobile number is required' };
    const digits = mobileNo.replace(/\D/g, '');
    if (digits.length < 10) return { error: 'Mobile number must have at least 10 digits' };
  } else if (mobileNo !== undefined && mobileNo !== '') {
    const digits = mobileNo.replace(/\D/g, '');
    if (digits.length < 10) return { error: 'Mobile number must have at least 10 digits' };
  }

  if (altMobileNo !== undefined && altMobileNo !== '') {
    const altDigits = altMobileNo.replace(/\D/g, '');
    if (altDigits.length < 10) return { error: 'Alternate mobile number must have at least 10 digits' };
  }

  const out = {};
  if (name !== undefined) out.name = name;
  if (mobileNo !== undefined) out.mobile_no = mobileNo;
  if (altMobileNo !== undefined) {
    if (!altMobileNo) {
      out.alternate_mobile_no = null;
    } else {
      const cleanedPrimary = mobileNo ? cleanPhoneCell(mobileNo) : '';
      const cleanedAlt = cleanPhoneCell(altMobileNo);
      out.alternate_mobile_no = (cleanedPrimary && cleanedAlt && cleanedPrimary === cleanedAlt)
        ? null
        : altMobileNo;
    }
  }
  if (b.loan_amount !== undefined) out.loan_amount = String(b.loan_amount == null ? '' : b.loan_amount).trim().slice(0, 64) || null;
  if (b.loan_type !== undefined) out.loan_type = String(b.loan_type == null ? '' : b.loan_type).trim().slice(0, 80) || null;
  if (b.referred_by !== undefined) out.referred_by = String(b.referred_by == null ? '' : b.referred_by).trim().slice(0, 160) || null;
  if (b.description !== undefined) out.description = String(b.description == null ? '' : b.description).trim().slice(0, 4000) || null;
  if (b.next_followup_at !== undefined) {
    const rawFollowup = String(b.next_followup_at == null ? '' : b.next_followup_at).trim();
    if (!rawFollowup) {
      out.next_followup_at = null;
    } else {
      const parsed = new Date(rawFollowup);
      if (Number.isNaN(parsed.getTime())) {
        return { error: 'Invalid next_followup_at timestamp' };
      }
      out.next_followup_at = parsed.toISOString();
    }
  }
  if (b.status !== undefined) out.status = normalizeStatus(b.status);
  if (b.assigned_to !== undefined) out.assigned_to = String(b.assigned_to == null ? '' : b.assigned_to).trim().slice(0, 120) || null;
  if (b.assigned_to_name !== undefined) out.assigned_to_name = String(b.assigned_to_name == null ? '' : b.assigned_to_name).trim().slice(0, 120) || null;
  if (b.attachments !== undefined) {
    out.attachments_json = JSON.stringify(normalizeAttachments(b.attachments));
  }
  return { data: out };
}

export function rowToDailyLead(row) {
  if (!row) return null;
  const attachments = safeJson(row.attachments_json, []);
  return {
    id: row.id,
    lead_id: row.lead_id || null,
    name: row.name || '',
    mobile_no: row.mobile_no || '',
    alternate_mobile_no: row.alternate_mobile_no || '',
    loan_amount: row.loan_amount || '',
    loan_type: row.loan_type || '',
    referred_by: row.referred_by || '',
    description: row.description || '',
    next_followup_at: row.next_followup_at || null,
    status: row.status || 'New',
    attachments: Array.isArray(attachments) ? attachments : [],
    converted_loan_id: row.converted_loan_id || null,
    converted_at: row.converted_at || null,
    created_by: row.created_by || null,
    created_by_name: row.created_by_name || null,
    assigned_to: row.assigned_to || null,
    assigned_to_name: row.assigned_to_name || null,
    assigned_at: row.assigned_at || null,
    created_at: row.created_at || null,
    updated_at: row.updated_at || null,
  };
}

// Build a deterministic assignment plan for multiple leads across one or many CRM employees.
// Supported modes:
//   - 'single': assign all leadIds to employeeId (or null to unassign)
//   - 'round_robin': distribute leadIds evenly across employeeIds
//   - 'custom_counts': assign exact counts per employee from customCounts ({ empId: count })
//   - 'explicit': use explicit [{ lead_id, employee_id }] mappings
export function buildLeadAssignmentPlan(options) {
  const opts = options && typeof options === 'object' ? options : {};
  const mode = String(opts.mode || 'single').trim().toLowerCase();

  if (mode === 'explicit' || Array.isArray(opts.assignments)) {
    const rawList = Array.isArray(opts.assignments) ? opts.assignments : [];
    if (!rawList.length) return { error: 'At least one lead assignment is required' };
    const assignments = [];
    const seen = new Set();
    const countsByEmployee = {};
    for (const item of rawList) {
      if (!item || !item.lead_id) continue;
      const lid = String(item.lead_id).trim();
      if (!lid || seen.has(lid)) continue;
      seen.add(lid);
      const empId = item.employee_id != null && String(item.employee_id).trim() !== ''
        ? String(item.employee_id).trim()
        : null;
      assignments.push({ lead_id: lid, employee_id: empId });
      const key = empId || 'unassigned';
      countsByEmployee[key] = (countsByEmployee[key] || 0) + 1;
    }
    if (!assignments.length) return { error: 'No valid lead IDs provided' };
    return { assignments: assignments, countsByEmployee: countsByEmployee };
  }

  const rawLeadIds = Array.isArray(opts.leadIds) ? opts.leadIds : [];
  const leadIds = [];
  const seenLeads = new Set();
  for (const id of rawLeadIds) {
    const s = String(id == null ? '' : id).trim();
    if (s && !seenLeads.has(s)) {
      seenLeads.add(s);
      leadIds.push(s);
    }
  }
  if (!leadIds.length) return { error: 'At least one lead must be selected for assignment' };
  if (leadIds.length > 2000) return { error: 'Maximum 2000 leads can be assigned at once' };

  if (mode === 'single') {
    const empId = opts.employeeId != null && String(opts.employeeId).trim() !== ''
      ? String(opts.employeeId).trim()
      : null;
    const assignments = leadIds.map(function (lid) { return { lead_id: lid, employee_id: empId }; });
    const countsByEmployee = {};
    countsByEmployee[empId || 'unassigned'] = assignments.length;
    return { assignments: assignments, countsByEmployee: countsByEmployee };
  }

  if (mode === 'round_robin') {
    const rawEmpIds = Array.isArray(opts.employeeIds) ? opts.employeeIds : [];
    const employeeIds = [];
    const seenEmp = new Set();
    for (const id of rawEmpIds) {
      const s = String(id == null ? '' : id).trim();
      if (s && !seenEmp.has(s)) {
        seenEmp.add(s);
        employeeIds.push(s);
      }
    }
    if (!employeeIds.length) return { error: 'Select at least one employee for distribution' };
    const assignments = [];
    const countsByEmployee = {};
    for (let i = 0; i < leadIds.length; i += 1) {
      const empId = employeeIds[i % employeeIds.length];
      assignments.push({ lead_id: leadIds[i], employee_id: empId });
      countsByEmployee[empId] = (countsByEmployee[empId] || 0) + 1;
    }
    return { assignments: assignments, countsByEmployee: countsByEmployee };
  }

  if (mode === 'custom_counts') {
    const customCounts = opts.customCounts && typeof opts.customCounts === 'object' ? opts.customCounts : {};
    const entries = Object.entries(customCounts)
      .map(function (pair) {
        const empId = String(pair[0] || '').trim();
        const cnt = Math.floor(Number(pair[1]) || 0);
        return [empId, cnt];
      })
      .filter(function (pair) { return pair[0] && pair[1] > 0; });

    if (!entries.length) {
      return { error: 'Specify a lead count greater than 0 for at least one employee' };
    }
    const totalRequested = entries.reduce(function (acc, p) { return acc + p[1]; }, 0);
    if (totalRequested > leadIds.length) {
      return {
        error: 'Total requested count (' + totalRequested + ') exceeds selected leads (' + leadIds.length + ')',
      };
    }

    const assignments = [];
    const countsByEmployee = {};
    let cursor = 0;
    for (const [empId, cnt] of entries) {
      for (let i = 0; i < cnt && cursor < leadIds.length; i += 1) {
        assignments.push({ lead_id: leadIds[cursor], employee_id: empId });
        countsByEmployee[empId] = (countsByEmployee[empId] || 0) + 1;
        cursor += 1;
      }
    }
    return { assignments: assignments, countsByEmployee: countsByEmployee };
  }

  return { error: 'Unsupported assignment mode: ' + mode };
}

export function buildConvertedLoanPayload(lead, context) {
  const ctx = context || {};
  const overrides = ctx.overrides || {};
  const attachments = Array.isArray(lead.attachments)
    ? lead.attachments
    : safeJson(lead.attachments_json, []);

  const docsMap = Object.assign({}, overrides.applicant_documents && typeof overrides.applicant_documents === 'object' ? overrides.applicant_documents : {});
  let docIdx = 1;
  let audioIdx = 1;
  for (const att of attachments) {
    if (!att || !att.url) continue;
    if (att.kind === 'call_recording') {
      docsMap['daily_lead_call_recording_' + audioIdx] = att.url;
      audioIdx += 1;
    } else {
      docsMap['daily_lead_document_' + docIdx] = att.url;
      docIdx += 1;
    }
  }
  if (lead.description && String(lead.description).trim()) {
    docsMap.daily_lead_notes = String(lead.description).trim();
  }
  if (lead.alternate_mobile_no && String(lead.alternate_mobile_no).trim()) {
    docsMap.daily_lead_alternate_mobile = String(lead.alternate_mobile_no).trim();
  }

  const hasDocs = Object.keys(docsMap).length > 0;
  const referrerLabel = String(lead.referred_by || '').trim() || 'Daily Lead';

  return Object.assign({}, overrides, {
    lead_id: ctx.leadId || lead.lead_id || null,
    referral_id: null,
    referrer_id: lead.created_by || 'admin',
    referrer_name: overrides.referrer_name || referrerLabel,
    loan_type: overrides.loan_type || lead.loan_type || 'Personal Loan',
    full_name: overrides.full_name || lead.name || '',
    mobile_number: overrides.mobile_number || lead.mobile_no || '',
    email: overrides.email || '',
    loan_amount: overrides.loan_amount || lead.loan_amount || '',
    applicant_documents: hasDocs ? docsMap : null,
    status: overrides.status || 'Pending',
  });
}

export function registerDailyLeadsRoutes(app, deps) {
  const {
    requireAdmin,
    requirePrimaryAdmin,
    isPrimaryAdminUser,
    readJson,
    ensureLoanSchema,
    ensureReferralSchema,
    generateUniqueLeadId,
    formatLeadId,
    loanColumns,
    rowToLoan,
  } = deps;
  const deleteGuard = requirePrimaryAdmin || requireAdmin;
  const checkPrimaryAdmin = typeof isPrimaryAdminUser === 'function'
    ? isPrimaryAdminUser
    : function (_env, payload) {
        return !!(payload && String(payload.role || '').toLowerCase() === 'admin');
      };

  async function buildStaffDirectory(env) {
    const mapById = new Map();
    const mapByEmail = new Map();
    try {
      const rows = await all(
        env,
        "SELECT id, name, email, mobile, role, is_active FROM users WHERE lower(role) IN ('admin', 'staff')"
      );
      for (const r of rows || []) {
        const entry = {
          id: String(r.id),
          name: r.name || r.email || 'CRM Staff',
          email: String(r.email || '').toLowerCase(),
          mobile: String(r.mobile || '').trim(),
          role: String(r.role || 'staff').toLowerCase(),
          is_active: !(r.is_active === 0 || r.is_active === false || r.is_active === '0'),
        };
        mapById.set(entry.id, entry);
        if (entry.email) mapByEmail.set(entry.email, entry);
      }
    } catch (_) {}
    return { mapById: mapById, mapByEmail: mapByEmail };
  }

  function resolveAssignee(rawAssignedTo, dir) {
    const val = String(rawAssignedTo == null ? '' : rawAssignedTo).trim();
    if (!val) return { id: null, name: null, mobile: '' };
    const byId = dir.mapById.get(val);
    if (byId) return { id: byId.id, name: byId.name, mobile: byId.mobile || '' };
    const byEmail = dir.mapByEmail.get(val.toLowerCase());
    if (byEmail) return { id: byEmail.id, name: byEmail.name, mobile: byEmail.mobile || '' };
    return { id: val, name: null, mobile: '' };
  }

  function leadVisibleToStaff(lead, me) {
    const myId = String((me && me.sub) || '').trim().toLowerCase();
    const myEmail = String((me && me.email) || '').trim().toLowerCase();
    const assigned = String(lead.assigned_to || '').trim().toLowerCase();
    const createdBy = String(lead.created_by || '').trim().toLowerCase();
    if (myId && (assigned === myId || createdBy === myId)) return true;
    if (myEmail && (assigned === myEmail || createdBy === myEmail)) return true;
    return false;
  }

  function fallbackLeadId(date, seq) {
    if (typeof formatLeadId === 'function') return formatLeadId(date, seq);
    const ist = new Date(date.getTime() + 330 * 60 * 1000);
    const pad = function (n, len) { return String(n).padStart(len || 2, '0'); };
    const dateStr = pad(ist.getUTCDate()) + pad(ist.getUTCMonth() + 1) + String(ist.getUTCFullYear()).slice(-2);
    const timeStr = pad(ist.getUTCHours()) + pad(ist.getUTCMinutes());
    return dateStr + timeStr + String(seq).slice(-6).padStart(6, '0');
  }

  app.get('/api/v1/daily-leads', requireAdmin, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    const me = c.get('user');
    const isPrimary = checkPrimaryAdmin(c.env, me);
    const status = (c.req.query('status') || '').trim();
    const loanType = (c.req.query('loan_type') || '').trim();
    const assignedToFilter = (c.req.query('assigned_to') || '').trim();
    const search = (c.req.query('search') || '').trim().toLowerCase();
    const rows = await all(c.env, 'SELECT * FROM daily_leads ORDER BY created_at DESC');
    const dir = await buildStaffDirectory(c.env);
    let leads = rows.map(function (r) {
      const lead = rowToDailyLead(r);
      if (lead.assigned_to) {
        const resolved = resolveAssignee(lead.assigned_to, dir);
        if (!lead.assigned_to_name && resolved.name) lead.assigned_to_name = resolved.name;
        lead.assigned_to_mobile = resolved.mobile || '';
      } else {
        lead.assigned_to_mobile = '';
      }
      if (lead.created_by) {
        const creator = resolveAssignee(lead.created_by, dir);
        lead.created_by_mobile = creator.mobile || '';
      } else {
        lead.created_by_mobile = '';
      }
      return lead;
    });
    if (!isPrimary) {
      leads = leads.filter(function (l) { return leadVisibleToStaff(l, me); });
    } else if (assignedToFilter && assignedToFilter.toLowerCase() !== 'all') {
      if (assignedToFilter.toLowerCase() === 'unassigned') {
        leads = leads.filter(function (l) { return !l.assigned_to; });
      } else {
        const targetLower = assignedToFilter.toLowerCase();
        leads = leads.filter(function (l) { return String(l.assigned_to || '').toLowerCase() === targetLower; });
      }
    }
    if (status && status.toLowerCase() !== 'all') {
      const target = status.toLowerCase();
      leads = leads.filter(function (l) { return (l.status || '').toLowerCase() === target; });
    }
    if (loanType && loanType.toLowerCase() !== 'all') {
      const target = loanType.toLowerCase();
      leads = leads.filter(function (l) { return (l.loan_type || '').toLowerCase() === target; });
    }
    if (search) {
      leads = leads.filter(function (l) {
        return (l.name || '').toLowerCase().includes(search) ||
          (l.mobile_no || '').toLowerCase().includes(search) ||
          (l.alternate_mobile_no || '').toLowerCase().includes(search) ||
          (l.referred_by || '').toLowerCase().includes(search) ||
          (l.description || '').toLowerCase().includes(search) ||
          (l.lead_id || '').toLowerCase().includes(search) ||
          (l.assigned_to_name || '').toLowerCase().includes(search);
      });
    }
    return c.json(leads);
  });

  // Shared CRM Daily Leads First-Time Greeting download link settings.
  // Registered before `/api/v1/daily-leads/:id` so `greeting-settings` is not matched as `:id`.
  app.get('/api/v1/daily-leads/greeting-settings', requireAdmin, async function (c) {
    await ensureCrmSettingsSchema(c.env);
    const row = await first(
      c.env,
      'SELECT value, updated_by, updated_at FROM crm_settings WHERE key = ?',
      [GREETING_LINK_SETTING_KEY]
    );
    const saved = row && row.value ? String(row.value).trim() : '';
    return c.json({
      greeting_link: saved || DEFAULT_GREETING_APP_LINK,
      default_link: DEFAULT_GREETING_APP_LINK,
      updated_by: (row && row.updated_by) || null,
      updated_at: (row && row.updated_at) || null,
    });
  });

  app.put('/api/v1/daily-leads/greeting-settings', requireAdmin, async function (c) {
    await ensureCrmSettingsSchema(c.env);
    const me = c.get('user');
    const body = await readJson(c);
    const rawLink = body.greeting_link !== undefined ? body.greeting_link : body.link;
    const normalized = normalizeGreetingLink(rawLink);
    if (normalized.error) return c.json({ error: normalized.error }, 400);

    const now = nowIso();
    const updatedBy = (me && (me.email || me.name || me.sub)) || 'crm_user';
    await run(
      c.env,
      'INSERT INTO crm_settings (key, value, updated_by, updated_at) VALUES (?, ?, ?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_by = excluded.updated_by, updated_at = excluded.updated_at',
      [GREETING_LINK_SETTING_KEY, normalized.url, String(updatedBy), now]
    );
    return c.json({
      success: true,
      greeting_link: normalized.url,
      default_link: DEFAULT_GREETING_APP_LINK,
      updated_by: String(updatedBy),
      updated_at: now,
    });
  });

  app.get('/api/v1/daily-leads/:id', requireAdmin, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    const me = c.get('user');
    const isPrimary = checkPrimaryAdmin(c.env, me);
    const row = await first(c.env, 'SELECT * FROM daily_leads WHERE id = ?', [c.req.param('id')]);
    if (!row) return c.json({ error: 'Daily lead not found' }, 404);
    const lead = rowToDailyLead(row);
    if (!isPrimary && !leadVisibleToStaff(lead, me)) {
      return c.json({ error: 'Access denied to this lead' }, 403);
    }
    const dir = await buildStaffDirectory(c.env);
    if (lead.assigned_to) {
      const resolved = resolveAssignee(lead.assigned_to, dir);
      if (!lead.assigned_to_name && resolved.name) lead.assigned_to_name = resolved.name;
      lead.assigned_to_mobile = resolved.mobile || '';
    } else {
      lead.assigned_to_mobile = '';
    }
    if (lead.created_by) {
      const creator = resolveAssignee(lead.created_by, dir);
      lead.created_by_mobile = creator.mobile || '';
    } else {
      lead.created_by_mobile = '';
    }
    return c.json(lead);
  });

  app.post('/api/v1/daily-leads', requireAdmin, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    await ensureLoanSchema(c.env);
    await ensureReferralSchema(c.env);
    const me = c.get('user');
    const isPrimary = checkPrimaryAdmin(c.env, me);
    const body = await readJson(c);
    const parsed = normalizeDailyLeadInput(body, { partial: false });
    if (parsed.error) return c.json({ error: parsed.error }, 400);

    const now = nowIso();
    const id = randomId();
    const leadId = await generateUniqueLeadId(c.env, new Date());
    const data = parsed.data;
    const dir = await buildStaffDirectory(c.env);
    let assignedId = null;
    let assignedName = null;
    if (isPrimary) {
      if (body.assigned_to !== undefined) {
        const resolved = resolveAssignee(data.assigned_to, dir);
        assignedId = resolved.id;
        assignedName = resolved.name || data.assigned_to_name || null;
      }
    } else {
      assignedId = me.sub || null;
      assignedName = me.name || me.email || 'CRM Staff';
    }
    const row = {
      id: id,
      lead_id: leadId,
      name: data.name,
      mobile_no: data.mobile_no,
      alternate_mobile_no: data.alternate_mobile_no || null,
      loan_amount: data.loan_amount || null,
      loan_type: data.loan_type || 'Personal Loan',
      referred_by: data.referred_by || null,
      description: data.description || null,
      next_followup_at: data.next_followup_at || null,
      status: data.status || 'New',
      attachments_json: data.attachments_json || '[]',
      converted_loan_id: null,
      converted_at: null,
      created_by: me.sub || null,
      created_by_name: me.name || me.email || 'CRM Staff',
      assigned_to: assignedId,
      assigned_to_name: assignedName,
      assigned_at: assignedId ? now : null,
      created_at: now,
      updated_at: now,
    };
    await insertRow(c.env, 'daily_leads', row);
    return c.json({ success: true, id: id, lead_id: leadId, lead: rowToDailyLead(row) }, 201);
  });

  app.put('/api/v1/daily-leads/:id', requireAdmin, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    const me = c.get('user');
    const isPrimary = checkPrimaryAdmin(c.env, me);
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT * FROM daily_leads WHERE id = ?', [id]);
    if (!existing) return c.json({ error: 'Daily lead not found' }, 404);
    if (!isPrimary && !leadVisibleToStaff(existing, me)) {
      return c.json({ error: 'Access denied to update this lead' }, 403);
    }

    const body = await readJson(c);
    const parsed = normalizeDailyLeadInput(body, { partial: true });
    if (parsed.error) return c.json({ error: parsed.error }, 400);

    const now = nowIso();
    const patch = Object.assign({}, parsed.data, { updated_at: now });
    if (!isPrimary) {
      delete patch.assigned_to;
      delete patch.assigned_to_name;
    } else if (body.assigned_to !== undefined) {
      const dir = await buildStaffDirectory(c.env);
      const resolved = resolveAssignee(patch.assigned_to, dir);
      patch.assigned_to = resolved.id;
      patch.assigned_to_name = resolved.id ? (resolved.name || patch.assigned_to_name || null) : null;
      patch.assigned_at = resolved.id ? now : null;
    }
    if (Object.keys(patch).length > 0) {
      await updateRow(c.env, 'daily_leads', 'id', id, patch);
    }
    const updated = await first(c.env, 'SELECT * FROM daily_leads WHERE id = ?', [id]);
    return c.json({ success: true, lead: rowToDailyLead(updated) });
  });

  // Bulk-assign or distribute multiple Daily Leads across one or different CRM employees for calling.
  // Restricted to the main Administrator (dhankundloans@gmail.com).
  app.post('/api/v1/daily-leads/assign', requireAdmin, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    const me = c.get('user');
    if (!checkPrimaryAdmin(c.env, me)) {
      return c.json({ error: 'Only the main Administrator (dhankundloans@gmail.com) can assign daily leads to employees' }, 403);
    }
    const body = await readJson(c);
    const plan = buildLeadAssignmentPlan({
      mode: body.mode || (Array.isArray(body.assignments) ? 'explicit' : 'single'),
      leadIds: body.lead_ids || body.leadIds,
      employeeId: body.employee_id !== undefined ? body.employee_id : body.assigned_to,
      employeeIds: body.employee_ids || body.employeeIds,
      customCounts: body.custom_counts || body.customCounts,
      assignments: body.assignments,
    });
    if (plan.error) return c.json({ error: plan.error }, 400);

    const dir = await buildStaffDirectory(c.env);
    for (const item of plan.assignments) {
      if (item.employee_id !== null) {
        const emp = dir.mapById.get(item.employee_id) || dir.mapByEmail.get(item.employee_id.toLowerCase());
        if (!emp || !emp.is_active) {
          return c.json({ error: 'Employee not found or inactive: ' + item.employee_id }, 404);
        }
        item.employee_id = emp.id;
        item.employee_name = emp.name;
      } else {
        item.employee_name = null;
      }
    }

    const now = nowIso();
    const updateSql = 'UPDATE daily_leads SET assigned_to = ?, assigned_to_name = ?, assigned_at = ?, updated_at = ? WHERE id = ?';
    if (c.env && c.env.DB && typeof c.env.DB.batch === 'function' && plan.assignments.length > 0) {
      const CHUNK = 50;
      for (let i = 0; i < plan.assignments.length; i += CHUNK) {
        const chunk = plan.assignments.slice(i, i + CHUNK);
        const stmts = chunk.map(function (item) {
          return c.env.DB.prepare(updateSql).bind(
            item.employee_id,
            item.employee_name,
            item.employee_id ? now : null,
            now,
            item.lead_id
          );
        });
        await c.env.DB.batch(stmts);
      }
    } else {
      for (const item of plan.assignments) {
        await updateRow(c.env, 'daily_leads', 'id', item.lead_id, {
          assigned_to: item.employee_id,
          assigned_to_name: item.employee_name,
          assigned_at: item.employee_id ? now : null,
          updated_at: now,
        });
      }
    }

    const summaryByEmployee = {};
    for (const item of plan.assignments) {
      const key = item.employee_id || 'unassigned';
      if (!summaryByEmployee[key]) {
        summaryByEmployee[key] = {
          employee_id: item.employee_id,
          employee_name: item.employee_name || 'Unassigned',
          count: 0,
        };
      }
      summaryByEmployee[key].count += 1;
    }

    return c.json({
      success: true,
      updated_count: plan.assignments.length,
      summary_by_employee: Object.values(summaryByEmployee),
      updated_lead_ids: plan.assignments.map(function (a) { return a.lead_id; }),
    });
  });

  app.patch('/api/v1/daily-leads/:id/status', requireAdmin, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    const me = c.get('user');
    const isPrimary = checkPrimaryAdmin(c.env, me);
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT * FROM daily_leads WHERE id = ?', [id]);
    if (!existing) return c.json({ error: 'Daily lead not found' }, 404);
    if (!isPrimary && !leadVisibleToStaff(existing, me)) {
      return c.json({ error: 'Access denied to update this lead' }, 403);
    }

    const body = await readJson(c);
    const patch = { updated_at: nowIso() };
    if (body.status !== undefined) patch.status = normalizeStatus(body.status);
    if (body.next_followup_at !== undefined) {
      const rawFollowup = String(body.next_followup_at == null ? '' : body.next_followup_at).trim();
      if (!rawFollowup) {
        patch.next_followup_at = null;
      } else {
        const parsed = new Date(rawFollowup);
        if (Number.isNaN(parsed.getTime())) return c.json({ error: 'Invalid next_followup_at timestamp' }, 400);
        patch.next_followup_at = parsed.toISOString();
      }
    }
    await updateRow(c.env, 'daily_leads', 'id', id, patch);
    const updated = await first(c.env, 'SELECT * FROM daily_leads WHERE id = ?', [id]);
    return c.json({ success: true, lead: rowToDailyLead(updated) });
  });

  app.delete('/api/v1/daily-leads/:id', deleteGuard, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT id FROM daily_leads WHERE id = ?', [id]);
    if (!existing) return c.json({ error: 'Daily lead not found' }, 404);
    await run(c.env, 'DELETE FROM daily_leads WHERE id = ?', [id]);
    return c.json({ success: true });
  });

  // One-click conversion from Daily Lead into Loan Pipelines (loan_applications).
  app.post('/api/v1/daily-leads/:id/convert-to-loan', requireAdmin, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    await ensureLoanSchema(c.env);
    await ensureReferralSchema(c.env);
    const me = c.get('user');
    const isPrimary = checkPrimaryAdmin(c.env, me);
    const id = c.req.param('id');
    const leadRow = await first(c.env, 'SELECT * FROM daily_leads WHERE id = ?', [id]);
    if (!leadRow) return c.json({ error: 'Daily lead not found' }, 404);
    if (!isPrimary && !leadVisibleToStaff(leadRow, me)) {
      return c.json({ error: 'Access denied to convert this lead' }, 403);
    }

    // Idempotent guard: never create duplicate loan applications for the same lead.
    if (leadRow.converted_loan_id) {
      const existingLoan = await first(c.env, 'SELECT * FROM loan_applications WHERE id = ?', [leadRow.converted_loan_id]);
      if (existingLoan) {
        return c.json({
          success: true,
          already_converted: true,
          loan_id: existingLoan.id,
          lead_id: existingLoan.lead_id || leadRow.lead_id,
          loan: rowToLoan(existingLoan),
          lead: rowToDailyLead(leadRow),
        });
      }
    }

    const overrides = await readJson(c);
    const now = nowIso();
    const loanId = randomId();
    const leadId = (leadRow.lead_id && String(leadRow.lead_id).trim())
      ? String(leadRow.lead_id).trim()
      : await generateUniqueLeadId(c.env, leadRow.created_at ? new Date(leadRow.created_at) : new Date());

    const lead = rowToDailyLead(leadRow);
    const loanPayload = buildConvertedLoanPayload(lead, { loanId: loanId, leadId: leadId, now: now, overrides: overrides });
    const rowToInsert = Object.assign({ id: loanId, submitted_at: now, updated_at: now }, loanColumns(loanPayload));
    await insertRow(c.env, 'loan_applications', rowToInsert);

    await updateRow(c.env, 'daily_leads', 'id', id, {
      status: 'Converted',
      lead_id: leadId,
      converted_loan_id: loanId,
      converted_at: now,
      updated_at: now,
    });

    const updatedLead = await first(c.env, 'SELECT * FROM daily_leads WHERE id = ?', [id]);
    return c.json({
      success: true,
      already_converted: false,
      loan_id: loanId,
      lead_id: leadId,
      loan: rowToLoan(rowToInsert),
      lead: rowToDailyLead(updatedLead),
    }, 201);
  });

  // Parse an uploaded Excel (.xlsx) / CSV file into previewable Daily Leads rows
  // before committing so CRM calling teams can verify columns, duplicates & errors.
  app.post('/api/v1/daily-leads/import/parse', requireAdmin, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    const rawBuf = await c.req.arrayBuffer();
    if (!rawBuf || rawBuf.byteLength === 0) {
      return c.json({ error: 'Uploaded spreadsheet file is empty.' }, 400);
    }
    if (rawBuf.byteLength > 10 * 1024 * 1024) {
      return c.json({ error: 'Spreadsheet exceeds 10 MB size limit.' }, 413);
    }
    const parsedFile = await parseSpreadsheetBuffer(new Uint8Array(rawBuf));
    if (parsedFile.error) {
      return c.json({ error: parsedFile.error }, 400);
    }
    const rawAltCol = (c.req.query('alt_mobile_col') || 'auto').trim().toLowerCase();
    let altMobileCol = 'auto';
    if (rawAltCol === 'none' || rawAltCol === '-1' || rawAltCol === 'false') {
      altMobileCol = 'none';
    } else if (/^\d+$/.test(rawAltCol)) {
      altMobileCol = parseInt(rawAltCol, 10);
    }
    const extracted = extractDailyLeadsFromRows(parsedFile.rows, { maxRows: 2000, altMobileCol });
    const existingRows = await all(c.env, 'SELECT mobile_no FROM daily_leads');
    const existingPhones = new Set();
    for (const r of existingRows || []) {
      const cleaned = cleanPhoneCell(r && r.mobile_no);
      if (cleaned) existingPhones.add(cleaned);
    }

    const seenInFile = new Set();
    let existingDuplicates = 0;
    let fileDuplicates = 0;
    const previewLeads = extracted.validLeads.map(function (item) {
      const cleaned = cleanPhoneCell(item.mobile_no);
      const isExistingDup = existingPhones.has(cleaned);
      const isFileDup = seenInFile.has(cleaned);
      seenInFile.add(cleaned);
      if (isExistingDup) existingDuplicates += 1;
      if (isFileDup) fileDuplicates += 1;
      return Object.assign({}, item, {
        is_existing_duplicate: isExistingDup,
        is_file_duplicate: isFileDup,
      });
    });

    return c.json({
      success: true,
      format: parsedFile.format || 'csv',
      has_header: extracted.hasHeader,
      columns: extracted.columns,
      detected_columns: extracted.detectedColumns,
      alternate_mobile_count: extracted.alternateMobileCount,
      total_rows: extracted.totalRows,
      valid_count: previewLeads.length,
      invalid_count: extracted.invalidRows.length,
      existing_duplicates: existingDuplicates,
      file_duplicates: fileDuplicates,
      leads: previewLeads,
      invalid_rows: extracted.invalidRows.slice(0, 100),
    });
  });

  // Bulk-import validated leads from Excel/CSV into daily_leads so calling
  // executives can immediately call, track follow-ups, and convert them.
  app.post('/api/v1/daily-leads/bulk', requireAdmin, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    await ensureLoanSchema(c.env);
    await ensureReferralSchema(c.env);
    const me = c.get('user');
    const isPrimary = checkPrimaryAdmin(c.env, me);
    const body = await readJson(c);
    const incoming = Array.isArray(body && body.leads) ? body.leads : [];
    if (incoming.length === 0) {
      return c.json({ error: 'No leads provided to import.' }, 400);
    }
    if (incoming.length > 2000) {
      return c.json({ error: 'Maximum 2000 leads can be imported at once.' }, 400);
    }

    const defaults = (body && body.defaults && typeof body.defaults === 'object') ? body.defaults : {};
    const skipDuplicates = body.skip_duplicates !== false;
    const dir = await buildStaffDirectory(c.env);

    // Optional round-robin distribution across selected employees during Excel/CSV import.
    const distributeTo = [];
    if (isPrimary && Array.isArray(body.distribute_to)) {
      for (const rawEmp of body.distribute_to) {
        const res = resolveAssignee(rawEmp, dir);
        if (res.id) distributeTo.push(res);
      }
    }

    const existingPhones = new Set();
    if (skipDuplicates) {
      const existingRows = await all(c.env, 'SELECT mobile_no FROM daily_leads');
      for (const r of existingRows || []) {
        const cleaned = cleanPhoneCell(r && r.mobile_no);
        if (cleaned) existingPhones.add(cleaned);
      }
    }

    const countRow = await first(
      c.env,
      'SELECT (SELECT COUNT(*) FROM referrals) + (SELECT COUNT(*) FROM loan_applications) + (SELECT COUNT(*) FROM daily_leads) AS cnt'
    );
    let seq = ((countRow && countRow.cnt != null) ? Number(countRow.cnt) : 0) + 1;

    const nowDate = new Date();
    const now = nowIso();
    const rowsToInsert = [];
    const seenPhones = new Set();
    let skippedDuplicates = 0;
    let invalidCount = 0;

    for (const rawLead of incoming) {
      const cleanedPrimary = cleanPhoneCell(rawLead && (rawLead.mobile_no != null ? rawLead.mobile_no : rawLead.mobile));
      const rawAlt = cleanPhoneCell(
        rawLead && (
          rawLead.alternate_mobile_no != null
            ? rawLead.alternate_mobile_no
            : (rawLead.alternate_mobile != null ? rawLead.alternate_mobile : rawLead.alt_mobile)
        )
      );
      const validAlt = (rawAlt.length >= 10 && rawAlt.length <= 15 && rawAlt !== cleanedPrimary) ? rawAlt : '';
      const mergedInput = {
        name: rawLead && rawLead.name,
        mobile_no: cleanedPrimary,
        alternate_mobile_no: validAlt,
        loan_amount: (rawLead && rawLead.loan_amount) || defaults.loan_amount || '',
        loan_type: (rawLead && rawLead.loan_type) || defaults.loan_type || 'Personal Loan',
        referred_by: (rawLead && rawLead.referred_by) || defaults.referred_by || 'Excel Import',
        description: (rawLead && rawLead.description) || defaults.description || '',
        next_followup_at: (rawLead && rawLead.next_followup_at) || defaults.next_followup_at || '',
        status: (rawLead && rawLead.status) || defaults.status || 'New',
        assigned_to: isPrimary
          ? ((rawLead && rawLead.assigned_to) || defaults.assigned_to || null)
          : (me.sub || null),
      };
      const parsed = normalizeDailyLeadInput(mergedInput, { partial: false });
      if (parsed.error) {
        invalidCount += 1;
        continue;
      }
      const cleanedMobile = cleanPhoneCell(parsed.data.mobile_no);
      if (skipDuplicates && (existingPhones.has(cleanedMobile) || seenPhones.has(cleanedMobile))) {
        skippedDuplicates += 1;
        continue;
      }
      seenPhones.add(cleanedMobile);
      const id = randomId();
      const leadId = fallbackLeadId(nowDate, seq);
      seq += 1;
      let assignee = { id: null, name: null };
      if (!isPrimary) {
        assignee = { id: me.sub || null, name: me.name || me.email || 'CRM Staff' };
      } else if (distributeTo.length > 0) {
        assignee = distributeTo[rowsToInsert.length % distributeTo.length];
      } else if (parsed.data.assigned_to) {
        assignee = resolveAssignee(parsed.data.assigned_to, dir);
      }
      rowsToInsert.push({
        id: id,
        lead_id: leadId,
        name: parsed.data.name,
        mobile_no: parsed.data.mobile_no,
        alternate_mobile_no: parsed.data.alternate_mobile_no || null,
        loan_amount: parsed.data.loan_amount || null,
        loan_type: parsed.data.loan_type || 'Personal Loan',
        referred_by: parsed.data.referred_by || 'Excel Import',
        description: parsed.data.description || null,
        next_followup_at: parsed.data.next_followup_at || null,
        status: parsed.data.status || 'New',
        attachments_json: '[]',
        converted_loan_id: null,
        converted_at: null,
        created_by: me.sub || null,
        created_by_name: me.name || me.email || 'CRM Staff',
        assigned_to: assignee.id,
        assigned_to_name: assignee.name,
        assigned_at: assignee.id ? now : null,
        created_at: now,
        updated_at: now,
      });
    }

    const COLS = [
      'id', 'lead_id', 'name', 'mobile_no', 'alternate_mobile_no', 'loan_amount', 'loan_type',
      'referred_by', 'description', 'next_followup_at', 'status',
      'attachments_json', 'converted_loan_id', 'converted_at',
      'created_by', 'created_by_name', 'assigned_to', 'assigned_to_name', 'assigned_at',
      'created_at', 'updated_at',
    ];
    const insertSql = 'INSERT INTO daily_leads (' + COLS.join(', ') + ') VALUES (' + COLS.map(function () { return '?'; }).join(', ') + ')';

    if (c.env && c.env.DB && typeof c.env.DB.batch === 'function' && rowsToInsert.length > 0) {
      const CHUNK = 50;
      for (let i = 0; i < rowsToInsert.length; i += CHUNK) {
        const chunk = rowsToInsert.slice(i, i + CHUNK);
        const stmts = chunk.map(function (r) {
          const stmt = c.env.DB.prepare(insertSql);
          return stmt.bind(...COLS.map(function (k) { return r[k]; }));
        });
        await c.env.DB.batch(stmts);
      }
    } else {
      for (const r of rowsToInsert) {
        await insertRow(c.env, 'daily_leads', r);
      }
    }

    return c.json({
      success: true,
      imported_count: rowsToInsert.length,
      skipped_duplicates: skippedDuplicates,
      invalid_count: invalidCount,
      leads: rowsToInsert.slice(0, 50).map(rowToDailyLead),
    }, 201);
  });
}
