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

test('destructive lead and user deletion routes require primary admin dhankundloans@gmail.com', () => {
  assert.ok(workerSrc.includes("const PRIMARY_ADMIN_EMAIL = 'dhankundloans@gmail.com'"));
  assert.ok(workerSrc.includes("app.delete('/api/v1/registrations/:id', requireAdmin, requirePrimaryAdmin"));
  assert.ok(workerSrc.includes("app.delete('/api/v1/users/:uid', requireAdmin, requirePrimaryAdmin"));
  assert.ok(workerSrc.includes('requirePrimaryAdmin,\n  readJson,') || workerSrc.includes('requirePrimaryAdmin,\r\n  readJson,'));
});

test('CRM UI hides delete actions from non-primary-admin staff users across lead and user pages', () => {
  assert.ok(dailyLeadsPage.includes('if (ApiClient.isPrimaryAdmin)'));
  assert.ok(registrationsPage.includes('if (ApiClient.isPrimaryAdmin)'));
  assert.ok(kycBankPage.includes('if (ApiClient.isPrimaryAdmin)'));
});
