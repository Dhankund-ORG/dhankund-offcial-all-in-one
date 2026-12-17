import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import {
  expandRegistrationQueryRoles,
  syncMissingCustomerRegistrations,
  buildRegisteredUsersExcelXml,
} from '../worker/b2b_registrations.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
const overviewSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/overview_page.dart'), 'utf8');
const chartSrc = readFileSync(join(root, 'dhankund_crm/lib/widgets/custom_chart.dart'), 'utf8');
const regPageSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/registrations_page.dart'), 'utf8');
const kycPageSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/kyc_bank_page.dart'), 'utf8');
const r2Src = readFileSync(join(root, 'dhankund_crm/lib/cloudflare_r2_service.dart'), 'utf8');
const loansPageSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/loans_page.dart'), 'utf8');
const earningsSrc = readFileSync(
  join(root, 'DSA-Banker-flutter app/lib/presentation/shared/my_earnings_screen.dart'),
  'utf8'
);

const safeJson = (val, fallback) => {
  try {
    return val ? JSON.parse(val) : fallback;
  } catch {
    return fallback;
  }
};

test('Customer role query expansion and backfill sync work cleanly', async () => {
  assert.deepEqual(expandRegistrationQueryRoles('Customer'), ['customer']);
  assert.ok(expandRegistrationQueryRoles('All').includes('customer'));

  const inserted = [];
  let seq = 1;
  const count = await syncMissingCustomerRegistrations({}, {
    all: async (_env, sql) =>
      sql.includes('FROM users')
        ? [
            { id: 'u_cust_1', role: 'customer', name: 'Amit Customer', email: 'amit@cust.com', mobile: '9876500001', created_at: '2026-12-12T10:00:00Z', data: '{}' },
            { id: 'u_cust_2', role: 'customer', name: 'Existing Cust', email: 'existing@cust.com', mobile: '9876500002', created_at: '2026-12-10T10:00:00Z', data: '{}' },
          ]
        : [{ uid: 'u_cust_2', email_l: 'existing@cust.com' }],
    insertRow: async (_env, table, cols) => {
      assert.equal(table, 'registrations');
      inserted.push(cols);
    },
    safeJson,
    nowIso: () => '2026-12-13T00:00:00Z',
    randomId: () => `reg_c_${seq++}`,
  });

  assert.equal(count, 1);
  assert.equal(inserted[0].uid, 'u_cust_1');
  assert.equal(inserted[0].role, 'customer');
  assert.equal(inserted[0].status, 'pending');
});

test('buildRegisteredUsersExcelXml builds valid Excel SpreadsheetML with escaped values', () => {
  const xml = buildRegisteredUsersExcelXml([
    {
      partnerId: 'DK-PTR-123456',
      name: 'Ramesh & Sons <DSA>',
      role: 'dsa',
      registrationStatus: 'approved',
      mobile: '9876543210',
      email: 'ramesh@example.com',
      company: 'Ramesh Finserv',
      kycCompleted: true,
      bankStatus: 'sent_back',
    },
  ]);

  assert.ok(xml.includes('<?mso-application progid="Excel.Sheet"?>'));
  assert.ok(xml.includes('DK-PTR-123456'));
  assert.ok(xml.includes('Ramesh &amp; Sons &lt;DSA&gt;'));
  assert.ok(xml.includes('VERIFIED'));
  assert.ok(xml.includes('SENT BACK'));
});

test('Backend wires accurate overview, registration modify & Excel export, R2 sign decoding, and KYC/Bank Send Back', () => {
  assert.ok(workerSrc.includes('monthlyRegistrations: monthBuckets'));
  assert.ok(workerSrc.includes("app.get('/api/v1/registrations/summary', requireAdmin"));
  assert.ok(workerSrc.includes("app.put('/api/v1/registrations/:id', requireAdmin"));
  assert.ok(workerSrc.includes("app.post('/api/v1/admin/registered-users/export-link', requireAdmin"));
  assert.ok(workerSrc.includes("app.get('/api/v1/admin/registered-users/export'"));
  assert.ok(workerSrc.includes("app.post('/api/v1/users/:uid/kyc/send-back', requireAdmin"));
  assert.ok(workerSrc.includes("app.post('/api/v1/users/:uid/bank/send-back', requireAdmin"));
  assert.ok(workerSrc.includes('decodeURIComponent(key)'));
});

test('CRM and Mobile UI include clickable compact overview, dynamic chart, Customer & Excel export tabs, KYC proof preview & Send Back, and All Active excluding Disbursed', () => {
  assert.ok(overviewSrc.includes('_showStatDetailDialog'));
  assert.ok(overviewSrc.includes('monthlyRegistrations'));
  assert.ok(chartSrc.includes('computeChartCeiling'));
  assert.ok(!chartSrc.includes('/ 50000'));

  assert.ok(regPageSrc.includes("Tab(text: 'Total Registered Users"));
  assert.ok(regPageSrc.includes("_tabWithBadge('Customers'"));
  assert.ok(regPageSrc.includes('registrations are'));
  assert.ok(regPageSrc.includes('_showEditRegistrationDialog'));
  assert.ok(regPageSrc.includes('_downloadRegisteredUsersExcel'));

  assert.ok(r2Src.includes('loadDocumentPreview'));
  assert.ok(kycPageSrc.includes('_showSendBackDialog'));
  assert.ok(kycPageSrc.includes('Image.memory'));
  assert.ok(earningsSrc.includes('kycSendBackReason'));
  assert.ok(earningsSrc.includes('bankSendBackReason'));

  assert.ok(loansPageSrc.includes("lower == 'rejected'"));
  assert.ok(loansPageSrc.includes("lower == 'disbursed'"));
  assert.ok(loansPageSrc.includes("lower == 'customer not interested'"));
});
