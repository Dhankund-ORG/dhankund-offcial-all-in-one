import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import {
  PAID_SICK_LEAVE_MONTHLY_LIMIT,
  countPaidSickDaysInMonth,
  computeMonthlySalarySlip,
  renderSalarySlipHtml,
  parseRegularizationTimestamp,
  validateRegularizationInput,
} from '../worker/hr_attendance_salary.js';
import { isAdminOnlyDownloadKey } from '../worker/files.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const schemaSql = readFileSync(join(root, 'schema.sql'), 'utf8');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
const hrWorkerSrc = readFileSync(join(root, 'worker/hr_attendance_salary.js'), 'utf8');
const careersWorkerSrc = readFileSync(join(root, 'worker/careers.js'), 'utf8');
const siteWorkerSrc = readFileSync(join(root, 'dhankund_official_site/worker.js'), 'utf8');
const navbarSrc = readFileSync(join(root, 'dhankund_official_site/src/components/Navbar.tsx'), 'utf8');
const footerSrc = readFileSync(join(root, 'dhankund_official_site/src/components/Footer.tsx'), 'utf8');
const careerFormSrc = readFileSync(join(root, 'dhankund_official_site/src/components/CareerForm.tsx'), 'utf8');
const partnerPortalSrc = readFileSync(join(root, 'dhankund_official_site/src/components/PartnerPortal.tsx'), 'utf8');
const crmDashboardSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/dashboard_layout.dart'), 'utf8');
const crmRegistrationsSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/registrations_page.dart'), 'utf8');
const crmAttendanceSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/attendance_leaves_page.dart'), 'utf8');
const crmSalarySrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/salary_slips_page.dart'), 'utf8');

function buildFullMonthWorkingAttendance(year, month, overrides = {}) {
  const days = new Date(Date.UTC(year, month, 0)).getUTCDate();
  const ym = `${year}-${String(month).padStart(2, '0')}`;
  const rows = [];
  for (let d = 1; d <= days; d += 1) {
    const dateStr = `${ym}-${String(d).padStart(2, '0')}`;
    const dow = new Date(dateStr + 'T00:00:00.000Z').getUTCDay();
    if (dow === 0) continue; // Sunday
    if (overrides[dateStr] === null) continue;
    rows.push({
      attendance_date: dateStr,
      status: overrides[dateStr] || 'present',
    });
  }
  return rows;
}

test('Paid 1 Sick Leave monthly quota counts non-rejected paid_sick leaves accurately', () => {
  assert.equal(PAID_SICK_LEAVE_MONTHLY_LIMIT, 1);
  const leaves = [
    { start_date: '2026-04-06', end_date: '2026-04-06', leave_type: 'paid_sick', status: 'rejected' },
    { start_date: '2026-04-10', end_date: '2026-04-10', leave_type: 'paid_sick', status: 'approved' },
    { start_date: '2026-04-14', end_date: '2026-04-15', leave_type: 'unpaid', status: 'approved' },
  ];
  assert.equal(countPaidSickDaysInMonth(leaves, '2026-04'), 1);
  assert.equal(countPaidSickDaysInMonth(leaves, '2026-05'), 0);
});

test('computeMonthlySalarySlip pays full basic salary with 1 approved Paid Sick Leave (no deduction)', () => {
  // April 2026 has 30 days (4 Sundays, 26 working days). April 10 is Friday.
  const employee = { id: 'staff_mayank', name: 'Mayank', email: 'mayank@dhankund.com', designation: 'Relationship Executive' };
  const profile = { basic_salary: 30000, hra: 0, other_allowance: 0, fixed_deductions: 0, date_of_joining: '2025-01-01' };
  const attendance = buildFullMonthWorkingAttendance(2026, 4, { '2026-04-10': null });
  const leaves = [
    { start_date: '2026-04-10', end_date: '2026-04-10', leave_type: 'paid_sick', status: 'approved' },
  ];

  const slip = computeMonthlySalarySlip({
    employee,
    profile,
    year: 2026,
    month: 4,
    attendanceRows: attendance,
    leaveRows: leaves,
    todayIst: '2026-05-01',
  });

  assert.equal(slip.total_days_in_month, 30);
  assert.equal(slip.present_days, 25);
  assert.equal(slip.paid_sick_leave_days, 1);
  assert.equal(slip.weekly_off_days, 4);
  assert.equal(slip.payable_days, 30);
  assert.equal(slip.attendance_deduction, 0);
  assert.equal(slip.net_salary, 30000);
});

