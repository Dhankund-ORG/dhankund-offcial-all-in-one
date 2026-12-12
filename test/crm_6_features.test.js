import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import {
  normalizeEmployeeTargetInput,
  computeCurrentMonthSnapshot,
} from '../worker/employee_targets.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const schemaSql = readFileSync(join(root, 'schema.sql'), 'utf8');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
const targetsSrc = readFileSync(join(root, 'worker/employee_targets.js'), 'utf8');
const bankerPolicyScreen = readFileSync(
  join(root, 'DSA-Banker-flutter app/lib/presentation/b2b_network/banker_policy_upload_screen.dart'),
  'utf8'
);
const bankerFormScreen = readFileSync(
  join(root, 'DSA-Banker-flutter app/lib/presentation/b2b_network/banker_form_screen.dart'),
  'utf8'
);
const dashboardSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/dashboard_layout.dart'), 'utf8');
const dailyLeadsPageSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/daily_leads_page.dart'), 'utf8');
const targetsPageSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/employee_targets_page.dart'), 'utf8');
const detailPageSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/daily_lead_detail_page.dart'), 'utf8');

test('D1 schema and runtime migrations include designation, target_salary, banker_official_email, and banker_id_card_url', () => {
  assert.ok(schemaSql.includes('designation TEXT'));
  assert.ok(schemaSql.includes('target_salary REAL NOT NULL DEFAULT 0'));
  assert.ok(schemaSql.includes('banker_official_email TEXT'));
  assert.ok(schemaSql.includes('banker_id_card_url TEXT'));

  assert.ok(workerSrc.includes("if (!colNames.has('designation'))"));
  assert.ok(workerSrc.includes("'banker_official_email', 'banker_id_card_url'"));
  assert.ok(targetsSrc.includes('target_salary'));
});

test('target_salary validation and current-month motivational snapshot work accurately', () => {
  const parsed = normalizeEmployeeTargetInput({
    employee_id: 'staff_mayank',
    period_type: 'monthly',
    start_date: '2026-12-01',
    end_date: '2026-12-31',
    target_calls: 100,
    target_leads: 100,
    target_conversions: 10,
    target_loan_amount: 2500000,
    target_salary: 30000,
  });
  assert.equal(parsed.error, undefined);
  assert.equal(parsed.data.target_salary, 30000);

  const snapshot = computeCurrentMonthSnapshot(
    [
      {
        start_date: '2026-12-01',
        end_date: '2026-12-31',
        status: 'active',
        target_calls: 100,
        achieved_calls: 50,
        target_leads: 100,
        achieved_leads: 60,
        target_conversions: 10,
        achieved_conversions: 5,
        target_loan_amount: 2000000,
        achieved_loan_amount: 1000000,
        target_salary: 30000,
      },
      // Archived target should be ignored
      {
        start_date: '2026-12-01',
        end_date: '2026-12-31',
        status: 'archived',
        target_calls: 500,
        achieved_calls: 0,
        target_salary: 99999,
      },
      // Previous month should be ignored
      {
        start_date: '2026-11-01',
        end_date: '2026-11-30',
        status: 'active',
        target_calls: 100,
        achieved_calls: 100,
        target_salary: 25000,
      },
    ],
    new Date('2026-12-13T12:00:00Z')
  );

  assert.equal(snapshot.has_target, true);
  assert.equal(snapshot.month_label, 'Dec 2026');
  assert.equal(snapshot.target_calls, 100);
  assert.equal(snapshot.achieved_calls, 50);
  assert.equal(snapshot.target_salary, 30000);
  assert.equal(snapshot.overall_pct, 52.5);
});

test('Banker policy upload and registration require official mail ID and Banker Identity Card across API and mobile app', () => {
  assert.ok(workerSrc.includes('Valid Official Bank Email ID is required to update bank policy.'));
  assert.ok(workerSrc.includes('Banker Identity Card upload is required to update bank policy.'));
  assert.ok(workerSrc.includes('Banker Identity Card upload is required for Banker registration.'));

  assert.ok(bankerPolicyScreen.includes('Official Bank Mail ID *'));
  assert.ok(bankerPolicyScreen.includes('Banker Identity Card * (Required)'));
  assert.ok(bankerPolicyScreen.includes('banker_official_email'));
  assert.ok(bankerPolicyScreen.includes('banker_id_card_url'));

  assert.ok(bankerFormScreen.includes('Upload Banker ID Card * (Required)'));
  assert.ok(!bankerFormScreen.includes('Upload Banker ID Card (Optional)'));
});

test('CRM includes Partner ID enrichment, collapsible filters, lead detail greeting/WhatsApp, top target/salary popup, and sidebar team edit', () => {
  assert.ok(workerSrc.includes('function resolveUserPartnerId('));
  assert.ok(workerSrc.includes('async function buildUserPartnerIdIndex('));
  assert.ok(targetsSrc.includes("app.patch('/api/v1/crm-employees/:id', requireAdmin, requirePrimaryAdminForTargets"));

  assert.ok(dailyLeadsPageSrc.includes('_filtersExpanded'));
  assert.ok(dailyLeadsPageSrc.includes('Hide Filters'));
  assert.ok(dailyLeadsPageSrc.includes('DailyLeadDetailPage'));

  assert.ok(targetsPageSrc.includes('_filtersExpanded'));
  assert.ok(targetsPageSrc.includes('Salary on Target Achievement'));

  assert.ok(detailPageSrc.includes('buildFirstTimeGreetingMessage'));
  assert.ok(detailPageSrc.includes('https://wa.me/'));
  assert.ok(detailPageSrc.includes('Send First-Time Greeting'));

  assert.ok(dashboardSrc.includes('_buildSidebarTeamPanel'));
  assert.ok(dashboardSrc.includes('_buildTopTargetPopup'));
  assert.ok(dashboardSrc.includes('_showEditEmployeeDialog'));
  assert.ok(dashboardSrc.includes('Target Achievement Salary'));
});
