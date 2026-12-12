import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import {
  TARGET_PERIOD_TYPES,
  TARGET_STATUSES,
  normalizePeriodType,
  normalizeTargetStatus,
  normalizeDateOnly,
  parseLoanAmountNumber,
  normalizeEmployeeTargetInput,
  computeTargetProgress,
} from '../worker/employee_targets.js';
import { buildLeadAssignmentPlan } from '../worker/daily_leads.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const schemaSql = readFileSync(join(root, 'schema.sql'), 'utf8');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
const dailyLeadsSrc = readFileSync(join(root, 'worker/daily_leads.js'), 'utf8');
const targetsSrc = readFileSync(join(root, 'worker/employee_targets.js'), 'utf8');
const openApiSrc = readFileSync(join(root, 'worker/openapi.js'), 'utf8');
const targetsPageSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/employee_targets_page.dart'), 'utf8');
const dailyLeadsPageSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/daily_leads_page.dart'), 'utf8');

test('employee_targets table and daily_leads assignment columns/indexes exist in schema.sql and runtime migrations', () => {
  assert.ok(schemaSql.includes('CREATE TABLE IF NOT EXISTS employee_targets'));
  assert.ok(schemaSql.includes('idx_employee_targets_employee'));
  assert.ok(schemaSql.includes('idx_employee_targets_period'));
  assert.ok(schemaSql.includes('assigned_to_name TEXT'));
  assert.ok(schemaSql.includes('assigned_at TEXT'));
  assert.ok(schemaSql.includes('idx_daily_leads_assigned'));

  assert.ok(targetsSrc.includes('CREATE TABLE IF NOT EXISTS employee_targets'));
  assert.ok(dailyLeadsSrc.includes('assigned_to_name'));
  assert.ok(dailyLeadsSrc.includes('assigned_at'));
  assert.ok(dailyLeadsSrc.includes('idx_daily_leads_assigned'));
});

test('normalizeEmployeeTargetInput validates dates, employee_id, and non-zero target metrics', () => {
  assert.ok(normalizeEmployeeTargetInput({}).error);
  assert.ok(normalizeEmployeeTargetInput({ employee_id: 'staff_mayank' }).error);
  assert.ok(
    normalizeEmployeeTargetInput({
      employee_id: 'staff_mayank',
      start_date: '2026-12-31',
      end_date: '2026-12-01',
      target_calls: 100,
    }).error
  );
  assert.ok(
    normalizeEmployeeTargetInput({
      employee_id: 'staff_mayank',
      start_date: '2026-12-01',
      end_date: '2026-12-31',
      target_calls: 0,
      target_leads: 0,
      target_conversions: 0,
      target_loan_amount: 0,
    }).error
  );

  const ok = normalizeEmployeeTargetInput({
    employee_id: 'staff_mayank',
    period_type: 'MONTHLY',
    start_date: '2026-12-01',
    end_date: '2026-12-31',
    target_calls: '200',
    target_leads: 150,
    target_conversions: 15,
    target_loan_amount: '5000000',
    notes: 'Focus on business & home loans',
  });
  assert.equal(ok.error, undefined);
  assert.equal(ok.data.employee_id, 'staff_mayank');
  assert.equal(ok.data.period_type, 'monthly');
  assert.equal(ok.data.period_label, 'Dec 2026');
  assert.equal(ok.data.target_calls, 200);
  assert.equal(ok.data.target_leads, 150);
  assert.equal(ok.data.target_conversions, 15);
  assert.equal(ok.data.target_loan_amount, 5000000);
  assert.equal(ok.data.status, 'active');

  assert.equal(normalizePeriodType('WEEKLY'), 'weekly');
  assert.equal(normalizePeriodType('unknown'), 'monthly');
  assert.equal(normalizeTargetStatus('COMPLETED'), 'completed');
  assert.equal(normalizeDateOnly('2026-12-15T10:30:00Z'), '2026-12-15');
  assert.ok(TARGET_PERIOD_TYPES.includes('monthly'));
  assert.ok(TARGET_STATUSES.includes('active'));
});

test('parseLoanAmountNumber parses plain rupees, commas, lakhs, and crores', () => {
  assert.equal(parseLoanAmountNumber('1500000'), 1500000);
  assert.equal(parseLoanAmountNumber('₹25,00,000'), 2500000);
  assert.equal(parseLoanAmountNumber('12.5 L'), 1250000);
  assert.equal(parseLoanAmountNumber('1.5 Cr'), 15000000);
  assert.equal(parseLoanAmountNumber(''), 0);
});