test('computeMonthlySalarySlip deducts unpaid leave / absent days and half days accurately', () => {
  const employee = { id: 'staff_anil', name: 'Anil', email: 'anil@dhankund.com' };
  const profile = { basic_salary: 30000, hra: 0, other_allowance: 0, fixed_deductions: 0, date_of_joining: '2025-01-01' };
  // April 2026: 1 paid sick (Apr 10), 1 absent (Apr 11 Sat), 1 half-day (Apr 13 Mon) => 28.5 payable days
  const attendance = buildFullMonthWorkingAttendance(2026, 4, {
    '2026-04-10': null,
    '2026-04-11': null,
    '2026-04-13': 'half_day',
  });
  const leaves = [
    { start_date: '2026-04-10', end_date: '2026-04-10', leave_type: 'paid_sick', status: 'approved' },
  ];

  const slip = computeMonthlySalarySlip({
    employee,
    profile,
    year: 2026,
    month: 4,
    attendanceRows: attendance,
    leaveRows: leaves,
    todayIst: '2026-05-01',
  });

  assert.equal(slip.paid_sick_leave_days, 1);
  assert.equal(slip.absent_days, 1);
  assert.equal(slip.half_days, 1);
  assert.equal(slip.payable_days, 28.5);
  assert.equal(slip.net_salary, 28500);
  assert.equal(slip.attendance_deduction, 1500);
});

test('computeMonthlySalarySlip prorates by mid-month Date of Joining and pays zero when no days worked', () => {
  const employee = { id: 'staff_divya', name: 'Divya', email: 'divya@dhankund.com' };
  const profile = { basic_salary: 30000, date_of_joining: '2026-04-16' };
  // April 16..30 = 15 eligible days (2 Sundays + 13 working days)
  const fullAtt = buildFullMonthWorkingAttendance(2026, 4).filter((r) => r.attendance_date >= '2026-04-16');

  const slipMidMonth = computeMonthlySalarySlip({
    employee,
    profile,
    year: 2026,
    month: 4,
    attendanceRows: fullAtt,
    leaveRows: [],
    todayIst: '2026-05-01',
  });
  assert.equal(slipMidMonth.eligible_days, 15);
  assert.equal(slipMidMonth.payable_days, 15);
  assert.equal(slipMidMonth.net_salary, 15000);

  const slipZeroWork = computeMonthlySalarySlip({
    employee,
    profile: { basic_salary: 30000, date_of_joining: '2025-01-01' },
    year: 2026,
    month: 4,
    attendanceRows: [],
    leaveRows: [],
    todayIst: '2026-05-01',
  });
  assert.equal(slipZeroWork.weekly_off_days, 0);
  assert.equal(slipZeroWork.payable_days, 0);
  assert.equal(slipZeroWork.net_salary, 0);
});

test('renderSalarySlipHtml renders printable payslip and escapes HTML safely', () => {
  const html = renderSalarySlipHtml(
    {
      employee_name: 'Mayank <Admin>',
      employee_code: 'DK-EMP-01',
      designation: 'Loan Advisor',
      date_of_joining: '2025-03-01',
      employee_email: 'mayank@dhankund.com',
      period_label: 'April 2026',
      total_days_in_month: 30,
      present_days: 25,
      half_days: 0,
      paid_sick_leave_days: 1,
      unpaid_leave_days: 0,
      absent_days: 0,
      weekly_off_days: 4,
      payable_days: 30,
      basic_salary: 30000,
      hra: 0,
      other_allowance: 0,
      per_day_salary: 1000,
      attendance_deduction: 0,
      fixed_deductions: 0,
      total_deductions: 0,
      net_salary: 30000,
      updated_at: '2026-05-01T10:00:00.000Z',
    },
    null
  );
  assert.ok(html.includes('DHANKUND GLOBAL PRIVATE LIMITED'));
  assert.ok(html.includes('Mayank &lt;Admin&gt;'));
  assert.ok(!html.includes('Mayank <Admin>'));
  assert.ok(html.includes('Paid Sick Leave'));
  assert.ok(html.includes('window.print()'));
});

