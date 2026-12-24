import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import {
  WFH_COMMISSION_RATES,
  getWfhCommissionRate,
  calculateWfhEarnings,
  generateWfhCode,
  normalizeWorkMode,
  defaultDesignationForWfhMode,
} from '../worker/wfh_portal.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const schemaSql = readFileSync(join(root, 'schema.sql'), 'utf8');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
const wfhPageSrc = readFileSync(join(root, 'dhankund_official_site/src/app/work-from-home/page.tsx'), 'utf8');
const wfhCalcSrc = readFileSync(join(root, 'dhankund_official_site/src/components/WfhIncomeCalculator.tsx'), 'utf8');
const wfhIdCardSrc = readFileSync(join(root, 'dhankund_official_site/src/components/WfhIdCard.tsx'), 'utf8');
const wfhPortalSrc = readFileSync(join(root, 'dhankund_official_site/src/components/WfhPortal.tsx'), 'utf8');
const navbarSrc = readFileSync(join(root, 'dhankund_official_site/src/components/Navbar.tsx'), 'utf8');
const footerSrc = readFileSync(join(root, 'dhankund_official_site/src/components/Footer.tsx'), 'utf8');
const siteWorkerSrc = readFileSync(join(root, 'dhankund_official_site/worker.js'), 'utf8');
const llmsTxt = readFileSync(join(root, 'dhankund_official_site/public/llms.txt'), 'utf8');
const crmDashboardSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/dashboard_layout.dart'), 'utf8');

test('WFH commission rates match exact specification for all 5 loan categories', () => {
  assert.equal(WFH_COMMISSION_RATES['Personal Loan'], 0.0125);
  assert.equal(WFH_COMMISSION_RATES['Business Loan'], 0.0125);
  assert.equal(WFH_COMMISSION_RATES['Home Loan'], 0.0040);
  assert.equal(WFH_COMMISSION_RATES['Mortgage Loan'], 0.0060);
  assert.equal(WFH_COMMISSION_RATES['Car Loan'], 0.0040);

  assert.equal(getWfhCommissionRate('Personal Loan'), 0.0125);
  assert.equal(getWfhCommissionRate('Business Loan'), 0.0125);
  assert.equal(getWfhCommissionRate('Home Loan'), 0.0040);
  assert.equal(getWfhCommissionRate('Mortgage Loan (LAP)'), 0.0060);
  assert.equal(getWfhCommissionRate('Car Loan'), 0.0040);
});

test('calculateWfhEarnings computes exact Partner vs Job monthly income with Continuity & Target Salary bonuses', () => {
  // 4 Personal Loans x ₹5,00,000 = ₹20,00,000 volume
  // Base Commission = ₹20,00,000 x 1.25% = ₹25,000
  // Attendance 24 days (>=22) = ₹2,000 Continuity Bonus
  // Volume ₹20L (>=₹10L slab) = ₹5,000 Performance Salary Bonus
  // Job Total = ₹32,000 vs Partner Total = ₹25,000
  const pl = calculateWfhEarnings({
    loanType: 'Personal Loan',
    loanAmount: 500000,
    casesPerMonth: 4,
    attendanceDays: 24,
  });
  assert.equal(pl.totalVolume, 2000000);
  assert.equal(pl.baseCommission, 25000);
  assert.equal(pl.attendanceBonus, 2000);
  assert.equal(pl.performanceSalaryBonus, 5000);
  assert.equal(pl.partnerMonthlyIncome, 25000);
  assert.equal(pl.jobMonthlyIncome, 32000);
  assert.equal(pl.extraJobAdvantage, 7000);

  // 2 Mortgage Loans x ₹25,00,000 = ₹50,00,000 volume
  // Base Commission = ₹50L x 0.60% = ₹30,000
  // Attendance 18 days (>=15) = ₹1,000 Continuity Bonus
  // Volume ₹50L slab = ₹18,000 Performance Salary Bonus
  const lap = calculateWfhEarnings({
    loanType: 'Mortgage Loan',
    loanAmount: 2500000,
    casesPerMonth: 2,
    attendanceDays: 18,
  });
  assert.equal(lap.baseCommission, 30000);
  assert.equal(lap.attendanceBonus, 1000);
  assert.equal(lap.performanceSalaryBonus, 18000);
  assert.equal(lap.jobMonthlyIncome, 49000);

  // 1 Home Loan x ₹1,00,00,000 = ₹1 Cr -> 0.40% = ₹40,000 + ₹2,000 + ₹30,000 = ₹72,000
  const hl = calculateWfhEarnings({
    loanType: 'Home Loan',
    loanAmount: 10000000,
    casesPerMonth: 1,
    attendanceDays: 25,
  });
  assert.equal(hl.baseCommission, 40000);
  assert.equal(hl.performanceSalaryBonus, 30000);
  assert.equal(hl.jobMonthlyIncome, 72000);
});

test('WFH code generator & work mode helpers produce authentic identifiers', () => {
  const code = generateWfhCode(new Date('2026-12-25T05:00:00Z'));
  assert.match(code, /^DGPL-WFH-2026-[A-Z0-9]{4}$/);
  assert.equal(normalizeWorkMode('partner'), 'partner');
  assert.equal(normalizeWorkMode('job'), 'job');
  assert.equal(normalizeWorkMode('unknown'), 'job');
  assert.match(defaultDesignationForWfhMode('job'), /Work From Home/i);
});

test('D1 schema & shared API worker mount all WFH portal tables and routes', () => {
  assert.match(schemaSql, /CREATE TABLE IF NOT EXISTS wfh_profiles/);
  assert.match(schemaSql, /CREATE TABLE IF NOT EXISTS wfh_attendance/);
  assert.match(schemaSql, /CREATE TABLE IF NOT EXISTS wfh_leads/);
  assert.match(workerSrc, /registerWfhPortalRoutes/);
});

test('Official Website integrates /work-from-home for Google Jobs, AI discovery (llms.txt), Calculator, Attendance, Leads CRM & ID Card', () => {
  assert.ok(existsSync(join(root, 'dhankund_official_site/public/llms.txt')));
  assert.match(llmsTxt, /work-from-home/);
  assert.match(llmsTxt, /Personal Loan: 1\.25%/);
  assert.match(llmsTxt, /Mortgage Loan \(LAP\): 0\.60%/);

  assert.match(wfhPageSrc, /"@type":\s*"JobPosting"/);
  assert.match(wfhPageSrc, /"jobLocationType":\s*"TELECOMMUTE"/);
  assert.match(wfhPageSrc, /"@type":\s*"FAQPage"/);
  assert.match(navbarSrc, /\/work-from-home/);
  assert.match(footerSrc, /\/work-from-home/);
  assert.match(siteWorkerSrc, /\/work-from-home/);

  assert.match(wfhCalcSrc, /1\.25%/);
  assert.match(wfhCalcSrc, /0\.60%/);
  assert.match(wfhCalcSrc, /0\.40%/);
  assert.match(wfhIdCardSrc, /AUTHORIZED OFFLINE EMPLOYEE/);
  assert.match(wfhIdCardSrc, /Download Official ID Card/);
  assert.match(wfhPortalSrc, /\/api\/v1\/wfh\/attendance\/check-in/);
  assert.match(wfhPortalSrc, /\/api\/v1\/wfh\/leads/);
  assert.match(crmDashboardSrc, /WFH Associates/);
});
