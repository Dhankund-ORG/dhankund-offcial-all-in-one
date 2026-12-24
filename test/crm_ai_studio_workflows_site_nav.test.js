import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import { buildFallbackCreativePlan } from '../worker/app_features.js';
import {
  DEFAULT_GREETING_APP_LINK,
  normalizeGreetingLink,
} from '../worker/daily_leads.js';
import { referralPayoutSumSql } from '../worker/referrals.js';
import { inferContentType } from '../worker/files.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const wranglerToml = readFileSync(join(root, 'wrangler.toml'), 'utf8');
const schemaSql = readFileSync(join(root, 'schema.sql'), 'utf8');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
const appFeaturesSrc = readFileSync(join(root, 'worker/app_features.js'), 'utf8');
const dailyLeadsSrc = readFileSync(join(root, 'worker/daily_leads.js'), 'utf8');
const navbarSrc = readFileSync(join(root, 'dhankund_official_site/src/components/Navbar.tsx'), 'utf8');
const contactPageSrc = readFileSync(join(root, 'dhankund_official_site/src/app/contact/page.tsx'), 'utf8');
const siteWorkerSrc = readFileSync(join(root, 'dhankund_official_site/worker.js'), 'utf8');
const crmDashboardSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/dashboard_layout.dart'), 'utf8');
const crmLoansSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/loans_page.dart'), 'utf8');
const crmLoanFormSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/loan_lead_form_page.dart'), 'utf8');
const crmReferralsSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/referrals_page.dart'), 'utf8');
const crmWhatsappSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/whatsapp_inbox_page.dart'), 'utf8');
const crmDailyDetailSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/daily_lead_detail_page.dart'), 'utf8');
const crmDailyLeadsSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/daily_leads_page.dart'), 'utf8');
const crmAiStudioSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/ai_creative_studio_page.dart'), 'utf8');

test('1. AI Banner & Video Studio: Cloudflare Workers AI binding & fallback creative plan', () => {
  assert.match(wranglerToml, /\[env\.production\.ai\]/);
  assert.match(wranglerToml, /binding\s*=\s*"AI"/);
  assert.match(appFeaturesSrc, /\/api\/v1\/admin\/ai\/generate-creative/);

  const enPlan = buildFallbackCreativePlan('Home Loan festive offer @ 8.35%', { lang: 'en', style: 'festive_offer' });
  assert.ok(enPlan.title.length > 0);
  assert.ok(enPlan.subtitle.length > 0);
  assert.equal(enPlan.color_hex, '0xFFD63031');
  assert.equal(enPlan.scenes.length, 3);

  const hiPlan = buildFallbackCreativePlan('बिजनेस लोन ऑफर', { lang: 'hi', style: 'emerald_growth' });
  assert.match(hiPlan.cta, /9669084666/);
  assert.equal(hiPlan.scenes.length, 3);

  assert.equal(inferContentType('app_videos/ai_promo_123.webm', 'application/octet-stream'), 'video/webm');
  assert.match(crmDashboardSrc, /AI Banner & Video Studio/);
  assert.match(crmAiStudioSrc, /generateAiBannerAndVideo/);
});

test('2. Official Website moves Privacy Policy & Terms inside Contact dropdown and Contact page', () => {
  // Top-level navItems must not list /privacy or /terms outside Contact
  const navItemsBlock = navbarSrc.match(/const navItems\s*=\s*\[[\s\S]*?\];/);
  assert.ok(navItemsBlock, 'Navbar navItems array exists');
  assert.doesNotMatch(navItemsBlock[0], /\/privacy/);
  assert.doesNotMatch(navItemsBlock[0], /\/terms/);

  // Contact dropdown houses /contact, /privacy, /terms
  const subItemsBlock = navbarSrc.match(/const contactSubItems\s*=\s*\[[\s\S]*?\];/);
  assert.ok(subItemsBlock, 'Navbar contactSubItems array exists');
  assert.match(subItemsBlock[0], /\/contact/);
  assert.match(subItemsBlock[0], /\/privacy/);
  assert.match(subItemsBlock[0], /\/terms/);

  // Contact page itself also includes Privacy Policy & Terms links
  assert.match(contactPageSrc, /href="\/privacy"/);
  assert.match(contactPageSrc, /href="\/terms"/);

  // SSR blog navbar mirrors Contact dropdown
  assert.match(siteWorkerSrc, /nav-dropdown-menu/);
  assert.match(siteWorkerSrc, /href="\/privacy"/);
  assert.match(siteWorkerSrc, /href="\/terms"/);
});

