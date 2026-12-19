import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const dashboardSrc = readFileSync(join(root, 'DSA-Banker-flutter app/lib/presentation/shared/my_loan_dashboard_screen.dart'), 'utf8');
const homeSrc = readFileSync(join(root, 'DSA-Banker-flutter app/lib/presentation/shared/new_home_screen.dart'), 'utf8');

test('the loan dashboard does not invent loan offers when no banner exists', () => {
  for (const claim of ['Instant approval', '10.49', '8.40% p.a.', 'Special Personal Loan Offer', 'Highest payout commission']) {
    assert.equal(dashboardSrc.includes(claim), false, `the fallback must not promise "${claim}"`);
  }
  assert.ok(dashboardSrc.includes('banners.take(5)'), 'real admin banners must still be shown');
  assert.ok(dashboardSrc.includes('_dynamicBanners = [];'), 'a missing banner or failed fetch must leave the carousel empty');
  assert.ok(dashboardSrc.includes('_dynamicBanners.isNotEmpty'), 'the carousel must be hidden when there is nothing real to show');
});

test('News Feed uses common Announcements tab for all roles without DSA/Banker directory listing', () => {
  assert.ok(
    homeSrc.includes("Tab(text: 'Announcements')") || homeSrc.includes("Tab(text: AppLocaleController.tr('announcements'))"),
    'News Feed must expose a common Announcements tab'
  );
  assert.ok(homeSrc.includes('fetchAdminPosts()'), 'Announcements tab must load admin posts');
  assert.equal(homeSrc.includes('dsa_registrations'), false, 'News Feed must not load DSA directory list');
  assert.equal(homeSrc.includes('banker_registrations'), false, 'News Feed must not load Banker directory list');
  assert.equal(homeSrc.includes('fetchDirectory'), false, 'News Feed must not call fetchDirectory');
  assert.equal(homeSrc.includes('UserProfileCard'), false, 'News Feed must not render directory profile cards');
});

test('My Loan dashboard exposes Fetch Fresh Files from Dhankund popup exclusively for bankers', () => {
  assert.ok(dashboardSrc.includes('Fetch Fresh Files from Dhankund'), 'Banker card title must be present');
  assert.ok(dashboardSrc.includes('if (_isBanker)'), 'Fresh files card must be gated to banker accounts');
  assert.ok(dashboardSrc.includes('showFetchFreshFilesPopup'), 'Tapping card must open the Fetch Fresh Files popup');
});

test('Mobile app uses Dhankund Global Private Limited branding and single My Referrals header', () => {
  const filesToCheck = [
    'DSA-Banker-flutter app/lib/main.dart',
    'DSA-Banker-flutter app/lib/presentation/auth/welcome_screen.dart',
    'DSA-Banker-flutter app/lib/presentation/customer_app/personal_loan_form_screen.dart',
    'DSA-Banker-flutter app/lib/presentation/customer_app/business_loan_form_screen.dart',
    'DSA-Banker-flutter app/lib/presentation/customer_app/general_loan_form_screen.dart',
    'DSA-Banker-flutter app/lib/presentation/shared/help_support_screen.dart',
  ];
  for (const relPath of filesToCheck) {
    const src = readFileSync(join(root, relPath), 'utf8');
    assert.equal(/dhankund\s+loan\s+services/i.test(src), false, `${relPath} must not reference Dhankund Loan Services`);
    assert.equal(/dhankund\s+global\s+private\s+limited/i.test(src), true, `${relPath} must reference Dhankund Global Private Limited`);
  }
  const referralSrc = readFileSync(join(root, 'DSA-Banker-flutter app/lib/presentation/partner_app/referral_dashboard_screen.dart'), 'utf8');
  assert.equal(referralSrc.includes("Text('My Referrals'"), false, 'ReferralDashboardScreen must not render duplicate inner My Referrals AppBar');
});
