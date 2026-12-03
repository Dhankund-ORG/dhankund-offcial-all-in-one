import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
const openapiSrc = readFileSync(join(root, 'worker/openapi.js'), 'utf8');
const crmApiSrc = readFileSync(join(root, 'dhankund_crm/lib/api_service.dart'), 'utf8');
const layoutSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/dashboard_layout.dart'), 'utf8');
const pageSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/insurance_applications_page.dart'), 'utf8');

test('insurance applications can be listed and moved forward by an admin', () => {
  assert.ok(workerSrc.includes("app.post('/api/v1/insurance-applications'"), 'the DSA app submits applications here');
  assert.ok(workerSrc.includes("app.get('/api/v1/insurance-applications'"), 'admins need to list applications');

  const start = workerSrc.indexOf("app.patch('/api/v1/insurance-applications/:id/status'");
  assert.ok(start > 0, 'admins need a status route');
  const end = workerSrc.indexOf("app.post('/api/v1/devices'", start);
  const block = workerSrc.slice(start, end);
  assert.ok(block.includes('requireAdmin'), 'only an admin may change an application');
  assert.ok(block.includes('INSURANCE_STATUSES'), 'status values must be validated');
  assert.ok(block.includes('updated_at'), 'the change must be timestamped');
  assert.equal(block.includes('DELETE'), false);
});

test('insurance routes are documented in the OpenAPI index', () => {
  assert.ok(openapiSrc.includes("path: '/api/v1/insurance-applications'"), 'list/submit routes must be documented');
  assert.ok(openapiSrc.includes("path: '/api/v1/insurance-applications/{id}/status'"), 'status route must be documented');
});

test('the CRM has a real insurance screen wired to the API', () => {
  assert.ok(crmApiSrc.includes('fetchInsuranceApplications'), 'API client must list applications');
  assert.ok(crmApiSrc.includes('updateInsuranceStatus'), 'API client must update the status');
  assert.ok(layoutSrc.includes('InsuranceApplicationsPage'), 'the page must be reachable from the sidebar');
  assert.ok(layoutSrc.includes("'Insurance Leads'"), 'the sidebar needs a label');

  assert.ok(pageSrc.includes('fetchInsuranceApplications'), 'the page must load real applications');
  assert.ok(pageSrc.includes('updateInsuranceStatus'), 'the page must save status changes');
  assert.ok(pageSrc.includes('Could not update status'), 'a failed save must be reported');
  assert.ok(pageSrc.includes('No insurance applications yet.'), 'the empty state must be honest');
});
