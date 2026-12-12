// Employee Targets module (CRM Primary Admin target assignment & live progress tracking).
//
// Access rules:
//   - Only the main Administrator (dhankundloans@gmail.com) can assign, edit, delete,
//     or view ALL employees' targets & team summary.
//   - Individual CRM staff members can view ONLY their own assigned targets & progress.

import { all, first, run, insertRow, updateRow, nowIso, randomId } from './db.js';
import { ensureDailyLeadsSchema } from './daily_leads.js';

export const TARGET_PERIOD_TYPES = ['daily', 'weekly', 'monthly', 'custom'];
export const TARGET_STATUSES = ['active', 'completed', 'archived'];

let employeeTargetsSchemaEnsured = false;

export async function ensureEmployeeTargetsSchema(env) {
  if (employeeTargetsSchemaEnsured || !env || !env.DB) return;
  try {
    await run(env, `CREATE TABLE IF NOT EXISTS employee_targets (
      id TEXT PRIMARY KEY,
      employee_id TEXT NOT NULL,
      employee_name TEXT,
      employee_email TEXT,
      period_type TEXT NOT NULL DEFAULT 'monthly',
      period_label TEXT,
      start_date TEXT NOT NULL,
      end_date TEXT NOT NULL,
      target_calls INTEGER NOT NULL DEFAULT 0,
      target_leads INTEGER NOT NULL DEFAULT 0,
      target_conversions INTEGER NOT NULL DEFAULT 0,
      target_loan_amount REAL NOT NULL DEFAULT 0,
      target_salary REAL NOT NULL DEFAULT 0,
      notes TEXT,
      status TEXT NOT NULL DEFAULT 'active',
      assigned_by TEXT,
      assigned_by_email TEXT,
      created_at TEXT,
      updated_at TEXT
    )`);
    try {
      const cols = await all(env, 'PRAGMA table_info(employee_targets)');
      const colNames = new Set((cols || []).map(function (c) { return String(c.name || '').toLowerCase(); }));
      if (colNames.size > 0 && !colNames.has('target_salary')) {
        await run(env, 'ALTER TABLE employee_targets ADD COLUMN target_salary REAL NOT NULL DEFAULT 0');
      }
    } catch (migErr) {
      console.error('ensureEmployeeTargetsSchema column migration warning:', migErr && migErr.message);
    }
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_employee_targets_employee ON employee_targets (employee_id, start_date, end_date)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_employee_targets_period ON employee_targets (period_type, status)');
    employeeTargetsSchemaEnsured = true;
  } catch (err) {
    console.error('ensureEmployeeTargetsSchema warning:', err && err.message);
  }
}

export function resetEmployeeTargetsSchemaCache() {
  employeeTargetsSchemaEnsured = false;
}

export function normalizePeriodType(raw) {
  const s = String(raw == null ? '' : raw).trim().toLowerCase();
  if (TARGET_PERIOD_TYPES.includes(s)) return s;
  return 'monthly';
}

export function normalizeTargetStatus(raw) {
  const s = String(raw == null ? '' : raw).trim().toLowerCase();
  if (TARGET_STATUSES.includes(s)) return s;
  return 'active';
}

export function normalizeDateOnly(raw) {
  const s = String(raw == null ? '' : raw).trim();
  if (!s) return null;
  const isoMatch = s.match(/^(\d{4})-(\d{2})-(\d{2})/);
  if (isoMatch) {
    const dt = new Date(isoMatch[1] + '-' + isoMatch[2] + '-' + isoMatch[3] + 'T00:00:00.000Z');
    if (!Number.isNaN(dt.getTime())) {
      return isoMatch[1] + '-' + isoMatch[2] + '-' + isoMatch[3];
    }
  }
  const parsed = new Date(s);
  if (Number.isNaN(parsed.getTime())) return null;
  return parsed.toISOString().slice(0, 10);
}

export function parseNonNegativeNumber(raw, isFloat) {
  if (raw == null || raw === '') return 0;
  const cleaned = String(raw).replace(/[^0-9.-]/g, '');
  const n = Number(cleaned);
  if (!Number.isFinite(n) || n < 0) return null;
  return isFloat ? Math.round(n * 100) / 100 : Math.floor(n);
}

