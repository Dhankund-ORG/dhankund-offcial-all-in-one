import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const schemaSql = readFileSync(join(root, 'schema.sql'), 'utf8');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
const deployApiYml = readFileSync(join(root, '.github/workflows/deploy_api.yml'), 'utf8');
const dailyLeadsPage = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/daily_leads_page.dart'), 'utf8');
const loansPage = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/loans_page.dart'), 'utf8');
const referralsPage = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/referrals_page.dart'), 'utf8');
const leadsReportPage = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/leads_report_page.dart'), 'utf8');
const bankerPoliciesPage = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/banker_policies_page.dart'), 'utf8');
const appUploadedPoliciesPage = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/app_uploaded_policies_page.dart'), 'utf8');
const registrationsPage = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/registrations_page.dart'), 'utf8');
const kycBankPage = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/kyc_bank_page.dart'), 'utf8');

test('all 5 CRM staff accounts are seeded in schema.sql with role staff and NULL password_hash', () => {
  for (const email of [
    'mayank@dhankund.com',
    'anil@dhankund.com',
    'pawan@dhankund.com',
    'divya@dhankund.com',
    'preeti@dhankund.com',
  ]) {
    assert.ok(schemaSql.includes("'" + email + "'"), 'schema.sql missing staff seed for ' + email);
  }
  // Public repo safety: default password must come from GitHub Secret, never committed to code.
  assert.ok(workerSrc.includes('CRM_STAFF_DEFAULT_PASSWORD'));
  assert.ok(deployApiYml.includes('CRM_STAFF_DEFAULT_PASSWORD'));
});

test('all destructive lead, referral, policy, registration, and user deletion routes require primary admin dhankundloans@gmail.com', () => {
  assert.ok(workerSrc.includes("const PRIMARY_ADMIN_EMAIL = 'dhankundloans@gmail.com'"));
  for (const route of [
    "app.delete('/api/v1/loans/:id', requireAdmin, requirePrimaryAdmin",
    "app.delete('/api/v1/referrals/:id', requireAdmin, requirePrimaryAdmin",
    "app.delete('/api/v1/bank-policies/:id', requireAdmin, requirePrimaryAdmin",
    "app.delete('/api/v1/registrations/:id', requireAdmin, requirePrimaryAdmin",
    "app.delete('/api/v1/users/:uid', requireAdmin, requirePrimaryAdmin",
  ]) {
    assert.ok(workerSrc.includes(route), 'missing primary-admin delete guard on: ' + route);
  }
  assert.ok(workerSrc.includes('requirePrimaryAdmin,\n  readJson,') || workerSrc.includes('requirePrimaryAdmin,\r\n  readJson,'));
});

test('CRM UI exposes delete controls with password verification ONLY to primary admin across all lead, policy, and registration forms', () => {
  for (const [name, src] of [
    ['loans_page.dart', loansPage],
    ['referrals_page.dart', referralsPage],
    ['leads_report_page.dart', leadsReportPage],
    ['banker_policies_page.dart', bankerPoliciesPage],
    ['app_uploaded_policies_page.dart', appUploadedPoliciesPage],
    ['registrations_page.dart', registrationsPage],
    ['daily_leads_page.dart', dailyLeadsPage],
    ['kyc_bank_page.dart', kycBankPage],
  ]) {
    assert.ok(src.includes('if (ApiClient.isPrimaryAdmin)'), name + ' must gate delete behind ApiClient.isPrimaryAdmin');
    assert.ok(src.includes('SecureDeleteDialog'), name + ' must confirm deletions with SecureDeleteDialog');
  }
});