test('D1 schema and API routes enforce strict admin access on salary setup, leave approval, B2B add, and careers', () => {
  for (const tbl of [
    'CREATE TABLE IF NOT EXISTS employee_attendance',
    'CREATE TABLE IF NOT EXISTS employee_leaves',
    'CREATE TABLE IF NOT EXISTS employee_salary_profiles',
    'CREATE TABLE IF NOT EXISTS employee_salary_slips',
    'CREATE TABLE IF NOT EXISTS career_applications',
  ]) {
    assert.ok(schemaSql.includes(tbl), 'schema.sql missing table: ' + tbl);
  }

  assert.ok(workerSrc.includes("app.post('/api/v1/admin/registrations', requireAdmin, requireStrictAdmin"));
  assert.ok(hrWorkerSrc.includes("app.patch('/api/v1/leaves/:id/status', requireAdmin, requireStrictAdmin"));
  assert.ok(hrWorkerSrc.includes("app.get('/api/v1/salary/profiles', requireAdmin, requireStrictAdmin"));
  assert.ok(hrWorkerSrc.includes("app.put('/api/v1/salary/profiles/:employeeId', requireAdmin, requireStrictAdmin"));
  assert.ok(hrWorkerSrc.includes("app.post('/api/v1/salary/slips/generate', requireAdmin, requireStrictAdmin"));
  assert.ok(careersWorkerSrc.includes("app.get('/api/v1/career-applications', requireAdmin, requireStrictAdmin"));
  assert.equal(isAdminOnlyDownloadKey('career_resumes/123_resume.pdf'), true);
});

test('CRM screens wire Attendance & Leaves, Salary Slips, Career Applications, and Admin-only B2B Add', () => {
  assert.ok(crmDashboardSrc.includes("'Attendance & Leaves'"));
  assert.ok(crmDashboardSrc.includes("'Salary Slips'"));
  assert.ok(crmDashboardSrc.includes("'Career Applications'"));
  assert.ok(crmRegistrationsSrc.includes('if (ApiClient.isAdmin)'));
  assert.ok(crmRegistrationsSrc.includes('_showAddNewRegistrationDialog'));
  assert.ok(crmRegistrationsSrc.includes("DropdownMenuItem(value: 'dsa'"));
  assert.ok(crmRegistrationsSrc.includes("DropdownMenuItem(value: 'banker'"));
  assert.ok(crmRegistrationsSrc.includes("DropdownMenuItem(value: 'connector'"));
  assert.ok(crmRegistrationsSrc.includes("DropdownMenuItem(value: 'customer'"));
  assert.ok(crmAttendanceSrc.includes('Paid Sick Leave'));
  assert.ok(crmSalarySrc.includes('Salary Setup (One-Time)'));
  assert.ok(crmSalarySrc.includes('Auto-Generate Slips'));
});

test('Official website removes blog login option, adds Career page, and adds DSA/Banker/Connector Partner Portal', () => {
  // Blog page must NOT display the author login button
  assert.ok(!siteWorkerSrc.includes('लेखक लॉगिन'), 'Blog header must not show author login button');
  assert.ok(!siteWorkerSrc.includes('href="/blog/admin"'), 'Blog page must not link to /blog/admin');

  // Career page & form
  assert.ok(existsSync(join(root, 'dhankund_official_site/src/app/career/page.tsx')));
  assert.ok(careerFormSrc.includes('/api/v1/career-applications'));
  assert.ok(navbarSrc.includes('href: "/career"'));
  assert.ok(footerSrc.includes('href="/career"'));
  assert.ok(siteWorkerSrc.includes('loc: `${siteUrl}/career`'));

  // Partner Login & Referral Portal for DSA, Banker, Connectors
  assert.ok(existsSync(join(root, 'dhankund_official_site/src/app/partner/page.tsx')));
  assert.ok(existsSync(join(root, 'dhankund_official_site/src/app/partner-login/page.tsx')));
  assert.ok(partnerPortalSrc.includes('/api/v1/auth/login'));
  assert.ok(partnerPortalSrc.includes('/api/v1/referrals'));
  assert.ok(partnerPortalSrc.includes('/api/v1/me/referrals'));
  assert.ok(partnerPortalSrc.includes('referrals/documents/'));
  assert.ok(navbarSrc.includes('href="/partner"'));
  assert.ok(footerSrc.includes('href="/partner"'));
  assert.ok(siteWorkerSrc.includes('loc: `${siteUrl}/partner`'));
});

