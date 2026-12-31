// CRM HR Module: Daily Attendance, Leave Applications (with 1 Paid Sick Leave/month),
// Admin-only One-Time Salary Profile Setup & Attendance-based Automatic Salary Slips.
//
// Access rules:
//   - Attendance & Leave Apply: All CRM users (staff & admin) can mark their own daily
//     attendance and apply for leave (including 1 Paid Sick Leave per month).
//   - Leave Approval, Team Attendance Register, Salary Profile Setup & Salary Slip Generation:
//     Strictly Admin only (role === 'admin', NOT staff).
//   - Viewing Salary Slips: Admin sees all employees' slips; Staff sees ONLY their own slips.

import { all, first, run, insertRow, updateRow, nowIso, randomId } from './db.js';

export const ATTENDANCE_STATUSES = ['present', 'half_day', 'wfh', 'on_leave', 'absent'];
export const LEAVE_TYPES = ['paid_sick', 'casual', 'unpaid', 'half_day'];
export const LEAVE_STATUSES = ['pending', 'approved', 'rejected'];
export const REGULARIZATION_REQUEST_STATUSES = ['present', 'half_day', 'wfh'];
export const REGULARIZATION_APPROVAL_STATUSES = ['pending', 'approved', 'rejected'];
export const PAID_SICK_LEAVE_MONTHLY_LIMIT = 1;

const MONTH_NAMES = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

let hrSchemaEnsured = false;

export function resetHrSchemaCache() {
  hrSchemaEnsured = false;
}

export async function ensureHrSchema(env) {
  if (hrSchemaEnsured || !env || !env.DB) return;
  try {
    await run(env, `CREATE TABLE IF NOT EXISTS employee_attendance (
      id TEXT PRIMARY KEY,
      employee_id TEXT NOT NULL,
      employee_name TEXT,
      employee_email TEXT,
      employee_role TEXT,
      attendance_date TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'present',
      check_in_at TEXT,
      check_out_at TEXT,
      notes TEXT,
      marked_by TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      UNIQUE (employee_id, attendance_date)
    )`);
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_emp_attendance_date ON employee_attendance (attendance_date DESC)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_emp_attendance_emp_date ON employee_attendance (employee_id, attendance_date DESC)');

    await run(env, `CREATE TABLE IF NOT EXISTS employee_leaves (
      id TEXT PRIMARY KEY,
      employee_id TEXT NOT NULL,
      employee_name TEXT,
      employee_email TEXT,
      employee_role TEXT,
      leave_type TEXT NOT NULL DEFAULT 'paid_sick',
      is_paid INTEGER NOT NULL DEFAULT 1,
      start_date TEXT NOT NULL,
      end_date TEXT NOT NULL,
      days_count REAL NOT NULL DEFAULT 1,
      reason TEXT,
      status TEXT NOT NULL DEFAULT 'pending',
      reviewed_by TEXT,
      reviewed_by_email TEXT,
      reviewed_at TEXT,
      review_remarks TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )`);
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_emp_leaves_emp ON employee_leaves (employee_id, start_date DESC)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_emp_leaves_status ON employee_leaves (status, created_at DESC)');

    await run(env, `CREATE TABLE IF NOT EXISTS employee_attendance_regularizations (
      id TEXT PRIMARY KEY,
      employee_id TEXT NOT NULL,
      employee_name TEXT,
      employee_email TEXT,
      employee_role TEXT,
      attendance_date TEXT NOT NULL,
      requested_status TEXT NOT NULL DEFAULT 'present',
      requested_check_in TEXT,
      requested_check_out TEXT,
      reason TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'pending',
      reviewed_by TEXT,
      reviewed_by_email TEXT,
      reviewed_at TEXT,
      review_remarks TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )`);
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_emp_att_reg_emp ON employee_attendance_regularizations (employee_id, attendance_date DESC)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_emp_att_reg_status ON employee_attendance_regularizations (status, created_at DESC)');

    await run(env, `CREATE TABLE IF NOT EXISTS employee_salary_profiles (
      employee_id TEXT PRIMARY KEY,
      employee_name TEXT,
      employee_email TEXT,
      employee_code TEXT,
      designation TEXT,
      basic_salary REAL NOT NULL DEFAULT 0,
      hra REAL NOT NULL DEFAULT 0,
      other_allowance REAL NOT NULL DEFAULT 0,
      fixed_deductions REAL NOT NULL DEFAULT 0,
      date_of_joining TEXT,
      bank_name TEXT,
      bank_account_number TEXT,
      bank_ifsc TEXT,
      pan_number TEXT,
      updated_by TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )`);

    await run(env, `CREATE TABLE IF NOT EXISTS employee_salary_slips (
      id TEXT PRIMARY KEY,
      employee_id TEXT NOT NULL,
      employee_name TEXT,
      employee_email TEXT,
      employee_code TEXT,
      designation TEXT,
      date_of_joining TEXT,
      year INTEGER NOT NULL,
      month INTEGER NOT NULL,
      period_label TEXT,
      basic_salary REAL NOT NULL DEFAULT 0,
      hra REAL NOT NULL DEFAULT 0,
      other_allowance REAL NOT NULL DEFAULT 0,
      fixed_deductions REAL NOT NULL DEFAULT 0,
      total_days_in_month INTEGER NOT NULL DEFAULT 30,
      eligible_days INTEGER NOT NULL DEFAULT 30,
      present_days REAL NOT NULL DEFAULT 0,
      half_days INTEGER NOT NULL DEFAULT 0,
      weekly_off_days INTEGER NOT NULL DEFAULT 0,
      paid_sick_leave_days REAL NOT NULL DEFAULT 0,
      unpaid_leave_days REAL NOT NULL DEFAULT 0,
      absent_days REAL NOT NULL DEFAULT 0,
      payable_days REAL NOT NULL DEFAULT 0,
      per_day_salary REAL NOT NULL DEFAULT 0,
      gross_salary REAL NOT NULL DEFAULT 0,
      attendance_deduction REAL NOT NULL DEFAULT 0,
      total_deductions REAL NOT NULL DEFAULT 0,
      net_salary REAL NOT NULL DEFAULT 0,
      status TEXT NOT NULL DEFAULT 'generated',
      notes TEXT,
      generated_by TEXT,
      generated_by_email TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      UNIQUE (employee_id, year, month)
    )`);
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_salary_slips_period ON employee_salary_slips (year DESC, month DESC)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_salary_slips_emp ON employee_salary_slips (employee_id, year DESC, month DESC)');

    hrSchemaEnsured = true;
  } catch (err) {
    console.error('ensureHrSchema warning:', err && err.message);
  }
}

export function getIstDateString(refDate) {
  const base = refDate instanceof Date ? refDate : new Date();
  const istMs = base.getTime() + (5.5 * 60 * 60 * 1000);
  return new Date(istMs).toISOString().slice(0, 10);
}

export function normalizeDateStr(raw) {
  const s = String(raw == null ? '' : raw).trim();
  if (!s) return null;
  const m = s.match(/^(\d{4})-(\d{2})-(\d{2})/);
  if (!m) return null;
  const y = Number(m[1]);
  const mo = Number(m[2]);
  const d = Number(m[3]);
  if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
  const dt = new Date(Date.UTC(y, mo - 1, d));
  if (dt.getUTCFullYear() !== y || dt.getUTCMonth() !== mo - 1 || dt.getUTCDate() !== d) return null;
  return `${m[1]}-${m[2]}-${m[3]}`;
}