export function parseLoanAmountNumber(raw) {
  if (raw == null) return 0;
  const str = String(raw).trim().toLowerCase();
  if (!str) return 0;
  const cleaned = str.replace(/,/g, '').replace(/₹/g, '').trim();
  const numMatch = cleaned.match(/([0-9]+(?:\.[0-9]+)?)/);
  if (!numMatch) return 0;
  let val = Number(numMatch[1]);
  if (!Number.isFinite(val) || val < 0) return 0;
  if (/\bcr\b|crore/.test(cleaned)) val *= 10000000;
  else if (/\bl\b|lakh|lac/.test(cleaned)) val *= 100000;
  else if (/\bk\b|thousand/.test(cleaned)) val *= 1000;
  return Math.round(val * 100) / 100;
}

export function defaultPeriodLabel(periodType, startDate, endDate) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  if (periodType === 'monthly' && startDate && startDate.length >= 7) {
    const yr = startDate.slice(0, 4);
    const mo = parseInt(startDate.slice(5, 7), 10);
    if (mo >= 1 && mo <= 12) return months[mo - 1] + ' ' + yr;
  }
  if (periodType === 'daily' && startDate) return 'Daily (' + startDate + ')';
  if (periodType === 'weekly' && startDate && endDate) return 'Weekly (' + startDate + ' to ' + endDate + ')';
  if (startDate && endDate) return startDate + ' to ' + endDate;
  return 'Target Period';
}

export function normalizeEmployeeTargetInput(body, options) {
  const opts = options || {};
  const b = body && typeof body === 'object' ? body : {};
  const out = {};

  if (!opts.partial || b.employee_id !== undefined) {
    const empId = String(b.employee_id == null ? '' : b.employee_id).trim();
    if (!empId) return { error: 'Employee selection (employee_id) is required' };
    out.employee_id = empId;
  }

  if (!opts.partial || b.period_type !== undefined) {
    out.period_type = normalizePeriodType(b.period_type);
  }

  if (!opts.partial || b.start_date !== undefined) {
    const startDate = normalizeDateOnly(b.start_date);
    if (!startDate) return { error: 'Valid start_date (YYYY-MM-DD) is required' };
    out.start_date = startDate;
  }

  if (!opts.partial || b.end_date !== undefined) {
    const endDate = normalizeDateOnly(b.end_date);
    if (!endDate) return { error: 'Valid end_date (YYYY-MM-DD) is required' };
    out.end_date = endDate;
  }

  if (out.start_date && out.end_date && out.end_date < out.start_date) {
    return { error: 'end_date cannot be earlier than start_date' };
  }

  if (b.period_label !== undefined) {
    out.period_label = String(b.period_label == null ? '' : b.period_label).trim().slice(0, 120) || null;
  }

  if (!opts.partial || b.target_calls !== undefined) {
    const v = parseNonNegativeNumber(b.target_calls, false);
    if (v === null) return { error: 'target_calls must be a non-negative integer' };
    out.target_calls = v;
  }

  if (!opts.partial || b.target_leads !== undefined) {
    const v = parseNonNegativeNumber(b.target_leads, false);
    if (v === null) return { error: 'target_leads must be a non-negative integer' };
    out.target_leads = v;
  }

  if (!opts.partial || b.target_conversions !== undefined) {
    const v = parseNonNegativeNumber(b.target_conversions, false);
    if (v === null) return { error: 'target_conversions must be a non-negative integer' };
    out.target_conversions = v;
  }

  if (!opts.partial || b.target_loan_amount !== undefined) {
    const v = parseNonNegativeNumber(b.target_loan_amount, true);
    if (v === null) return { error: 'target_loan_amount must be a non-negative number' };
    out.target_loan_amount = v;
  }

  if (!opts.partial || b.target_salary !== undefined) {
    const v = parseNonNegativeNumber(b.target_salary, true);
    if (v === null) return { error: 'target_salary must be a non-negative number' };
    out.target_salary = v;
  }

  if (!opts.partial) {
    if (
      (out.target_calls || 0) === 0 &&
      (out.target_leads || 0) === 0 &&
      (out.target_conversions || 0) === 0 &&
      (out.target_loan_amount || 0) === 0
    ) {
      return { error: 'At least one target metric (calls, leads, conversions, or loan amount) must be greater than 0' };
    }
    if (!out.period_label) {
      out.period_label = defaultPeriodLabel(out.period_type, out.start_date, out.end_date);
    }
  }

  if (b.notes !== undefined) {
    out.notes = String(b.notes == null ? '' : b.notes).trim().slice(0, 1000) || null;
  }

  if (b.status !== undefined) {
    out.status = normalizeTargetStatus(b.status);
  } else if (!opts.partial) {
    out.status = 'active';
  }

  return { data: out };
}

