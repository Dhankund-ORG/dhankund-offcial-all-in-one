import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const dashboardSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/dashboard_layout.dart'), 'utf8');
const bankerPoliciesSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/banker_policies_page.dart'), 'utf8');
const loansPageSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/loans_page.dart'), 'utf8');
const loanHelpersSrc = readFileSync(join(root, 'dhankund_crm/lib/utils/loan_form_helpers.dart'), 'utf8');
const referralsSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/referrals_page.dart'), 'utf8');
const blogPostsCrmSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/blog_posts_page.dart'), 'utf8');
const siteWorkerSrc = readFileSync(join(root, 'dhankund_official_site/worker.js'), 'utf8');
const apiWorkerSrc = readFileSync(join(root, 'worker.js'), 'utf8');

test('CRM sidebar shows only logged-in employee name for staff while keeping full CRM TEAM for admin', () => {
  assert.ok(dashboardSrc.includes('bool get _isAdminUser'));
  assert.ok(dashboardSrc.includes('String get _loggedInEmployeeName'));
  assert.ok(dashboardSrc.includes('if (!_isAdminUser)'));
  assert.ok(dashboardSrc.includes("'CRM TEAM (\${_crmEmployees.length})'"));
});

test('Banker Policies page scrolls header and filter bar up using CustomScrollView + SliverGrid', () => {
  assert.ok(bankerPoliciesSrc.includes('CustomScrollView('));
  assert.ok(bankerPoliciesSrc.includes('SliverToBoxAdapter('));
  assert.ok(bankerPoliciesSrc.includes('SliverGrid('));
  assert.ok(bankerPoliciesSrc.includes('banker_policies_back_to_filters'));
  assert.ok(bankerPoliciesSrc.includes("label: const Text('Back to Filters')"));
});

test('Loan Pipelines includes Disbursed but query pending, Partially Disbursed, and Customer Not interested', () => {
  for (const status of [
    'Disbursed but query pending',
    'Partially Disbursed',
    'Customer Not interested',
  ]) {
    assert.ok(loanHelpersSrc.includes(`'${status}'`), `loan_form_helpers.dart missing status ${status}`);
  }
  assert.ok(loansPageSrc.includes('...kLoanLeadStatuses'));
  assert.ok(loansPageSrc.includes('normalizeLoanLeadStatus'));
  assert.ok(loansPageSrc.includes("lower == 'customer not interested'"));
  assert.ok(apiWorkerSrc.includes("st !== 'rejected' && st !== 'customer not interested'"));
});

test('Payout & Referrals Add Lead Select Referrer opens a searchable picker by name', () => {
  assert.ok(referralsSrc.includes('_showReferrerSearchPicker'));
  assert.ok(referralsSrc.includes("hintText: 'Search referrer by name, role, or mobile...'"));
  assert.ok(referralsSrc.includes("final pickedId = await _showReferrerSearchPicker("));
});

test('Official website blogs never display staff author names', () => {
  assert.ok(!siteWorkerSrc.includes('<span class="author">'), 'Visible author span must be removed from website blog detail page');
  assert.ok(!siteWorkerSrc.includes('post.author_name'), 'Website blog worker must not interpolate raw post.author_name');
  assert.ok(apiWorkerSrc.includes('publicBlogPostOut'), 'Public blog API routes must use publicBlogPostOut');
  assert.ok(!blogPostsCrmSrc.includes('ApiClient.currentUserId'), 'CRM blog composer must not save staff user ID as author_name');
});