export function enumerateDates(startDate, endDate) {
  const s = normalizeDateStr(startDate);
  const e = normalizeDateStr(endDate);
  if (!s || !e || e < s) return [];
  const out = [];
  let cur = new Date(s + 'T00:00:00.000Z');
  const end = new Date(e + 'T00:00:00.000Z');
  let guard = 0;
  while (cur <= end && guard < 366) {
    out.push(cur.toISOString().slice(0, 10));
    cur = new Date(cur.getTime() + 86400000);
    guard += 1;
  }
  return out;
}

export function isSundayDate(dateStr) {
  const dt = new Date(dateStr + 'T00:00:00.000Z');
  return dt.getUTCDay() === 0;
}

export function daysInMonth(year, month) {
  return new Date(Date.UTC(year, month, 0)).getUTCDate();
}

export function roundMoney(val) {
  return Math.round((Number(val) || 0) * 100) / 100;
}

/**
 * Parses a check-in / check-out time input for a given YYYY-MM-DD attendance date.
 * Accepts either 24-hour "HH:MM" (interpreted in IST +05:30) or an ISO-8601 timestamp.
 */
export function parseRegularizationTimestamp(dateStr, rawTime) {
  const s = String(rawTime == null ? '' : rawTime).trim();
  if (!s) return { value: null };
  const hhmm = s.match(/^([01]?\d|2[0-3]):([0-5]\d)(?::([0-5]\d))?$/);
  if (hhmm) {
    const hh = String(hhmm[1]).padStart(2, '0');
    const mm = String(hhmm[2]).padStart(2, '0');
    const ss = String(hhmm[3] || '00').padStart(2, '0');
    const dt = new Date(`${dateStr}T${hh}:${mm}:${ss}+05:30`);
    if (Number.isNaN(dt.getTime())) {
      return { error: 'Invalid time value.' };
    }
    return { value: dt.toISOString() };
  }
  const dt = new Date(s);
  if (Number.isNaN(dt.getTime())) {
    return { error: 'Invalid time format. Use HH:MM (24-hour) or ISO timestamp.' };
  }
  return { value: dt.toISOString() };
}

/**
 * Pure validation helper for Attendance Regularization requests.
 */
export function validateRegularizationInput(body, todayIst) {
  const b = body && typeof body === 'object' ? body : {};
  const effectiveToday = normalizeDateStr(todayIst) || getIstDateString();
  const attendanceDate = normalizeDateStr(b.attendance_date || b.date);
  if (!attendanceDate) {
    return { error: 'Valid attendance_date (YYYY-MM-DD) is required.' };
  }
  if (attendanceDate > effectiveToday) {
    return { error: 'Attendance regularization cannot be requested for a future date.' };
  }

  const rawReqStatus = String(b.requested_status || b.status || 'present').trim().toLowerCase();
  if (!REGULARIZATION_REQUEST_STATUSES.includes(rawReqStatus)) {
    return { error: 'Invalid requested_status. Allowed: present, half_day, wfh.' };
  }

  const reason = String(b.reason || '').trim().slice(0, 1000);
  if (!reason) {
    return { error: 'Please provide a reason for attendance regularization.' };
  }

  const parsedIn = parseRegularizationTimestamp(attendanceDate, b.requested_check_in ?? b.check_in_time);
  if (parsedIn.error) return { error: 'Invalid check-in time: ' + parsedIn.error };

  const parsedOut = parseRegularizationTimestamp(attendanceDate, b.requested_check_out ?? b.check_out_time);
  if (parsedOut.error) return { error: 'Invalid check-out time: ' + parsedOut.error };

  if (parsedIn.value && parsedOut.value && parsedOut.value < parsedIn.value) {
    return { error: 'Check-out time cannot be earlier than check-in time.' };
  }

  return {
    data: {
      attendance_date: attendanceDate,
      requested_status: rawReqStatus,
      requested_check_in: parsedIn.value,
      requested_check_out: parsedOut.value,
      reason,
    },
  };
}

export function countPaidSickDaysInMonth(leaveRows, yearMonthPrefix) {
  let used = 0;
  for (const row of leaveRows || []) {
    if (!row) continue;
    const st = String(row.status || '').toLowerCase();
    if (st === 'rejected') continue;
    if (String(row.leave_type || '').toLowerCase() !== 'paid_sick') continue;
    const dates = enumerateDates(row.start_date, row.end_date);
    for (const d of dates) {
      if (d.startsWith(yearMonthPrefix)) {
        used += 1;
      }
    }
  }
  return used;
}

/**
 * Pure salary calculation engine based on Basic Salary, Date of Joining,
 * Monthly Attendance, Weekly Offs (Sundays), and Approved Leaves (including 1 Paid Sick Leave/month).
 */