function isLeadInDateRange(lead, startDate, endDate) {
  if (!startDate || !endDate) return true;
  const rawTs = lead.assigned_at || lead.created_at || lead.updated_at || '';
  const dateOnly = normalizeDateOnly(rawTs);
  if (!dateOnly) return false;
  return dateOnly >= startDate && dateOnly <= endDate;
}

function leadMatchesEmployee(lead, employeeId, employeeEmail) {
  const assigned = String(lead.assigned_to || '').trim().toLowerCase();
  const empId = String(employeeId || '').trim().toLowerCase();
  const empEmail = String(employeeEmail || '').trim().toLowerCase();
  if (!assigned) return false;
  if (empId && assigned === empId) return true;
  if (empEmail && assigned === empEmail) return true;
  return false;
}

function calcPct(achieved, target) {
  const t = Number(target) || 0;
  const a = Number(achieved) || 0;
  if (t <= 0) return null;
  return Math.round((a / t) * 1000) / 10;
}

export function computeTargetProgress(targetRow, allLeads) {
  const leads = Array.isArray(allLeads) ? allLeads : [];
  let assignedLeads = 0;
  let workedCalls = 0;
  let convertedLeads = 0;
  let convertedAmount = 0;

  for (const lead of leads) {
    if (!leadMatchesEmployee(lead, targetRow.employee_id, targetRow.employee_email)) continue;
    if (!isLeadInDateRange(lead, targetRow.start_date, targetRow.end_date)) continue;
    assignedLeads += 1;
    const statusLower = String(lead.status || 'New').trim().toLowerCase();
    const isConverted = statusLower === 'converted' || !!(lead.converted_loan_id && String(lead.converted_loan_id).trim());
    if (statusLower !== 'new' || isConverted) {
      workedCalls += 1;
    }
    if (isConverted) {
      convertedLeads += 1;
      convertedAmount += parseLoanAmountNumber(lead.loan_amount);
    }
  }

  const callsPct = calcPct(workedCalls, targetRow.target_calls);
  const leadsPct = calcPct(assignedLeads, targetRow.target_leads);
  const conversionsPct = calcPct(convertedLeads, targetRow.target_conversions);
  const loanAmountPct = calcPct(convertedAmount, targetRow.target_loan_amount);

  const activePcts = [callsPct, leadsPct, conversionsPct, loanAmountPct].filter(function (v) { return v !== null; });
  const overallPct = activePcts.length > 0
    ? Math.round((activePcts.reduce(function (acc, v) { return acc + Math.min(v, 100); }, 0) / activePcts.length) * 10) / 10
    : 0;

  return {
    id: targetRow.id,
    employee_id: targetRow.employee_id,
    employee_name: targetRow.employee_name || '',
    employee_email: targetRow.employee_email || '',
    period_type: targetRow.period_type || 'monthly',
    period_label: targetRow.period_label || defaultPeriodLabel(targetRow.period_type, targetRow.start_date, targetRow.end_date),
    start_date: targetRow.start_date,
    end_date: targetRow.end_date,
    target_calls: Number(targetRow.target_calls) || 0,
    target_leads: Number(targetRow.target_leads) || 0,
    target_conversions: Number(targetRow.target_conversions) || 0,
    target_loan_amount: Number(targetRow.target_loan_amount) || 0,
    target_salary: Number(targetRow.target_salary) || 0,
    achieved_calls: workedCalls,
    achieved_leads: assignedLeads,
    achieved_conversions: convertedLeads,
    achieved_loan_amount: Math.round(convertedAmount * 100) / 100,
    calls_pct: callsPct,
    leads_pct: leadsPct,
    conversions_pct: conversionsPct,
    loan_amount_pct: loanAmountPct,
    overall_pct: overallPct,
    notes: targetRow.notes || '',
    status: targetRow.status || 'active',
    assigned_by: targetRow.assigned_by || null,
    assigned_by_email: targetRow.assigned_by_email || null,
    created_at: targetRow.created_at || null,
    updated_at: targetRow.updated_at || null,
  };
}

function isUserActive(row) {
  if (!row) return false;
  if (row.is_active === 0 || row.is_active === false || row.is_active === '0') return false;
  return true;
}

