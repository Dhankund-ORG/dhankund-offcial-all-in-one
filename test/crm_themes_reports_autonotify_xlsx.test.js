import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

import { buildXlsxWorkbook, XLSX_MIME_TYPE } from '../worker/xlsx_builder.js';
import { buildRegisteredUsersXlsx } from '../worker/b2b_registrations.js';
import {
  buildMonthlyReportWorkbook,
  MONTHLY_REPORT_TYPES,
  classifyReferrerChannel,
  matchesIstMonth,
} from '../worker/monthly_reports.js';
import {
  buildKycBankReminderForUser,
  buildBankerPolicyReminderForUser,
  filterBankersWithoutPolicy,
} from '../worker/auto_notifications.js';

function decodeAscii(bytes) {
  return Buffer.from(bytes).toString('utf8');
}

test('buildXlsxWorkbook generates a valid PKWARE ZIP OOXML .xlsx package with control-char stripping', () => {
  const bytes = buildXlsxWorkbook([
    {
      name: 'Summary & Data / 2026',
      headers: ['Name', 'Amount (INR)', 'Notes'],
      rows: [
        ['Rahul Sharma', 1500000, 'Clean\u0000text\u0007with <xml> & "quotes"'],
        ['प्रमोद जी', 2500000, 'Hindi UTF-8 ₹25 Lakh'],
      ],
    },
  ]);

  assert.ok(bytes instanceof Uint8Array);
  assert.ok(bytes.length > 500);
  // ZIP Local File Header magic bytes PK\x03\x04
  assert.equal(bytes[0], 0x50);
  assert.equal(bytes[1], 0x4b);
  assert.equal(bytes[2], 0x03);
  assert.equal(bytes[3], 0x04);

  const text = decodeAscii(bytes);
  assert.ok(text.includes('[Content_Types].xml'));
  assert.ok(text.includes('_rels/.rels'));
  assert.ok(text.includes('xl/workbook.xml'));
  assert.ok(text.includes('xl/_rels/workbook.xml.rels'));
  assert.ok(text.includes('xl/styles.xml'));
  assert.ok(text.includes('xl/worksheets/sheet1.xml'));
  assert.ok(text.includes('Rahul Sharma'));
  assert.ok(text.includes('1500000'));
  assert.ok(text.includes('Cleantextwith &lt;xml&gt; &amp; &quot;quotes&quot;'));
  assert.ok(!text.includes('Clean\u0000text'));
  assert.ok(!text.includes('text\u0007with'));
  assert.equal(
    XLSX_MIME_TYPE,
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
  );
});

test('buildRegisteredUsersXlsx produces valid non-corrupt .xlsx workbook for B2B & Customer users', () => {
  const xlsx = buildRegisteredUsersXlsx([
    {
      partnerId: 'DK-DSA-001',
      name: 'Amit Verma',
      role: 'dsa',
      registrationStatus: 'approved',
      mobile: '9876543210',
      email: 'amit@example.com',
      company: 'Verma Finserv',
      kycCompleted: true,
      kycPan: 'ABCDE1234F',
      bankDetailsCompleted: false,
      createdAt: '2026-12-10T10:00:00Z',
    },
  ]);

  assert.equal(xlsx[0], 0x50);
  assert.equal(xlsx[1], 0x4b);
  const text = decodeAscii(xlsx);
  assert.ok(text.includes('Registered Users'));
  assert.ok(text.includes('DK-DSA-001'));
  assert.ok(text.includes('Amit Verma'));
  assert.ok(text.includes('VERIFIED'));
  assert.ok(text.includes('PENDING'));
});

