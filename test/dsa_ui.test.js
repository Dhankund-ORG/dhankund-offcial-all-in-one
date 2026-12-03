import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const dashboardSrc = readFileSync(join(root, 'DSA-Banker-flutter app/lib/presentation/shared/my_loan_dashboard_screen.dart'), 'utf8');

test('the loan dashboard does not invent loan offers when no banner exists', () => {
  for (const claim of ['Instant approval', '10.49', '8.40% p.a.', 'Special Personal Loan Offer', 'Highest payout commission']) {
    assert.equal(dashboardSrc.includes(claim), false, `the fallback must not promise "${claim}"`);
  }
  assert.ok(dashboardSrc.includes('banners.take(5)'), 'real admin banners must still be shown');
  assert.ok(dashboardSrc.includes('_dynamicBanners = [];'), 'a missing banner or failed fetch must leave the carousel empty');
  assert.ok(dashboardSrc.includes('_dynamicBanners.isNotEmpty'), 'the carousel must be hidden when there is nothing real to show');
});