function defaultDesignationForRole(role) {
  return String(role || '').trim().toLowerCase() === 'admin' ? 'Administrator' : 'Relationship Executive';
}

export function computeCurrentMonthSnapshot(enrichedTargets, refDate) {
  const now = refDate instanceof Date ? refDate : new Date();
  const y = now.getUTCFullYear();
  const m = String(now.getUTCMonth() + 1).padStart(2, '0');
  const lastDay = new Date(Date.UTC(y, now.getUTCMonth() + 1, 0)).getUTCDate();
  const monthStart = y + '-' + m + '-01';
  const monthEnd = y + '-' + m + '-' + String(lastDay).padStart(2, '0');
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const monthLabel = months[now.getUTCMonth()] + ' ' + y;

  const list = (Array.isArray(enrichedTargets) ? enrichedTargets : []).filter(function (t) {
    if (!t || String(t.status || '').toLowerCase() === 'archived') return false;
    const s = String(t.start_date || '');
    const e = String(t.end_date || '');
    if (!s || !e) return false;
    return s <= monthEnd && e >= monthStart;
  });

  let targetCalls = 0;
  let achievedCalls = 0;
  let targetLeads = 0;
  let achievedLeads = 0;
  let targetConversions = 0;
  let achievedConversions = 0;
  let targetLoanAmount = 0;
  let achievedLoanAmount = 0;
  let targetSalary = 0;

  for (const t of list) {
    targetCalls += Number(t.target_calls) || 0;
    achievedCalls += Number(t.achieved_calls) || 0;
    targetLeads += Number(t.target_leads) || 0;
    achievedLeads += Number(t.achieved_leads) || 0;
    targetConversions += Number(t.target_conversions) || 0;
    achievedConversions += Number(t.achieved_conversions) || 0;
    targetLoanAmount += Number(t.target_loan_amount) || 0;
    achievedLoanAmount += Number(t.achieved_loan_amount) || 0;
    targetSalary += Number(t.target_salary) || 0;
  }

  const pcts = [
    calcPct(achievedCalls, targetCalls),
    calcPct(achievedLeads, targetLeads),
    calcPct(achievedConversions, targetConversions),
    calcPct(achievedLoanAmount, targetLoanAmount),
  ].filter(function (v) { return v !== null; });

  const overallPct = pcts.length > 0
    ? Math.round((pcts.reduce(function (acc, v) { return acc + Math.min(v, 100); }, 0) / pcts.length) * 10) / 10
    : 0;

  return {
    month_label: monthLabel,
    month_start: monthStart,
    month_end: monthEnd,
    has_target: list.length > 0,
    targets_count: list.length,
    target_calls: targetCalls,
    achieved_calls: achievedCalls,
    target_leads: targetLeads,
    achieved_leads: achievedLeads,
    target_conversions: targetConversions,
    achieved_conversions: achievedConversions,
    target_loan_amount: Math.round(targetLoanAmount * 100) / 100,
    achieved_loan_amount: Math.round(achievedLoanAmount * 100) / 100,
    target_salary: Math.round(targetSalary * 100) / 100,
    overall_pct: overallPct,
  };
}