test('computeTargetProgress computes live employee calling, leads, conversions, and loan volume within period', () => {
  const target = {
    id: 'tgt_1',
    employee_id: 'staff_mayank',
    employee_name: 'Mayank',
    employee_email: 'mayank@dhankund.com',
    period_type: 'monthly',
    period_label: 'Dec 2026',
    start_date: '2026-12-01',
    end_date: '2026-12-31',
    target_calls: 4,
    target_leads: 4,
    target_conversions: 2,
    target_loan_amount: 2000000,
    status: 'active',
  };

  const leads = [
    // In range, assigned to Mayank, New (assigned only, not called yet)
    { id: 'l1', assigned_to: 'staff_mayank', status: 'New', loan_amount: '500000', assigned_at: '2026-12-02T10:00:00Z' },
    // In range, assigned to Mayank, Follow-up (counts as worked/called)
    { id: 'l2', assigned_to: 'staff_mayank', status: 'Follow-up', loan_amount: '800000', assigned_at: '2026-12-05T10:00:00Z' },
    // In range, assigned to Mayank, Converted (counts as assigned + called + converted + ₹10L)
    { id: 'l3', assigned_to: 'staff_mayank', status: 'Converted', loan_amount: '1000000', converted_loan_id: 'loan_1', assigned_at: '2026-12-10T10:00:00Z' },
    // Outside date range (Nov) — must NOT count
    { id: 'l4', assigned_to: 'staff_mayank', status: 'Converted', loan_amount: '500000', assigned_at: '2026-11-28T10:00:00Z' },
    // Different employee (Anil) — must NOT count
    { id: 'l5', assigned_to: 'staff_anil', status: 'Converted', loan_amount: '1500000', assigned_at: '2026-12-12T10:00:00Z' },
  ];

  const progress = computeTargetProgress(target, leads);
  assert.equal(progress.achieved_leads, 3);
  assert.equal(progress.achieved_calls, 2);
  assert.equal(progress.achieved_conversions, 1);
  assert.equal(progress.achieved_loan_amount, 1000000);
  assert.equal(progress.leads_pct, 75);
  assert.equal(progress.calls_pct, 50);
  assert.equal(progress.conversions_pct, 50);
  assert.equal(progress.loan_amount_pct, 50);
  assert.equal(progress.overall_pct, 56.3);
});

test('buildLeadAssignmentPlan splits multiple leads across all 5 employees cleanly in single, round_robin, and custom_counts modes', () => {
  const fiveStaff = ['staff_mayank', 'staff_anil', 'staff_pawan', 'staff_divya', 'staff_preeti'];
  const leadIds = Array.from({ length: 12 }, (_, i) => 'lead_' + (i + 1));

  // Round-robin across 5 employees -> 3, 3, 2, 2, 2
  const rr = buildLeadAssignmentPlan({
    mode: 'round_robin',
    leadIds,
    employeeIds: fiveStaff,
  });
  assert.equal(rr.error, undefined);
  assert.equal(rr.assignments.length, 12);
  assert.equal(rr.countsByEmployee.staff_mayank, 3);
  assert.equal(rr.countsByEmployee.staff_anil, 3);
  assert.equal(rr.countsByEmployee.staff_pawan, 2);
  assert.equal(rr.countsByEmployee.staff_divya, 2);
  assert.equal(rr.countsByEmployee.staff_preeti, 2);

  // Custom counts per employee -> exact allocation
  const custom = buildLeadAssignmentPlan({
    mode: 'custom_counts',
    leadIds,
    customCounts: { staff_mayank: 5, staff_divya: 4, staff_preeti: 3 },
  });
  assert.equal(custom.error, undefined);
  assert.equal(custom.assignments.length, 12);
  assert.equal(custom.countsByEmployee.staff_mayank, 5);
  assert.equal(custom.countsByEmployee.staff_divya, 4);
  assert.equal(custom.countsByEmployee.staff_preeti, 3);

  // Reject custom count overflow
  const overflow = buildLeadAssignmentPlan({
    mode: 'custom_counts',
    leadIds: ['lead_1', 'lead_2'],
    customCounts: { staff_mayank: 2, staff_anil: 1 },
  });
  assert.ok(overflow.error);

  // Single employee assignment & unassign
  const single = buildLeadAssignmentPlan({
    mode: 'single',
    leadIds: ['lead_1', 'lead_2'],
    employeeId: 'staff_pawan',
  });
  assert.equal(single.error, undefined);
  assert.equal(single.countsByEmployee.staff_pawan, 2);

  const unassign = buildLeadAssignmentPlan({
    mode: 'single',
    leadIds: ['lead_1'],
    employeeId: '',
  });
  assert.equal(unassign.error, undefined);
  assert.equal(unassign.assignments[0].employee_id, null);
});

test('all employee targets and multi-lead assignment routes are registered, documented, and primary-admin guarded', () => {
  assert.ok(workerSrc.includes('registerEmployeeTargetsRoutes(app,'));
  assert.ok(targetsSrc.includes("app.get('/api/v1/crm-employees', requireAdmin"));
  assert.ok(targetsSrc.includes("app.get('/api/v1/employee-targets', requireAdmin"));
  assert.ok(targetsSrc.includes("app.post('/api/v1/employee-targets', requireAdmin, requirePrimaryAdminForTargets"));
  assert.ok(targetsSrc.includes("app.put('/api/v1/employee-targets/:id', requireAdmin, requirePrimaryAdminForTargets"));
  assert.ok(targetsSrc.includes("app.delete('/api/v1/employee-targets/:id', requireAdmin, requirePrimaryAdminForTargets"));
  assert.ok(dailyLeadsSrc.includes("app.post('/api/v1/daily-leads/assign', requireAdmin"));
  assert.ok(dailyLeadsSrc.includes('dhankundloans@gmail.com'));
  assert.ok(targetsSrc.includes('dhankundloans@gmail.com'));

  for (const path of [
    '/api/v1/daily-leads/assign',
    '/api/v1/crm-employees',
    '/api/v1/employee-targets',
  ]) {
    assert.ok(openApiSrc.includes(path), 'openapi.js missing ' + path);
  }

  assert.ok(targetsPageSrc.includes('dhankundloans@gmail.com'));
  assert.ok(targetsPageSrc.includes('SecureDeleteDialog'));
  assert.ok(dailyLeadsPageSrc.includes('_showBulkAssignDialog'));
  assert.ok(dailyLeadsPageSrc.includes('assignDailyLeads'));
});