test('buildMonthlyReportWorkbook generates all 8 monthly report types with channel breakdown', () => {
  const users = [
    { id: 'u_dsa', name: 'Rajesh DSA', role: 'dsa', mobile: '9111111111', custom_id: 'DSA-1', created_at: '2026-12-02T08:00:00Z', kyc_completed: 1, bank_details_completed: 1 },
    { id: 'u_banker', name: 'Neha Banker', role: 'banker', mobile: '9222222222', custom_id: 'BNK-1', created_at: '2026-12-03T08:00:00Z', kyc_completed: 1, bank_details_completed: 1 },
    { id: 'u_conn', name: 'Suresh Connector', role: 'connector', mobile: '9333333333', custom_id: 'CON-1', created_at: '2026-12-04T08:00:00Z', kyc_completed: 0, bank_details_completed: 0 },
    { id: 'staff_1', name: 'Mayank', role: 'staff', email: 'mayank@dhankund.com', designation: 'Senior Executive' },
  ];
  const loans = [
    { id: 'l1', lead_id: '1001', full_name: 'Client A', loan_type: 'Home Loan', loan_amount: '5000000', status: 'Disbursed', referrer_id: 'u_dsa', referrer_name: 'Rajesh DSA (dsa)', login_company_name: 'HDFC Bank', submitted_at: '2026-12-05T10:00:00Z', updated_at: '2026-12-12T10:00:00Z' },
    { id: 'l2', lead_id: '1002', full_name: 'Client B', loan_type: 'Personal Loan', loan_amount: '1000000', status: 'Disbursed', referrer_id: 'u_banker', referrer_name: 'Neha Banker (banker)', login_company_name: 'ICICI Bank', submitted_at: '2026-12-06T10:00:00Z', updated_at: '2026-12-13T10:00:00Z' },
    { id: 'l3', lead_id: '1003', full_name: 'Client C', loan_type: 'Business Loan', loan_amount: '2500000', status: 'Disbursed', referrer_id: 'u_conn', referrer_name: 'Suresh Connector (connector)', login_company_name: 'Axis Bank', submitted_at: '2026-12-07T10:00:00Z', updated_at: '2026-12-14T10:00:00Z' },
    { id: 'l4', lead_id: '1004', full_name: 'Client D', loan_type: 'Mortgage Loan', loan_amount: '3000000', status: 'Sanctioned', referrer_id: 'u_dsa', referrer_name: 'Rajesh DSA (dsa)', login_company_name: 'SBI', submitted_at: '2026-12-08T10:00:00Z', updated_at: '2026-12-15T10:00:00Z' },
  ];
  const dailyLeads = [
    { id: 'd1', lead_id: 'DL-1', name: 'Prospect 1', mobile_no: '9999988888', loan_amount: '750000', loan_type: 'Personal Loan', status: 'Converted', assigned_to: 'staff_1', assigned_to_name: 'Mayank', created_at: '2026-12-09T10:00:00Z' },
  ];
  const referrals = [
    { id: 'r1', lead_id: 'REF-1', referrer_id: 'u_conn', friend_name: 'Friend 1', friend_mobile: '9888877777', loan_type: 'Home Loan', estimated_amount: '4000000', status: 'Approved', created_at: '2026-12-10T10:00:00Z' },
  ];

  const usersById = new Map(users.map((u) => [u.id, u]));
  assert.equal(classifyReferrerChannel(loans[0], usersById), 'DSA');
  assert.equal(classifyReferrerChannel(loans[1], usersById), 'Banker');
  assert.equal(classifyReferrerChannel(loans[2], usersById), 'Connector / Partner');
  assert.equal(matchesIstMonth('2026-12-15T10:00:00Z', 2026, 12), true);
  assert.equal(matchesIstMonth('2026-11-15T10:00:00Z', 2026, 12), false);

  for (const rt of MONTHLY_REPORT_TYPES) {
    const bytes = buildMonthlyReportWorkbook({
      reportType: rt.id,
      year: 2026,
      month: 12,
      loans,
      dailyLeads,
      referrals,
      users,
      targets: [],
    });
    assert.equal(bytes[0], 0x50, `Expected ZIP header for ${rt.id}`);
    assert.equal(bytes[1], 0x4b, `Expected ZIP header for ${rt.id}`);
    assert.ok(bytes.length > 500, `Expected non-empty xlsx for ${rt.id}`);
  }

  const channelBytes = buildMonthlyReportWorkbook({
    reportType: 'channel_disbursement',
    year: 2026,
    month: 12,
    loans,
    dailyLeads,
    referrals,
    users,
    targets: [],
  });
  const channelText = decodeAscii(channelBytes);
  assert.ok(channelText.includes('Channel Disbursement'));
  assert.ok(channelText.includes('Partner Leaderboard'));
  assert.ok(channelText.includes('5000000'));
  assert.ok(channelText.includes('2500000'));
  assert.ok(channelText.includes('1000000'));
});

test('Auto-notification helpers accurately detect incomplete KYC/Bank users and bankers without policies', () => {
  assert.equal(buildKycBankReminderForUser({ name: 'Done', kyc_completed: 1, bank_details_completed: 1 }), null);

  const both = buildKycBankReminderForUser({ name: 'Ravi', kyc_completed: 0, bank_details_completed: 0 });
  assert.equal(both.category, 'kyc_bank_pending');
  assert.equal(both.actionRoute, '/profile/kyc-bank');

  const kycOnly = buildKycBankReminderForUser({ name: 'Ravi', kyc_completed: 0, bank_details_completed: 1 });
  assert.equal(kycOnly.category, 'kyc_pending');

  const bankOnly = buildKycBankReminderForUser({ name: 'Ravi', kyc_completed: 1, bank_details_completed: 0 });
  assert.equal(bankOnly.category, 'bank_pending');

  const bankers = [
    { id: 'b1', name: 'Banker Uploaded By UID', mobile: '9000000001', email: 'b1@bank.com', role: 'banker', company: 'HDFC' },
    { id: 'b2', name: 'Banker Uploaded By Mobile', mobile: '9000000002', email: 'b2@bank.com', role: 'banker', company: 'ICICI' },
    { id: 'b3', name: 'Banker Missing Policy', mobile: '9000000003', email: 'b3@bank.com', role: 'banker', company: 'Axis' },
  ];
  const policies = [
    { id: 'p1', uploaded_by_uid: 'b1' },
    { id: 'p2', banker_mobile: '+91 9000000002' },
  ];

  const missing = filterBankersWithoutPolicy(bankers, policies);
  assert.equal(missing.length, 1);
  assert.equal(missing[0].id, 'b3');

  const bankerRem = buildBankerPolicyReminderForUser(missing[0]);
  assert.equal(bankerRem.category, 'banker_policy_pending');
  assert.equal(bankerRem.actionRoute, '/banker/upload-policy');
  assert.ok(bankerRem.body.includes('Axis'));
});

test('worker.js wires .xlsx export, monthly reports, auto-notifications cron, and multi-company loan fields', () => {
  const workerSrc = fs.readFileSync(path.resolve('worker.js'), 'utf8');
  assert.ok(workerSrc.includes('buildRegisteredUsersXlsx'));
  assert.ok(workerSrc.includes('.xlsx'));
  assert.ok(workerSrc.includes('registerMonthlyReportRoutes'));
  assert.ok(workerSrc.includes('registerAutoNotificationRoutes'));
  assert.ok(workerSrc.includes('runAutomatedReminders(env)'));
  assert.ok(workerSrc.includes('is_multi_company_login'));
  assert.ok(workerSrc.includes('additional_company_logins'));
  assert.ok(workerSrc.includes('hasExplicitReferrerId'));
});