test('3. Loan Pipelines supports rejection_reason in schema, API, and CRM UI', () => {
  assert.match(schemaSql, /CREATE TABLE IF NOT EXISTS loan_applications[\s\S]*rejection_reason TEXT/);
  assert.match(workerSrc, /ALTER TABLE loan_applications ADD COLUMN rejection_reason TEXT/);
  assert.match(workerSrc, /app\.patch\('\/api\/v1\/loans\/:id\/status'/);
  assert.match(crmLoansSrc, /_showRejectionReasonDialog/);
  assert.match(crmLoansSrc, /REJECTION REASON/);
  assert.match(crmLoanFormSrc, /_rejectionReasonController/);
});

test('4 & 9. Payout & Referrals supports Rejected/Sanctioned/Disbursed + updated Target Loan Types', () => {
  assert.match(schemaSql, /CREATE TABLE IF NOT EXISTS referrals[\s\S]*rejection_reason TEXT/);
  assert.match(workerSrc, /ALTER TABLE referrals ADD COLUMN rejection_reason TEXT/);

  const disbursedSql = referralPayoutSumSql(['earned', 'disbursed']);
  assert.match(disbursedSql, /lower\(status\) IN \('earned', 'disbursed'\)/);
  const processingSql = referralPayoutSumSql(['approved', 'sanctioned']);
  assert.match(processingSql, /lower\(status\) IN \('approved', 'sanctioned'\)/);

  // Status options in CRM Referrals
  assert.match(crmReferralsSrc, /'Sanctioned'/);
  assert.match(crmReferralsSrc, /'Disbursed'/);
  assert.match(crmReferralsSrc, /'Rejected'/);

  // Target Loan Types: Mortgage Loan, Credit Card, Commercial Vehicle Loan added; Gold Loan removed
  const loanTypesBlock = crmReferralsSrc.match(/_addReferralLoanTypes\s*=\s*\[[\s\S]*?\];/);
  assert.ok(loanTypesBlock, '_addReferralLoanTypes list exists');
  assert.match(loanTypesBlock[0], /'Mortgage Loan'/);
  assert.match(loanTypesBlock[0], /'Credit Card'/);
  assert.match(loanTypesBlock[0], /'Commercial Vehicle Loan'/);
  assert.doesNotMatch(loanTypesBlock[0], /Gold Loan/);
});

test('5. WhatsApp Chat supports keyboard Enter to send and Shift+Enter for newline', () => {
  assert.match(crmWhatsappSrc, /LogicalKeyboardKey\.enter/);
  assert.match(crmWhatsappSrc, /isShiftPressed/);
  assert.match(crmWhatsappSrc, /TextInputAction\.send/);
  assert.match(crmWhatsappSrc, /onSubmitted:\s*\(_\)\s*=>\s*_sendText\(\)/);
});

test('6 & 7. Daily Leads greeting uses allotted employee mobile + editable Mobile App download link', () => {
  assert.equal(
    DEFAULT_GREETING_APP_LINK,
    'https://play.google.com/store/apps/details?id=com.dhankund.banker'
  );
  assert.equal(normalizeGreetingLink('').url, DEFAULT_GREETING_APP_LINK);
  assert.equal(
    normalizeGreetingLink('https://www.dhankund.com/app').url,
    'https://www.dhankund.com/app'
  );
  assert.ok(normalizeGreetingLink('javascript:alert(1)').error);
  assert.ok(normalizeGreetingLink('https://bad url with spaces').error);

  assert.match(schemaSql, /CREATE TABLE IF NOT EXISTS crm_settings/);
  assert.match(dailyLeadsSrc, /\/api\/v1\/daily-leads\/greeting-settings/);
  assert.match(dailyLeadsSrc, /assigned_to_mobile/);
  assert.match(crmDashboardSrc, /Allotted Official Mobile Number/);
  assert.match(crmDailyLeadsSrc, /_showEmployeeMobileAllotmentDialog/);
  assert.match(crmDailyDetailSrc, /kDefaultGreetingAppDownloadLink/);
  assert.match(crmDailyDetailSrc, /Mobile App Download Link \(Editable/);
  assert.match(crmDailyDetailSrc, /Direct Mobile:/);
});

test('8. Mobile Chrome Back button never overlaps Save Lead / action buttons', () => {
  assert.match(crmDailyDetailSrc, /actions:\s*isMobile\s*\?\s*null/);
  assert.match(crmDailyDetailSrc, /Back to Leads/);
  assert.match(crmLoanFormSrc, /actions:\s*isMobile\s*\?\s*null/);
  assert.match(crmLoanFormSrc, /bottomNavigationBar:\s*isMobile/);
});