export function computeMonthlySalarySlip({
  employee,
  profile,
  year,
  month,
  attendanceRows,
  leaveRows,
  todayIst,
}) {
  const y = Number(year);
  const m = Number(month);
  const totalDays = daysInMonth(y, m);
  const ymPrefix = `${String(y).padStart(4, '0')}-${String(m).padStart(2, '0')}`;
  const monthStart = `${ymPrefix}-01`;
  const monthEnd = `${ymPrefix}-${String(totalDays).padStart(2, '0')}`;
  const periodLabel = `${MONTH_NAMES[m - 1] || m} ${y}`;

  const basicSalary = roundMoney(profile && profile.basic_salary);
  const hra = roundMoney(profile && profile.hra);
  const otherAllowance = roundMoney(profile && profile.other_allowance);
  const fixedDeductions = roundMoney(profile && profile.fixed_deductions);
  const monthlyPackage = roundMoney(basicSalary + hra + otherAllowance);
  const doj = normalizeDateStr(profile && profile.date_of_joining);

  // Build maps for attendance & approved leaves in the target month
  const attendanceByDate = new Map();
  for (const a of attendanceRows || []) {
    const d = normalizeDateStr(a && a.attendance_date);
    if (d && d.startsWith(ymPrefix)) {
      attendanceByDate.set(d, String(a.status || 'present').trim().toLowerCase());
    }
  }

  const approvedLeaveByDate = new Map();
  for (const lv of leaveRows || []) {
    if (!lv || String(lv.status || '').trim().toLowerCase() !== 'approved') continue;
    const lType = String(lv.leave_type || 'unpaid').trim().toLowerCase();
    const dates = enumerateDates(lv.start_date, lv.end_date);
    for (const d of dates) {
      if (d.startsWith(ymPrefix)) {
        // Paid sick takes precedence over unpaid if overlapping
        if (!approvedLeaveByDate.has(d) || lType === 'paid_sick') {
          approvedLeaveByDate.set(d, lType);
        }
      }
    }
  }

  // Determine eligible range based on Date of Joining (DOJ)
  let eligibleStartDay = 1;
  if (doj) {
    if (doj > monthEnd) {
      // Joined after this month
      eligibleStartDay = totalDays + 1;
    } else if (doj >= monthStart && doj <= monthEnd) {
      eligibleStartDay = Number(doj.slice(8, 10));
    }
  }

  const effectiveToday = normalizeDateStr(todayIst) || getIstDateString();
  const eligibleDays = Math.max(0, totalDays - eligibleStartDay + 1);

  let presentDays = 0;
  let halfDays = 0;
  let weeklyOffDays = 0;
  let paidSickLeaveDays = 0;
  let unpaidLeaveDays = 0;
  let absentDays = 0;

  for (let day = eligibleStartDay; day <= totalDays; day += 1) {
    const dateStr = `${ymPrefix}-${String(day).padStart(2, '0')}`;
    const isFuture = dateStr > effectiveToday;
    const attStatus = attendanceByDate.get(dateStr);
    const leaveType = approvedLeaveByDate.get(dateStr);

    if (isSundayDate(dateStr)) {
      // Sundays are paid weekly offs (credited if employee was active at least 1 day in the month, handled below)
      if (attStatus === 'present' || attStatus === 'wfh') {
        presentDays += 1;
      } else if (!isFuture) {
        weeklyOffDays += 1;
      }
      continue;
    }

    if (attStatus === 'present' || attStatus === 'wfh') {
      presentDays += 1;
    } else if (attStatus === 'half_day') {
      halfDays += 1;
    } else if (attStatus === 'absent') {
      absentDays += 1;
    } else if (attStatus === 'on_leave' || leaveType) {
      if (leaveType === 'paid_sick' && paidSickLeaveDays < PAID_SICK_LEAVE_MONTHLY_LIMIT) {
        paidSickLeaveDays += 1;
      } else if (leaveType === 'half_day') {
        halfDays += 1;
      } else {
        unpaidLeaveDays += 1;
      }
    } else if (!isFuture) {
      absentDays += 1;
    }
  }

  // If employee had zero worked / paid-leave days in the month, Sundays alone do not pay salary
  const workedOrPaidLeave = presentDays + (halfDays * 0.5) + paidSickLeaveDays;
  const creditedWeeklyOffs = workedOrPaidLeave > 0 ? weeklyOffDays : 0;

  const payableDays = Math.min(
    eligibleDays,
    roundMoney(presentDays + (halfDays * 0.5) + paidSickLeaveDays + creditedWeeklyOffs)
  );

  const perDaySalary = totalDays > 0 ? roundMoney(monthlyPackage / totalDays) : 0;
  const earnedGross = totalDays > 0 ? roundMoney((monthlyPackage / totalDays) * payableDays) : 0;
  const attendanceDeduction = roundMoney(Math.max(0, monthlyPackage - earnedGross));
  const appliedFixedDeduction = payableDays > 0 ? Math.min(fixedDeductions, earnedGross) : 0;
  const totalDeductions = roundMoney(attendanceDeduction + appliedFixedDeduction);
  const netSalary = roundMoney(Math.max(0, earnedGross - appliedFixedDeduction));

  return {
    employee_id: employee.id,
    employee_name: (profile && profile.employee_name) || employee.name || employee.email || 'Employee',
    employee_email: employee.email || (profile && profile.employee_email) || '',
    employee_code: (profile && profile.employee_code) || `DK-EMP-${String(employee.id || '').slice(-4).toUpperCase()}`,
    designation: (profile && profile.designation) || employee.designation || 'Relationship Executive',
    date_of_joining: doj || null,
    year: y,
    month: m,
    period_label: periodLabel,
    basic_salary: basicSalary,
    hra,
    other_allowance: otherAllowance,
    fixed_deductions: appliedFixedDeduction,
    total_days_in_month: totalDays,
    eligible_days: eligibleDays,
    present_days: presentDays,
    half_days: halfDays,
    weekly_off_days: creditedWeeklyOffs,
    paid_sick_leave_days: paidSickLeaveDays,
    unpaid_leave_days: unpaidLeaveDays,
    absent_days: absentDays,
    payable_days: payableDays,
    per_day_salary: perDaySalary,
    gross_salary: earnedGross,
    attendance_deduction: attendanceDeduction,
    total_deductions: totalDeductions,
    net_salary: netSalary,
    status: 'generated',
  };
}

function escapeHtml(str) {
  return String(str == null ? '' : str)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#039;');
}

function formatInr(amount) {
  const num = Number(amount) || 0;
  return '₹' + num.toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
}