export function registerEmployeeTargetsRoutes(app, deps) {
  const {
    requireAdmin,
    isPrimaryAdminUser,
    readJson,
    ensureUserSchema,
  } = deps;

  async function requirePrimaryAdminForTargets(c, next) {
    const me = c.get('user');
    if (!isPrimaryAdminUser(c.env, me)) {
      return c.json({ error: 'Only the main Administrator (dhankundloans@gmail.com) can manage employee targets' }, 403);
    }
    await next();
  }

  // List active CRM employees (5 seeded staff + any additional CRM staff) with live assigned lead counts.
  app.get('/api/v1/crm-employees', requireAdmin, async function (c) {
    await ensureUserSchema(c.env);
    await ensureDailyLeadsSchema(c.env);
    const includeAdmin = (c.req.query('include_admin') || '').trim() === '1';
    const userRows = await all(
      c.env,
      "SELECT id, email, name, mobile, role, designation, is_active, created_at FROM users WHERE lower(role) IN ('staff', 'admin') ORDER BY created_at ASC, name ASC"
    );
    const leadRows = await all(
      c.env,
      'SELECT assigned_to, status, converted_loan_id FROM daily_leads WHERE assigned_to IS NOT NULL AND assigned_to <> ""'
    );

    const statsByEmp = new Map();
    for (const l of leadRows || []) {
      const key = String(l.assigned_to || '').trim().toLowerCase();
      if (!key) continue;
      const cur = statsByEmp.get(key) || { total: 0, pending: 0, converted: 0 };
      cur.total += 1;
      const st = String(l.status || 'New').trim().toLowerCase();
      const isConv = st === 'converted' || !!(l.converted_loan_id && String(l.converted_loan_id).trim());
      if (isConv) cur.converted += 1;
      else if (st === 'new' || st === 'follow-up') cur.pending += 1;
      statsByEmp.set(key, cur);
    }

    const employees = [];
    for (const r of userRows || []) {
      if (!isUserActive(r)) continue;
      const roleLower = String(r.role || 'staff').trim().toLowerCase();
      if (!includeAdmin && roleLower !== 'staff') continue;
      const byId = statsByEmp.get(String(r.id || '').toLowerCase()) || { total: 0, pending: 0, converted: 0 };
      const byEmail = statsByEmp.get(String(r.email || '').toLowerCase()) || { total: 0, pending: 0, converted: 0 };
      const sameKey = String(r.id || '').toLowerCase() === String(r.email || '').toLowerCase();
      employees.push({
        id: r.id,
        name: r.name || r.email || 'Employee',
        email: r.email || '',
        mobile: r.mobile || '',
        role: roleLower,
        designation: (r.designation && String(r.designation).trim()) || defaultDesignationForRole(roleLower),
        assigned_leads_count: sameKey ? byId.total : (byId.total + byEmail.total),
        pending_calling_count: sameKey ? byId.pending : (byId.pending + byEmail.pending),
        converted_leads_count: sameKey ? byId.converted : (byId.converted + byEmail.converted),
      });
    }
    return c.json(employees);
  });

  // Allow main Administrator (dhankundloans@gmail.com) to update any employee's name and designation.
  app.patch('/api/v1/crm-employees/:id', requireAdmin, requirePrimaryAdminForTargets, async function (c) {
    await ensureUserSchema(c.env);
    const id = c.req.param('id');
    const existing = await first(
      c.env,
      "SELECT id, name, email, mobile, role, designation, is_active FROM users WHERE id = ? AND lower(role) IN ('staff', 'admin')",
      [id]
    );
    if (!existing) return c.json({ error: 'Employee not found' }, 404);

    const b = await readJson(c);
    const patch = { updated_at: nowIso() };
    if (b.name !== undefined) {
      const name = String(b.name || '').trim().slice(0, 120);
      if (!name) return c.json({ error: 'Employee name cannot be empty' }, 400);
      patch.name = name;
    }
    if (b.designation !== undefined) {
      patch.designation = String(b.designation || '').trim().slice(0, 120) || null;
    }
    if (b.mobile !== undefined) {
      patch.mobile = String(b.mobile || '').trim().slice(0, 32) || null;
    }

    await updateRow(c.env, 'users', 'id', id, patch);
    if (patch.name) {
      try {
        await run(c.env, 'UPDATE employee_targets SET employee_name = ? WHERE employee_id = ?', [patch.name, id]);
        await run(c.env, 'UPDATE daily_leads SET assigned_to_name = ? WHERE assigned_to = ?', [patch.name, id]);
      } catch (_) {}
    }

    const fresh = await first(
      c.env,
      'SELECT id, name, email, mobile, role, designation, is_active FROM users WHERE id = ?',
      [id]
    );
    return c.json({
      success: true,
      employee: {
        id: fresh.id,
        name: fresh.name || fresh.email || 'Employee',
        email: fresh.email || '',
        mobile: fresh.mobile || '',
        role: String(fresh.role || 'staff').toLowerCase(),
        designation: (fresh.designation && String(fresh.designation).trim()) || defaultDesignationForRole(fresh.role),
      },
    });
  });

  // Get employee targets + live progress.
  // Primary admin (dhankundloans@gmail.com) sees ALL 5+ employees & full team summary.
  // Staff members see ONLY their own assigned targets.
  app.get('/api/v1/employee-targets', requireAdmin, async function (c) {
    await ensureUserSchema(c.env);
    await ensureDailyLeadsSchema(c.env);
    await ensureEmployeeTargetsSchema(c.env);

    const me = c.get('user');
    const isPrimary = isPrimaryAdminUser(c.env, me);
    const employeeFilter = (c.req.query('employee_id') || '').trim();
    const periodFilter = (c.req.query('period_type') || '').trim().toLowerCase();
    const statusFilter = (c.req.query('status') || '').trim().toLowerCase();

    let targetRows = [];
    if (isPrimary) {
      targetRows = await all(c.env, 'SELECT * FROM employee_targets ORDER BY start_date DESC, created_at DESC');
    } else {
      targetRows = await all(
        c.env,
        'SELECT * FROM employee_targets WHERE employee_id = ? OR lower(employee_email) = lower(?) ORDER BY start_date DESC, created_at DESC',
        [me.sub || '', me.email || '']
      );
    }

    if (employeeFilter && employeeFilter !== 'all' && isPrimary) {
      targetRows = targetRows.filter(function (r) { return String(r.employee_id) === employeeFilter; });
    }
    if (periodFilter && periodFilter !== 'all') {
      targetRows = targetRows.filter(function (r) { return String(r.period_type || '').toLowerCase() === periodFilter; });
    }
    if (statusFilter && statusFilter !== 'all') {
      targetRows = targetRows.filter(function (r) { return String(r.status || '').toLowerCase() === statusFilter; });
    }

    const leadRows = isPrimary
      ? await all(c.env, 'SELECT id, assigned_to, status, loan_amount, converted_loan_id, assigned_at, created_at, updated_at FROM daily_leads')
      : await all(
          c.env,
          'SELECT id, assigned_to, status, loan_amount, converted_loan_id, assigned_at, created_at, updated_at FROM daily_leads WHERE assigned_to = ? OR lower(assigned_to) = lower(?)',
          [me.sub || '', me.email || '']
        );

    const enriched = targetRows.map(function (row) {
      return computeTargetProgress(row, leadRows);
    });

    const summary = {
      total_targets: enriched.length,
      active_targets: 0,
      total_target_calls: 0,
      total_achieved_calls: 0,
      total_target_leads: 0,
      total_achieved_leads: 0,
      total_target_conversions: 0,
      total_achieved_conversions: 0,
      total_target_loan_amount: 0,
      total_achieved_loan_amount: 0,
      total_target_salary: 0,
    };

    for (const item of enriched) {
      if (item.status === 'active') summary.active_targets += 1;
      summary.total_target_calls += item.target_calls;
      summary.total_achieved_calls += item.achieved_calls;
      summary.total_target_leads += item.target_leads;
      summary.total_achieved_leads += item.achieved_leads;
      summary.total_target_conversions += item.target_conversions;
      summary.total_achieved_conversions += item.achieved_conversions;
      summary.total_target_loan_amount += item.target_loan_amount;
      summary.total_achieved_loan_amount += item.achieved_loan_amount;
      summary.total_target_salary += item.target_salary;
    }

    let employees = [];
    if (isPrimary) {
      const staffRows = await all(
        c.env,
        "SELECT id, email, name, mobile, role, designation, is_active FROM users WHERE lower(role) = 'staff' ORDER BY created_at ASC, name ASC"
      );
      employees = (staffRows || []).filter(isUserActive).map(function (u) {
        const empTargets = enriched.filter(function (t) { return t.employee_id === u.id; });
        const empAssignedLeads = (leadRows || []).filter(function (l) {
          return leadMatchesEmployee(l, u.id, u.email);
        });
        const empMonth = computeCurrentMonthSnapshot(empTargets);
        return {
          id: u.id,
          name: u.name || u.email || 'Employee',
          email: u.email || '',
          mobile: u.mobile || '',
          designation: (u.designation && String(u.designation).trim()) || defaultDesignationForRole(u.role),
          active_targets_count: empTargets.filter(function (t) { return t.status === 'active'; }).length,
          total_assigned_leads: empAssignedLeads.length,
          current_month: empMonth,
        };
      });
    }

    const currentMonth = computeCurrentMonthSnapshot(enriched);

    return c.json({
      is_primary_admin: isPrimary,
      viewer_email: me.email || '',
      summary: summary,
      current_month: currentMonth,
      employees: employees,
      targets: enriched,
    });
  });

  // Assign a target to one employee OR bulk-assign targets to all 5 employees at once.
  // Strictly restricted to main Administrator (dhankundloans@gmail.com).
  app.post('/api/v1/employee-targets', requireAdmin, requirePrimaryAdminForTargets, async function (c) {
    await ensureUserSchema(c.env);
    await ensureEmployeeTargetsSchema(c.env);

    const me = c.get('user');
    const body = await readJson(c);
    const items = Array.isArray(body && body.targets) ? body.targets : [body];
    if (!items.length) {
      return c.json({ error: 'At least one target entry is required' }, 400);
    }
    if (items.length > 50) {
      return c.json({ error: 'Maximum 50 targets can be assigned in one request' }, 400);
    }

    const staffRows = await all(
      c.env,
      "SELECT id, name, email, role, is_active FROM users WHERE lower(role) IN ('staff', 'admin')"
    );
    const empById = new Map();
    for (const u of staffRows || []) {
      if (isUserActive(u)) empById.set(String(u.id), u);
    }

    const now = nowIso();
    const created = [];

    for (let i = 0; i < items.length; i += 1) {
      const parsed = normalizeEmployeeTargetInput(items[i], { partial: false });
      if (parsed.error) {
        return c.json({ error: 'Item #' + (i + 1) + ': ' + parsed.error }, 400);
      }
      const emp = empById.get(parsed.data.employee_id);
      if (!emp) {
        return c.json({ error: 'Employee not found or inactive: ' + parsed.data.employee_id }, 404);
      }

      const row = {
        id: 'tgt_' + randomId(),
        employee_id: emp.id,
        employee_name: emp.name || emp.email || 'Employee',
        employee_email: emp.email || '',
        period_type: parsed.data.period_type,
        period_label: parsed.data.period_label,
        start_date: parsed.data.start_date,
        end_date: parsed.data.end_date,
        target_calls: parsed.data.target_calls,
        target_leads: parsed.data.target_leads,
        target_conversions: parsed.data.target_conversions,
        target_loan_amount: parsed.data.target_loan_amount,
        target_salary: parsed.data.target_salary || 0,
        notes: parsed.data.notes || null,
        status: parsed.data.status || 'active',
        assigned_by: me.sub || 'primary_admin',
        assigned_by_email: me.email || 'dhankundloans@gmail.com',
        created_at: now,
        updated_at: now,
      };
      await insertRow(c.env, 'employee_targets', row);
      created.push(row);
    }

    return c.json({
      success: true,
      created_count: created.length,
      target: created.length === 1 ? created[0] : undefined,
      targets: created,
    }, 201);
  });

  // Update an existing employee target (main Administrator only).
  app.put('/api/v1/employee-targets/:id', requireAdmin, requirePrimaryAdminForTargets, async function (c) {
    await ensureEmployeeTargetsSchema(c.env);
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT * FROM employee_targets WHERE id = ?', [id]);
    if (!existing) return c.json({ error: 'Target not found' }, 404);

    const body = await readJson(c);
    const parsed = normalizeEmployeeTargetInput(body, { partial: true });
    if (parsed.error) return c.json({ error: parsed.error }, 400);

    const effectiveStart = parsed.data.start_date || existing.start_date;
    const effectiveEnd = parsed.data.end_date || existing.end_date;
    if (effectiveEnd < effectiveStart) {
      return c.json({ error: 'end_date cannot be earlier than start_date' }, 400);
    }

    const patch = Object.assign({}, parsed.data, { updated_at: nowIso() });
    if (patch.employee_id && patch.employee_id !== existing.employee_id) {
      const emp = await first(
        c.env,
        "SELECT id, name, email, role, is_active FROM users WHERE id = ? AND lower(role) IN ('staff', 'admin')",
        [patch.employee_id]
      );
      if (!emp || !isUserActive(emp)) {
        return c.json({ error: 'Employee not found or inactive' }, 404);
      }
      patch.employee_name = emp.name || emp.email || 'Employee';
      patch.employee_email = emp.email || '';
    }

    await updateRow(c.env, 'employee_targets', 'id', id, patch);
    const updated = await first(c.env, 'SELECT * FROM employee_targets WHERE id = ?', [id]);
    return c.json({ success: true, target: updated });
  });

  // Delete an employee target (main Administrator only).
  app.delete('/api/v1/employee-targets/:id', requireAdmin, requirePrimaryAdminForTargets, async function (c) {
    await ensureEmployeeTargetsSchema(c.env);
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT id FROM employee_targets WHERE id = ?', [id]);
    if (!existing) return c.json({ error: 'Target not found' }, 404);
    await run(c.env, 'DELETE FROM employee_targets WHERE id = ?', [id]);
    return c.json({ success: true });
  });
}
