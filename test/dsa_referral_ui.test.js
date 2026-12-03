import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
const dashboardSrc = readFileSync(
  join(root, 'DSA-Banker-flutter app/lib/presentation/partner_app/referral_dashboard_screen.dart'),
  'utf8',
);

test('every referral gets a real lead id from the server', () => {
  const start = workerSrc.indexOf("app.post('/api/v1/referrals'");
  assert.ok(start > 0, 'the referral route must exist');
  const end = workerSrc.indexOf('});', start);
  const block = workerSrc.slice(start, end);
  assert.ok(block.includes('generateUniqueLeadId'), 'the server must generate a lead id');
  assert.ok(block.includes('lead_id: leadId'), 'the generated id must be stored');
});

test('the referral tracker never fabricates a lead id', () => {
  assert.equal(dashboardSrc.includes('hashSeq'), false, 'the row id must not be turned into a fake lead id');
  assert.equal(dashboardSrc.includes("leadId = '$dd"), false, 'the screen must not build a lead id from the row id');
  assert.ok(dashboardSrc.includes('leadId.isEmpty'), 'a missing lead id must be handled explicitly');
  assert.ok(dashboardSrc.includes('LEAD ID: '), 'a real lead id must still be shown');
});

test('the referral tracker does not claim an SLA that was never configured', () => {
  assert.equal(dashboardSrc.includes('Within SLA'), false, 'no SLA is stored anywhere, so none can be claimed');
  assert.equal(dashboardSrc.includes('TAT Tracker'), false, 'the header must not promise TAT tracking');
  assert.equal(dashboardSrc.includes('TAT Breach'), false, 'the screen must not claim breach protection');
  assert.ok(dashboardSrc.includes('Elapsed:'), 'elapsed time is fine as long as it is not framed as an SLA');
});

test('the referral amount is labelled as a loan amount, not a payout', () => {
  assert.ok(dashboardSrc.includes('Loan amount: ₹'), 'the amount must say what it is');
  assert.equal(dashboardSrc.includes("'₹${r['estimated_amount']}'"), false, 'an unlabelled green amount looks like a payout');
});