export function renderSalarySlipHtml(slip, profile) {
  const monthlyGross = roundMoney((Number(slip.basic_salary) || 0) + (Number(slip.hra) || 0) + (Number(slip.other_allowance) || 0));
  const bankLine = profile && (profile.bank_name || profile.bank_account_number)
    ? `${escapeHtml(profile.bank_name || '')} ${profile.bank_account_number ? '• A/C: ' + escapeHtml(profile.bank_account_number) : ''} ${profile.bank_ifsc ? '• IFSC: ' + escapeHtml(profile.bank_ifsc) : ''}`
    : 'As per company records';

  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>Salary Slip — ${escapeHtml(slip.employee_name)} (${escapeHtml(slip.period_label)})</title>
<style>
  * { box-sizing: border-box; }
  body { margin: 0; padding: 24px; font-family: 'Segoe UI', system-ui, -apple-system, sans-serif; background: #f1f5f9; color: #0f172a; }
  .sheet { max-width: 820px; margin: 0 auto; background: #fff; border: 1px solid #cbd5e1; border-radius: 12px; overflow: hidden; box-shadow: 0 10px 30px rgba(15,23,42,0.08); }
  .header { background: linear-gradient(135deg, #093a7a, #1e40af); color: #fff; padding: 24px 28px; display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 12px; }
  .company { font-size: 20px; font-weight: 800; letter-spacing: 0.3px; }
  .sub { font-size: 12px; color: #bfdbfe; margin-top: 4px; }
  .badge { background: rgba(255,255,255,0.16); padding: 8px 14px; border-radius: 8px; font-weight: 700; font-size: 14px; }
  .body { padding: 24px 28px; }
  .grid { display: grid; grid-template-columns: repeat(2, 1fr); gap: 10px 24px; padding: 16px; background: #f8fafc; border: 1px solid #e2e8f0; border-radius: 10px; margin-bottom: 20px; font-size: 13.5px; }
  .row-item { display: flex; justify-content: space-between; gap: 8px; border-bottom: 1px dashed #e2e8f0; padding-bottom: 6px; }
  .label { color: #64748b; font-weight: 500; }
  .val { color: #0f172a; font-weight: 600; text-align: right; }
  .att-strip { display: grid; grid-template-columns: repeat(6, 1fr); gap: 8px; margin-bottom: 20px; }
  .att-box { background: #eff6ff; border: 1px solid #bfdbfe; border-radius: 8px; padding: 10px 8px; text-align: center; }
  .att-num { font-size: 18px; font-weight: 800; color: #093a7a; }
  .att-lbl { font-size: 11px; color: #475569; margin-top: 2px; }
  table { width: 100%; border-collapse: collapse; margin-bottom: 20px; font-size: 14px; }
  th, td { border: 1px solid #e2e8f0; padding: 10px 14px; text-align: left; }
  th { background: #f1f5f9; color: #334155; font-weight: 700; }
  td.num, th.num { text-align: right; }
  .net-box { background: #ecfdf5; border: 1.5px solid #10b981; border-radius: 10px; padding: 16px 20px; display: flex; justify-content: space-between; align-items: center; margin-bottom: 18px; }
  .net-label { font-size: 15px; font-weight: 700; color: #065f46; }
  .net-val { font-size: 24px; font-weight: 800; color: #047857; }
  .foot { font-size: 12px; color: #64748b; display: flex; justify-content: space-between; border-top: 1px solid #e2e8f0; padding-top: 14px; flex-wrap: wrap; gap: 8px; }
  .actions { max-width: 820px; margin: 16px auto 0; display: flex; justify-content: flex-end; gap: 10px; }
  .btn { padding: 10px 20px; border-radius: 8px; border: none; background: #093a7a; color: #fff; font-weight: 600; cursor: pointer; font-size: 14px; }
  @media print {
    body { background: #fff; padding: 0; }
    .sheet { box-shadow: none; border: none; }
    .actions { display: none; }
  }
  @media (max-width: 640px) {
    .grid { grid-template-columns: 1fr; }
    .att-strip { grid-template-columns: repeat(3, 1fr); }
  }
</style>
</head>
<body>
  <div class="sheet">
    <div class="header">
      <div>
        <div class="company">DHANKUND GLOBAL PRIVATE LIMITED</div>
        <div class="sub">LG Floor, Glass Cabin No. 2, Orbit Mall, Vijaynagar, Indore 452010 • info@dhankund.com</div>
      </div>
      <div class="badge">PAYSLIP • ${escapeHtml(slip.period_label)}</div>
    </div>
    <div class="body">
      <div class="grid">
        <div class="row-item"><span class="label">Employee Name</span><span class="val">${escapeHtml(slip.employee_name)}</span></div>
        <div class="row-item"><span class="label">Employee Code</span><span class="val">${escapeHtml(slip.employee_code || '-')}</span></div>
        <div class="row-item"><span class="label">Designation</span><span class="val">${escapeHtml(slip.designation || '-')}</span></div>
        <div class="row-item"><span class="label">Date of Joining</span><span class="val">${escapeHtml(slip.date_of_joining || '-')}</span></div>
        <div class="row-item"><span class="label">Email</span><span class="val">${escapeHtml(slip.employee_email || '-')}</span></div>
        <div class="row-item"><span class="label">Bank / Payment Info</span><span class="val">${bankLine}</span></div>
      </div>

      <div class="att-strip">
        <div class="att-box"><div class="att-num">${slip.total_days_in_month}</div><div class="att-lbl">Month Days</div></div>
        <div class="att-box"><div class="att-num">${slip.present_days}</div><div class="att-lbl">Present</div></div>
        <div class="att-box"><div class="att-num">${slip.half_days}</div><div class="att-lbl">Half Days</div></div>
        <div class="att-box"><div class="att-num">${slip.paid_sick_leave_days}</div><div class="att-lbl">Paid Sick Leave</div></div>
        <div class="att-box"><div class="att-num">${Number(slip.unpaid_leave_days) + Number(slip.absent_days)}</div><div class="att-lbl">Unpaid / Absent</div></div>
        <div class="att-box" style="background:#ecfdf5;border-color:#a7f3d0;"><div class="att-num" style="color:#047857;">${slip.payable_days}</div><div class="att-lbl">Payable Days</div></div>
      </div>

      <table>
        <thead>
          <tr>
            <th>Earnings</th>
            <th class="num">Monthly Rate</th>
            <th>Deductions</th>
            <th class="num">Amount</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td>Basic Salary</td>
            <td class="num">${formatInr(slip.basic_salary)}</td>
            <td>Attendance / Leave Proration</td>
            <td class="num">${formatInr(slip.attendance_deduction)}</td>
          </tr>
          <tr>
            <td>HRA</td>
            <td class="num">${formatInr(slip.hra)}</td>
            <td>Fixed Deductions (PF/TDS/Other)</td>
            <td class="num">${formatInr(slip.fixed_deductions)}</td>
          </tr>
          <tr>
            <td>Other Allowances</td>
            <td class="num">${formatInr(slip.other_allowance)}</td>
            <td></td>
            <td class="num"></td>
          </tr>
          <tr>
            <th>Gross Monthly Package</th>
            <th class="num">${formatInr(monthlyGross)}</th>
            <th>Total Deductions</th>
            <th class="num">${formatInr(slip.total_deductions)}</th>
          </tr>
        </tbody>
      </table>

      <div class="net-box">
        <div>
          <div class="net-label">NET PAYABLE SALARY</div>
          <div style="font-size:12px;color:#047857;margin-top:2px;">Per Day Rate: ${formatInr(slip.per_day_salary)} × ${slip.payable_days} Payable Days (incl. ${slip.weekly_off_days} Weekly Offs &amp; ${slip.paid_sick_leave_days} Paid Sick Leave)</div>
        </div>
        <div class="net-val">${formatInr(slip.net_salary)}</div>
      </div>

      <div class="foot">
        <span>Generated automatically by Dhankund CRM Attendance &amp; Payroll System</span>
        <span>Generated on: ${escapeHtml((slip.updated_at || slip.created_at || '').slice(0, 10))}</span>
      </div>
    </div>
  </div>
  <div class="actions">
    <button class="btn" onclick="window.print()">Print / Save as PDF</button>
  </div>
</body>
</html>`;
}

export function registerHrAttendanceSalaryRoutes(app, deps) {
  const {
    requireAdmin,
    requireStrictAdmin,
    isStrictAdminUser,
    verifyRequestUser,
    signFileKey,
    verifyFileKey,
    readJson,
    ensureUserSchema,
  } = deps;

  // ==================== 1. DAILY ATTENDANCE ====================

  // Mark daily attendance (Employees & Admin can mark their own; Admin can also mark/update any employee)
  app.post('/api/v1/attendance/mark', requireAdmin, async function (c) {
    await ensureUserSchema(c.env);
    await ensureHrSchema(c.env);
    const me = c.get('user');
    const isStrictAdmin = isStrictAdminUser(me);
    const b = await readJson(c);

    const todayIst = getIstDateString();
    const targetEmpId = (isStrictAdmin && b.employee_id && String(b.employee_id).trim())
      ? String(b.employee_id).trim()
      : me.sub;
    const requestedDate = normalizeDateStr(b.attendance_date || b.date);
    const attendanceDate = (isStrictAdmin && requestedDate) ? requestedDate : todayIst;

    if (!isStrictAdmin && requestedDate && requestedDate !== todayIst) {
      return c.json({ error: 'Employees can only mark attendance for today.' }, 403);
    }

    const emp = await first(
      c.env,
      "SELECT id, name, email, role, is_active FROM users WHERE id = ? AND lower(role) IN ('staff', 'admin')",
      [targetEmpId]
    );
    if (!emp) return c.json({ error: 'Employee not found' }, 404);

    const action = String(b.action || '').trim().toLowerCase();
    const rawStatus = String(b.status || 'present').trim().toLowerCase();
    const status = ATTENDANCE_STATUSES.includes(rawStatus) ? rawStatus : 'present';
    const notes = b.notes !== undefined ? String(b.notes || '').trim().slice(0, 500) : undefined;
    const now = nowIso();

    const existing = await first(
      c.env,
      'SELECT * FROM employee_attendance WHERE employee_id = ? AND attendance_date = ?',
      [emp.id, attendanceDate]
    );

    if (action === 'check_out') {
      if (!existing) {
        return c.json({ error: 'Please mark Check-In before Check-Out.' }, 400);
      }
      const patch = {
        check_out_at: now,
        updated_at: now,
      };
      if (notes !== undefined) patch.notes = notes || existing.notes;
      await updateRow(c.env, 'employee_attendance', 'id', existing.id, patch);
      const updated = await first(c.env, 'SELECT * FROM employee_attendance WHERE id = ?', [existing.id]);
      return c.json({ success: true, attendance: updated });
    }

    if (existing) {
      const patch = {
        status,
        check_in_at: existing.check_in_at || now,
        updated_at: now,
        marked_by: me.sub,
      };
      if (b.check_out_at) patch.check_out_at = String(b.check_out_at);
      if (notes !== undefined) patch.notes = notes || null;
      await updateRow(c.env, 'employee_attendance', 'id', existing.id, patch);
      const updated = await first(c.env, 'SELECT * FROM employee_attendance WHERE id = ?', [existing.id]);
      return c.json({ success: true, attendance: updated, updated: true });
    }

    const id = 'att_' + randomId();
    const row = {
      id,
      employee_id: emp.id,
      employee_name: emp.name || emp.email || 'Employee',
      employee_email: emp.email || '',
      employee_role: String(emp.role || 'staff').toLowerCase(),
      attendance_date: attendanceDate,
      status,
      check_in_at: now,
      check_out_at: null,
      notes: notes || null,
      marked_by: me.sub,
      created_at: now,
      updated_at: now,
    };
    await insertRow(c.env, 'employee_attendance', row);
    return c.json({ success: true, attendance: row }, 201);
  });

  // Get attendance records (Staff: own only; Admin: all employees + own)
  app.get('/api/v1/attendance', requireAdmin, async function (c) {
    await ensureUserSchema(c.env);
    await ensureHrSchema(c.env);
    const me = c.get('user');
    const isStrictAdmin = isStrictAdminUser(me);
    const todayIst = getIstDateString();
    const nowYear = Number(todayIst.slice(0, 4));
    const nowMonth = Number(todayIst.slice(5, 7));

    const year = Number(c.req.query('year') || nowYear) || nowYear;
    const month = Number(c.req.query('month') || nowMonth) || nowMonth;
    const ymPrefix = `${String(year).padStart(4, '0')}-${String(month).padStart(2, '0')}`;
    const empFilter = (c.req.query('employee_id') || '').trim();

    let rows;
    if (isStrictAdmin) {
      if (empFilter && empFilter !== 'all') {
        rows = await all(
          c.env,
          'SELECT * FROM employee_attendance WHERE employee_id = ? AND attendance_date LIKE ? ORDER BY attendance_date DESC, created_at DESC',
          [empFilter, ymPrefix + '%']
        );
      } else {
        rows = await all(
          c.env,
          'SELECT * FROM employee_attendance WHERE attendance_date LIKE ? ORDER BY attendance_date DESC, employee_name ASC',
          [ymPrefix + '%']
        );
      }
    } else {
      rows = await all(
        c.env,
        'SELECT * FROM employee_attendance WHERE employee_id = ? AND attendance_date LIKE ? ORDER BY attendance_date DESC',
        [me.sub, ymPrefix + '%']
      );
    }

    const myToday = await first(
      c.env,
      'SELECT * FROM employee_attendance WHERE employee_id = ? AND attendance_date = ?',
      [me.sub, todayIst]
    );

    const todayAll = isStrictAdmin
      ? await all(c.env, 'SELECT * FROM employee_attendance WHERE attendance_date = ? ORDER BY employee_name ASC', [todayIst])
      : [];

    return c.json({
      today_date: todayIst,
      year,
      month,
      is_admin: isStrictAdmin,
      my_today: myToday || null,
      today_records: todayAll,
      records: rows || [],
    });
  });

  // ==================== 2. LEAVE APPLICATIONS (WITH 1 PAID SICK LEAVE / MONTH) ====================

  app.post('/api/v1/leaves', requireAdmin, async function (c) {
    await ensureUserSchema(c.env);
    await ensureHrSchema(c.env);
    const me = c.get('user');
    const isStrictAdmin = isStrictAdminUser(me);
    const b = await readJson(c);

    const startDate = normalizeDateStr(b.start_date);
    const endDate = normalizeDateStr(b.end_date || b.start_date);
    if (!startDate || !endDate) {
      return c.json({ error: 'Valid start_date and end_date (YYYY-MM-DD) are required.' }, 400);
    }
    if (endDate < startDate) {
      return c.json({ error: 'end_date cannot be earlier than start_date.' }, 400);
    }

    const dates = enumerateDates(startDate, endDate);
    if (dates.length === 0 || dates.length > 31) {
      return c.json({ error: 'Leave duration must be between 1 and 31 days.' }, 400);
    }

    const rawType = String(b.leave_type || 'paid_sick').trim().toLowerCase();
    if (!LEAVE_TYPES.includes(rawType)) {
      return c.json({ error: 'Invalid leave_type. Allowed: paid_sick, casual, unpaid, half_day.' }, 400);
    }

    const reason = String(b.reason || '').trim().slice(0, 1000);
    if (!reason) {
      return c.json({ error: 'Please provide a reason for your leave application.' }, 400);
    }

    const isPaid = rawType === 'paid_sick' ? 1 : 0;
    const daysCount = rawType === 'half_day' ? 0.5 : dates.length;

    // Enforce Paid 1 Sick Leave per calendar month
    if (rawType === 'paid_sick') {
      if (dates.length > PAID_SICK_LEAVE_MONTHLY_LIMIT) {
        return c.json({
          error: `Only ${PAID_SICK_LEAVE_MONTHLY_LIMIT} Paid Sick Leave is allowed per month. Please apply for 1 day as Paid Sick Leave and remaining days as Unpaid/Casual Leave.`,
        }, 400);
      }
      const targetYm = startDate.slice(0, 7);
      const existingLeaves = await all(
        c.env,
        "SELECT start_date, end_date, leave_type, status FROM employee_leaves WHERE employee_id = ? AND lower(leave_type) = 'paid_sick' AND lower(status) <> 'rejected'",
        [me.sub]
      );
      const usedCount = countPaidSickDaysInMonth(existingLeaves, targetYm);
      if (usedCount + dates.length > PAID_SICK_LEAVE_MONTHLY_LIMIT) {
        return c.json({
          error: `You have already used your ${PAID_SICK_LEAVE_MONTHLY_LIMIT} Paid Sick Leave for ${targetYm}. Please select Unpaid or Casual Leave instead.`,
        }, 400);
      }
    }

    const emp = await first(c.env, 'SELECT id, name, email, role FROM users WHERE id = ?', [me.sub]);
    const now = nowIso();
    const autoApprove = isStrictAdmin;
    const row = {
      id: 'lv_' + randomId(),
      employee_id: me.sub,
      employee_name: (emp && emp.name) || me.name || me.email || 'Employee',
      employee_email: (emp && emp.email) || me.email || '',
      employee_role: String((emp && emp.role) || me.role || 'staff').toLowerCase(),
      leave_type: rawType,
      is_paid: isPaid,
      start_date: startDate,
      end_date: endDate,
      days_count: daysCount,
      reason,
      status: autoApprove ? 'approved' : 'pending',
      reviewed_by: autoApprove ? me.sub : null,
      reviewed_by_email: autoApprove ? (me.email || '') : null,
      reviewed_at: autoApprove ? now : null,
      review_remarks: autoApprove ? 'Self-approved by Admin' : null,
      created_at: now,
      updated_at: now,
    };

    await insertRow(c.env, 'employee_leaves', row);
    return c.json({ success: true, leave: row }, 201);
  });

  app.get('/api/v1/leaves', requireAdmin, async function (c) {
    await ensureHrSchema(c.env);
    const me = c.get('user');
    const isStrictAdmin = isStrictAdminUser(me);
    const statusFilter = (c.req.query('status') || '').trim().toLowerCase();
    const empFilter = (c.req.query('employee_id') || '').trim();
    const todayIst = getIstDateString();
    const ym = (c.req.query('month_prefix') || todayIst.slice(0, 7)).trim();

    let rows;
    if (isStrictAdmin) {
      rows = await all(c.env, 'SELECT * FROM employee_leaves ORDER BY created_at DESC');
      if (empFilter && empFilter !== 'all') {
        rows = rows.filter((r) => String(r.employee_id) === empFilter);
      }
    } else {
      rows = await all(
        c.env,
        'SELECT * FROM employee_leaves WHERE employee_id = ? ORDER BY created_at DESC',
        [me.sub]
      );
    }

    if (statusFilter && statusFilter !== 'all') {
      rows = (rows || []).filter((r) => String(r.status || '').toLowerCase() === statusFilter);
    }

    const myPaidSickRows = await all(
      c.env,
      "SELECT start_date, end_date, leave_type, status FROM employee_leaves WHERE employee_id = ? AND lower(leave_type) = 'paid_sick' AND lower(status) <> 'rejected'",
      [me.sub]
    );
    const paidSickUsed = countPaidSickDaysInMonth(myPaidSickRows, ym);
    const pendingCount = isStrictAdmin
      ? (await all(c.env, "SELECT id FROM employee_leaves WHERE lower(status) = 'pending'")).length
      : 0;

    return c.json({
      is_admin: isStrictAdmin,
      month_prefix: ym,
      paid_sick_quota: PAID_SICK_LEAVE_MONTHLY_LIMIT,
      paid_sick_used: paidSickUsed,
      paid_sick_remaining: Math.max(0, PAID_SICK_LEAVE_MONTHLY_LIMIT - paidSickUsed),
      pending_count: pendingCount,
      leaves: rows || [],
    });
  });

  // Approve or reject leave request (Strictly Admin only)
  app.patch('/api/v1/leaves/:id/status', requireAdmin, requireStrictAdmin, async function (c) {
    await ensureHrSchema(c.env);
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT * FROM employee_leaves WHERE id = ?', [id]);
    if (!existing) return c.json({ error: 'Leave request not found' }, 404);

    const me = c.get('user');
    const b = await readJson(c);
    const newStatus = String(b.status || '').trim().toLowerCase();
    if (!LEAVE_STATUSES.includes(newStatus)) {
      return c.json({ error: 'Invalid status. Allowed: pending, approved, rejected.' }, 400);
    }

    const now = nowIso();
    const remarks = String(b.review_remarks || b.remarks || '').trim().slice(0, 500) || null;
    await updateRow(c.env, 'employee_leaves', 'id', id, {
      status: newStatus,
      reviewed_by: me.sub,
      reviewed_by_email: me.email || '',
      reviewed_at: now,
      review_remarks: remarks,
      updated_at: now,
    });

    // When approved, reflect on_leave in employee_attendance for dates without present attendance
    if (newStatus === 'approved') {
      const leaveDates = enumerateDates(existing.start_date, existing.end_date);
      const attStatus = String(existing.leave_type || '').toLowerCase() === 'half_day' ? 'half_day' : 'on_leave';
      for (const d of leaveDates) {
        const curAtt = await first(
          c.env,
          'SELECT id, status FROM employee_attendance WHERE employee_id = ? AND attendance_date = ?',
          [existing.employee_id, d]
        );
        if (!curAtt) {
          await insertRow(c.env, 'employee_attendance', {
            id: 'att_' + randomId(),
            employee_id: existing.employee_id,
            employee_name: existing.employee_name || 'Employee',
            employee_email: existing.employee_email || '',
            employee_role: existing.employee_role || 'staff',
            attendance_date: d,
            status: attStatus,
            check_in_at: null,
            check_out_at: null,
            notes: `Approved ${existing.leave_type} leave`,
            marked_by: me.sub,
            created_at: now,
            updated_at: now,
          });
        }
      }
    }

    const fresh = await first(c.env, 'SELECT * FROM employee_leaves WHERE id = ?', [id]);
    return c.json({ success: true, leave: fresh });
  });

  // ==================== 2B. ATTENDANCE REGULARIZATION ====================

  async function applyRegularizationToAttendance(env, reg, reviewerId, now) {
    const existingAtt = await first(
      env,
      'SELECT * FROM employee_attendance WHERE employee_id = ? AND attendance_date = ?',
      [reg.employee_id, reg.attendance_date]
    );
    const noteText = `Regularized: ${String(reg.reason || '').trim()}`.slice(0, 500);
    if (existingAtt) {
      await updateRow(env, 'employee_attendance', 'id', existingAtt.id, {
        status: reg.requested_status || 'present',
        check_in_at: reg.requested_check_in || existingAtt.check_in_at || now,
        check_out_at: reg.requested_check_out || existingAtt.check_out_at || null,
        notes: noteText,
        marked_by: reviewerId,
        updated_at: now,
      });
    } else {
      await insertRow(env, 'employee_attendance', {
        id: 'att_' + randomId(),
        employee_id: reg.employee_id,
        employee_name: reg.employee_name || 'Employee',
        employee_email: reg.employee_email || '',
        employee_role: reg.employee_role || 'staff',
        attendance_date: reg.attendance_date,
        status: reg.requested_status || 'present',
        check_in_at: reg.requested_check_in || now,
        check_out_at: reg.requested_check_out || null,
        notes: noteText,
        marked_by: reviewerId,
        created_at: now,
        updated_at: now,
      });
    }
  }

  // Submit attendance regularization request (Employees & Admin)
  app.post('/api/v1/attendance/regularizations', requireAdmin, async function (c) {
    await ensureUserSchema(c.env);
    await ensureHrSchema(c.env);
    const me = c.get('user');
    const isStrictAdmin = isStrictAdminUser(me);
    const b = await readJson(c);
    const todayIst = getIstDateString();

    const validated = validateRegularizationInput(b, todayIst);
    if (validated.error) return c.json({ error: validated.error }, 400);
    const d = validated.data;

    const targetEmpId = (isStrictAdmin && b.employee_id && String(b.employee_id).trim())
      ? String(b.employee_id).trim()
      : me.sub;

    const emp = await first(
      c.env,
      "SELECT id, name, email, role FROM users WHERE id = ? AND lower(role) IN ('staff', 'admin')",
      [targetEmpId]
    );
    if (!emp) return c.json({ error: 'Employee not found' }, 404);

    // Prevent duplicate pending regularization request for the same employee and date
    const existingPending = await first(
      c.env,
      "SELECT id FROM employee_attendance_regularizations WHERE employee_id = ? AND attendance_date = ? AND lower(status) = 'pending'",
      [emp.id, d.attendance_date]
    );
    if (existingPending) {
      return c.json({ error: 'A pending regularization request already exists for this date.' }, 409);
    }

    const now = nowIso();
    const autoApprove = isStrictAdmin;
    const row = {
      id: 'reg_' + randomId(),
      employee_id: emp.id,
      employee_name: (emp && emp.name) || me.name || me.email || 'Employee',
      employee_email: (emp && emp.email) || me.email || '',
      employee_role: String((emp && emp.role) || me.role || 'staff').toLowerCase(),
      attendance_date: d.attendance_date,
      requested_status: d.requested_status,
      requested_check_in: d.requested_check_in,
      requested_check_out: d.requested_check_out,
      reason: d.reason,
      status: autoApprove ? 'approved' : 'pending',
      reviewed_by: autoApprove ? me.sub : null,
      reviewed_by_email: autoApprove ? (me.email || '') : null,
      reviewed_at: autoApprove ? now : null,
      review_remarks: autoApprove ? 'Auto-approved by Admin' : null,
      created_at: now,
      updated_at: now,
    };

    await insertRow(c.env, 'employee_attendance_regularizations', row);
    if (autoApprove) {
      await applyRegularizationToAttendance(c.env, row, me.sub, now);
    }
    return c.json({ success: true, regularization: row }, 201);
  });

  // List attendance regularization requests (Staff: own only; Admin: all employees)
  app.get('/api/v1/attendance/regularizations', requireAdmin, async function (c) {
    await ensureHrSchema(c.env);
    const me = c.get('user');
    const isStrictAdmin = isStrictAdminUser(me);
    const statusFilter = (c.req.query('status') || '').trim().toLowerCase();
    const empFilter = (c.req.query('employee_id') || '').trim();
    const ymFilter = (c.req.query('month_prefix') || '').trim();

    let rows;
    if (isStrictAdmin) {
      rows = await all(c.env, 'SELECT * FROM employee_attendance_regularizations ORDER BY created_at DESC');
      if (empFilter && empFilter !== 'all') {
        rows = (rows || []).filter((r) => String(r.employee_id) === empFilter);
      }
    } else {
      rows = await all(
        c.env,
        'SELECT * FROM employee_attendance_regularizations WHERE employee_id = ? ORDER BY created_at DESC',
        [me.sub]
      );
    }

    if (statusFilter && statusFilter !== 'all') {
      rows = (rows || []).filter((r) => String(r.status || '').toLowerCase() === statusFilter);
    }
    if (ymFilter && ymFilter !== 'all') {
      rows = (rows || []).filter((r) => String(r.attendance_date || '').startsWith(ymFilter));
    }

    const pendingCount = isStrictAdmin
      ? (await all(c.env, "SELECT id FROM employee_attendance_regularizations WHERE lower(status) = 'pending'")).length
      : 0;

    return c.json({
      is_admin: isStrictAdmin,
      pending_count: pendingCount,
      regularizations: rows || [],
    });
  });

  // Approve or reject attendance regularization request (Strictly Admin only)
  app.patch('/api/v1/attendance/regularizations/:id/status', requireAdmin, requireStrictAdmin, async function (c) {
    await ensureHrSchema(c.env);
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT * FROM employee_attendance_regularizations WHERE id = ?', [id]);
    if (!existing) return c.json({ error: 'Regularization request not found' }, 404);

    const me = c.get('user');
    const b = await readJson(c);
    const newStatus = String(b.status || '').trim().toLowerCase();
    if (!REGULARIZATION_APPROVAL_STATUSES.includes(newStatus)) {
      return c.json({ error: 'Invalid status. Allowed: pending, approved, rejected.' }, 400);
    }

    const now = nowIso();
    const remarks = String(b.review_remarks || b.remarks || '').trim().slice(0, 500) || null;
    await updateRow(c.env, 'employee_attendance_regularizations', 'id', id, {
      status: newStatus,
      reviewed_by: me.sub,
      reviewed_by_email: me.email || '',
      reviewed_at: now,
      review_remarks: remarks,
      updated_at: now,
    });

    if (newStatus === 'approved') {
      await applyRegularizationToAttendance(c.env, existing, me.sub, now);
    }

    const fresh = await first(c.env, 'SELECT * FROM employee_attendance_regularizations WHERE id = ?', [id]);
    return c.json({ success: true, regularization: fresh });
  });

  // ==================== 3. SALARY SETUP (ADMIN ONLY) ====================

  app.get('/api/v1/salary/profiles', requireAdmin, requireStrictAdmin, async function (c) {
    await ensureUserSchema(c.env);
    await ensureHrSchema(c.env);

    const [users, profiles] = await Promise.all([
      all(
        c.env,
        "SELECT id, name, email, mobile, role, designation, is_active, created_at FROM users WHERE lower(role) IN ('staff', 'admin') ORDER BY lower(role) DESC, name ASC"
      ),
      all(c.env, 'SELECT * FROM employee_salary_profiles'),
    ]);

    const profileById = new Map();
    for (const p of profiles || []) {
      profileById.set(String(p.employee_id), p);
    }

    const result = (users || [])
      .filter((u) => !(u.is_active === 0 || u.is_active === false || u.is_active === '0'))
      .map((u) => {
        const p = profileById.get(String(u.id)) || null;
        return {
          employee_id: u.id,
          employee_name: (p && p.employee_name) || u.name || u.email || 'Employee',
          employee_email: u.email || '',
          mobile: u.mobile || '',
          role: String(u.role || 'staff').toLowerCase(),
          designation: (p && p.designation) || u.designation || (String(u.role).toLowerCase() === 'admin' ? 'Administrator' : 'Relationship Executive'),
          employee_code: (p && p.employee_code) || `DK-EMP-${String(u.id).slice(-4).toUpperCase()}`,
          basic_salary: p ? Number(p.basic_salary) || 0 : 0,
          hra: p ? Number(p.hra) || 0 : 0,
          other_allowance: p ? Number(p.other_allowance) || 0 : 0,
          fixed_deductions: p ? Number(p.fixed_deductions) || 0 : 0,
          date_of_joining: (p && p.date_of_joining) || null,
          bank_name: (p && p.bank_name) || '',
          bank_account_number: (p && p.bank_account_number) || '',
          bank_ifsc: (p && p.bank_ifsc) || '',
          pan_number: (p && p.pan_number) || '',
          configured: !!(p && Number(p.basic_salary) > 0),
          updated_at: (p && p.updated_at) || null,
        };
      });

    return c.json({ profiles: result });
  });

  app.put('/api/v1/salary/profiles/:employeeId', requireAdmin, requireStrictAdmin, async function (c) {
    await ensureUserSchema(c.env);
    await ensureHrSchema(c.env);

    const employeeId = c.req.param('employeeId');
    const emp = await first(
      c.env,
      "SELECT id, name, email, role, designation FROM users WHERE id = ? AND lower(role) IN ('staff', 'admin')",
      [employeeId]
    );
    if (!emp) return c.json({ error: 'Employee not found' }, 404);

    const b = await readJson(c);
    const basicSalary = Number(b.basic_salary);
    if (!Number.isFinite(basicSalary) || basicSalary < 0) {
      return c.json({ error: 'Valid non-negative basic_salary is required.' }, 400);
    }
    const hra = Number(b.hra || 0);
    const otherAllowance = Number(b.other_allowance || 0);
    const fixedDeductions = Number(b.fixed_deductions || 0);
    if (!Number.isFinite(hra) || hra < 0 || !Number.isFinite(otherAllowance) || otherAllowance < 0 || !Number.isFinite(fixedDeductions) || fixedDeductions < 0) {
      return c.json({ error: 'Allowances and deductions must be non-negative numbers.' }, 400);
    }

    let doj = null;
    if (b.date_of_joining !== undefined && String(b.date_of_joining || '').trim() !== '') {
      doj = normalizeDateStr(b.date_of_joining);
      if (!doj) return c.json({ error: 'Valid date_of_joining (YYYY-MM-DD) is required.' }, 400);
    }

    const me = c.get('user');
    const now = nowIso();
    const existing = await first(c.env, 'SELECT * FROM employee_salary_profiles WHERE employee_id = ?', [employeeId]);

    const record = {
      employee_name: emp.name || emp.email || 'Employee',
      employee_email: emp.email || '',
      employee_code: String(b.employee_code || (existing && existing.employee_code) || `DK-EMP-${String(emp.id).slice(-4).toUpperCase()}`).trim().slice(0, 40),
      designation: String(b.designation || emp.designation || 'Relationship Executive').trim().slice(0, 120),
      basic_salary: roundMoney(basicSalary),
      hra: roundMoney(hra),
      other_allowance: roundMoney(otherAllowance),
      fixed_deductions: roundMoney(fixedDeductions),
      date_of_joining: doj !== null ? doj : (existing ? existing.date_of_joining : null),
      bank_name: String(b.bank_name ?? (existing && existing.bank_name) ?? '').trim().slice(0, 120) || null,
      bank_account_number: String(b.bank_account_number ?? (existing && existing.bank_account_number) ?? '').trim().slice(0, 60) || null,
      bank_ifsc: String(b.bank_ifsc ?? (existing && existing.bank_ifsc) ?? '').trim().toUpperCase().slice(0, 20) || null,
      pan_number: String(b.pan_number ?? (existing && existing.pan_number) ?? '').trim().toUpperCase().slice(0, 20) || null,
      updated_by: me.sub,
      updated_at: now,
    };

    if (existing) {
      await updateRow(c.env, 'employee_salary_profiles', 'employee_id', employeeId, record);
    } else {
      await insertRow(c.env, 'employee_salary_profiles', Object.assign({ employee_id: employeeId, created_at: now }, record));
    }

    const fresh = await first(c.env, 'SELECT * FROM employee_salary_profiles WHERE employee_id = ?', [employeeId]);
    return c.json({ success: true, profile: fresh });
  });

  // ==================== 4. SALARY SLIPS (ADMIN GENERATE, EMPLOYEES VIEW OWN) ====================

  app.post('/api/v1/salary/slips/generate', requireAdmin, requireStrictAdmin, async function (c) {
    await ensureUserSchema(c.env);
    await ensureHrSchema(c.env);

    const me = c.get('user');
    const b = await readJson(c);
    const todayIst = getIstDateString();
    const year = Number(b.year || todayIst.slice(0, 4));
    const month = Number(b.month || todayIst.slice(5, 7));
    if (!Number.isInteger(year) || year < 2020 || year > 2100 || !Number.isInteger(month) || month < 1 || month > 12) {
      return c.json({ error: 'Valid year and month (1-12) are required.' }, 400);
    }

    const targetEmpId = b.employee_id && String(b.employee_id).trim() !== 'all'
      ? String(b.employee_id).trim()
      : null;

    const profiles = targetEmpId
      ? await all(c.env, 'SELECT * FROM employee_salary_profiles WHERE employee_id = ?', [targetEmpId])
      : await all(c.env, 'SELECT * FROM employee_salary_profiles WHERE basic_salary > 0');

    if (!profiles || profiles.length === 0) {
      return c.json({
        error: targetEmpId
          ? 'Please configure Basic Salary & Date of Joining for this employee first.'
          : 'No employees have Basic Salary configured yet. Please set Basic Salary in Salary Setup first.',
      }, 400);
    }

    const ymPrefix = `${String(year).padStart(4, '0')}-${String(month).padStart(2, '0')}`;
    const [allUsers, allAttendance, allLeaves] = await Promise.all([
      all(c.env, "SELECT id, name, email, role, designation, is_active FROM users WHERE lower(role) IN ('staff', 'admin')"),
      all(c.env, 'SELECT * FROM employee_attendance WHERE attendance_date LIKE ?', [ymPrefix + '%']),
      all(c.env, "SELECT * FROM employee_leaves WHERE lower(status) = 'approved'"),
    ]);

    const userById = new Map();
    for (const u of allUsers || []) userById.set(String(u.id), u);

    const now = nowIso();
    const generated = [];

    for (const prof of profiles) {
      const emp = userById.get(String(prof.employee_id));
      if (!emp) continue;
      if (emp.is_active === 0 || emp.is_active === false || emp.is_active === '0') continue;

      const empAtt = (allAttendance || []).filter((a) => String(a.employee_id) === String(emp.id));
      const empLeaves = (allLeaves || []).filter((lv) => String(lv.employee_id) === String(emp.id));

      const calc = computeMonthlySalarySlip({
        employee: emp,
        profile: prof,
        year,
        month,
        attendanceRows: empAtt,
        leaveRows: empLeaves,
        todayIst,
      });

      const existing = await first(
        c.env,
        'SELECT id FROM employee_salary_slips WHERE employee_id = ? AND year = ? AND month = ?',
        [emp.id, year, month]
      );

      if (existing) {
        await updateRow(c.env, 'employee_salary_slips', 'id', existing.id, Object.assign({}, calc, {
          notes: b.notes ? String(b.notes).trim().slice(0, 500) : null,
          generated_by: me.sub,
          generated_by_email: me.email || '',
          updated_at: now,
        }));
        const updated = await first(c.env, 'SELECT * FROM employee_salary_slips WHERE id = ?', [existing.id]);
        generated.push(updated);
      } else {
        const slipId = 'slip_' + randomId();
        const row = Object.assign({ id: slipId }, calc, {
          notes: b.notes ? String(b.notes).trim().slice(0, 500) : null,
          generated_by: me.sub,
          generated_by_email: me.email || '',
          created_at: now,
          updated_at: now,
        });
        await insertRow(c.env, 'employee_salary_slips', row);
        generated.push(row);
      }
    }

    return c.json({
      success: true,
      generated_count: generated.length,
      slips: generated,
    }, 201);
  });

  app.get('/api/v1/salary/slips', requireAdmin, async function (c) {
    await ensureHrSchema(c.env);
    const me = c.get('user');
    const isStrictAdmin = isStrictAdminUser(me);
    const yearParam = c.req.query('year');
    const monthParam = c.req.query('month');
    const empFilter = (c.req.query('employee_id') || '').trim();

    let rows;
    if (isStrictAdmin) {
      rows = await all(c.env, 'SELECT * FROM employee_salary_slips ORDER BY year DESC, month DESC, employee_name ASC');
      if (empFilter && empFilter !== 'all') {
        rows = rows.filter((r) => String(r.employee_id) === empFilter);
      }
    } else {
      rows = await all(
        c.env,
        'SELECT * FROM employee_salary_slips WHERE employee_id = ? ORDER BY year DESC, month DESC',
        [me.sub]
      );
    }

    if (yearParam && yearParam !== 'all') {
      const y = Number(yearParam);
      if (Number.isInteger(y)) rows = rows.filter((r) => Number(r.year) === y);
    }
    if (monthParam && monthParam !== 'all') {
      const m = Number(monthParam);
      if (Number.isInteger(m)) rows = rows.filter((r) => Number(r.month) === m);
    }

    return c.json({
      is_admin: isStrictAdmin,
      slips: rows || [],
    });
  });

  // Short-lived signed URL for printable HTML/PDF salary slip
  app.post('/api/v1/salary/slips/:id/print-link', requireAdmin, async function (c) {
    await ensureHrSchema(c.env);
    const id = c.req.param('id');
    const me = c.get('user');
    const isStrictAdmin = isStrictAdminUser(me);
    const slip = await first(c.env, 'SELECT * FROM employee_salary_slips WHERE id = ?', [id]);
    if (!slip) return c.json({ error: 'Salary slip not found' }, 404);
    if (!isStrictAdmin && String(slip.employee_id) !== String(me.sub)) {
      return c.json({ error: 'You can only view your own salary slips.' }, 403);
    }
    const signed = await signFileKey('salary-slip/' + id, c.env.SESSION_SECRET || '', 600);
    return c.json({
      url: '/api/v1/salary/slips/' + encodeURIComponent(id) + '/print?exp=' + signed.exp + '&sig=' + signed.sig,
      expiresIn: 600,
    });
  });

  app.get('/api/v1/salary/slips/:id/print', async function (c) {
    await ensureHrSchema(c.env);
    const id = c.req.param('id');
    let allowed = false;
    const me = await verifyRequestUser(c);
    const slip = await first(c.env, 'SELECT * FROM employee_salary_slips WHERE id = ?', [id]);
    if (!slip) return c.text('Salary slip not found', 404);

    if (me && (isStrictAdminUser(me) || String(slip.employee_id) === String(me.sub))) {
      allowed = true;
    } else {
      allowed = await verifyFileKey('salary-slip/' + id, c.env.SESSION_SECRET || '', c.req.query('exp'), c.req.query('sig'));
    }
    if (!allowed) return c.json({ error: 'Unauthorized' }, 401);

    const profile = await first(c.env, 'SELECT * FROM employee_salary_profiles WHERE employee_id = ?', [slip.employee_id]);
    const html = renderSalarySlipHtml(slip, profile);
    return new Response(html, {
      status: 200,
      headers: {
        'Content-Type': 'text/html; charset=utf-8',
        'Cache-Control': 'private, no-store',
      },
    });
  });
}