test('Attendance Regularization validation enforces date, status, timing, and reason rules', () => {
  // Missing date / future date / missing reason / invalid status
  assert.ok(validateRegularizationInput({ reason: 'Forgot' }, '2026-04-15').error);
  assert.ok(
    validateRegularizationInput({ attendance_date: '2026-04-16', reason: 'Future date' }, '2026-04-15').error,
    'future date must be rejected'
  );
  assert.ok(
    validateRegularizationInput({ attendance_date: '2026-04-14', reason: '' }, '2026-04-15').error,
    'empty reason must be rejected'
  );
  assert.ok(
    validateRegularizationInput(
      { attendance_date: '2026-04-14', requested_status: 'absent', reason: 'Invalid status' },
      '2026-04-15'
    ).error
  );
  assert.ok(
    validateRegularizationInput(
      {
        attendance_date: '2026-04-14',
        requested_status: 'present',
        requested_check_in: '18:00',
        requested_check_out: '10:00',
        reason: 'Swapped times',
      },
      '2026-04-15'
    ).error,
    'check-out earlier than check-in must be rejected'
  );

  // Valid request with HH:MM IST timings
  const valid = validateRegularizationInput(
    {
      attendance_date: '2026-04-14',
      requested_status: 'wfh',
      requested_check_in: '10:00',
      requested_check_out: '18:30',
      reason: 'Field visit with client',
    },
    '2026-04-15'
  );
  assert.equal(valid.error, undefined);
  assert.equal(valid.data.attendance_date, '2026-04-14');
  assert.equal(valid.data.requested_status, 'wfh');
  assert.equal(valid.data.requested_check_in, '2026-04-14T04:30:00.000Z');
  assert.equal(valid.data.requested_check_out, '2026-04-14T13:00:00.000Z');
  assert.equal(valid.data.reason, 'Field visit with client');

  // Empty time returns null safely
  assert.equal(parseRegularizationTimestamp('2026-04-14', '').value, null);
});

test('Attendance Regularization D1 table, protected API routes, and CRM UI are wired properly', () => {
  assert.ok(schemaSql.includes('CREATE TABLE IF NOT EXISTS employee_attendance_regularizations'));
  assert.ok(schemaSql.includes('idx_emp_att_reg_emp'));
  assert.ok(schemaSql.includes('idx_emp_att_reg_status'));

  assert.ok(hrWorkerSrc.includes("app.post('/api/v1/attendance/regularizations', requireAdmin"));
  assert.ok(hrWorkerSrc.includes("app.get('/api/v1/attendance/regularizations', requireAdmin"));
  assert.ok(
    hrWorkerSrc.includes("app.patch('/api/v1/attendance/regularizations/:id/status', requireAdmin, requireStrictAdmin")
  );
  assert.ok(hrWorkerSrc.includes('applyRegularizationToAttendance'));

  assert.ok(crmAttendanceSrc.includes('Regularize Attendance'));
  assert.ok(crmAttendanceSrc.includes('_showRegularizeAttendanceDialog'));
  assert.ok(crmAttendanceSrc.includes('_buildRegularizationApprovalsTab'));
  assert.ok(crmAttendanceSrc.includes('requestAttendanceRegularization'));
  assert.ok(crmAttendanceSrc.includes('updateAttendanceRegularizationStatus'));
});
