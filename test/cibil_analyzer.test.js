import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import {
  CIBIL_EXCEL_HEADERS,
  classifyLenderType,
  parseIndianAmount,
  normalizeDateString,
  normalizeTenure,
  deriveLoanStatus,
  analyzePaymentHistoryTokens,
  parseCibilTextDeterministic,
  analyzeCibilDocument,
  buildCibilAnalysisWorkbook,
  isPdfEncryptedBytes,
  extractTextFromPdfBytesFallback,
} from '../worker/cibil_analyzer.js';
import { isAdminOnlyDownloadKey, isPublicDownloadKey } from '../worker/files.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');

const SAMPLE_CIBIL_CIR_TEXT = `
TRANSUNION CIBIL CREDIT INFORMATION REPORT
CONTROL NUMBER: 4829103847
REPORT DATE: 28-12-2026
CIBIL TRANSUNION SCORE 2.0: 742

PERSONAL INFORMATION
CONSUMER NAME: RAHUL KUMAR SHARMA
DATE OF BIRTH: 15-08-1991
GENDER: MALE
INCOME TAX ID NUMBER: ABCDE1234F
MOBILE NUMBER: 9876543210
EMAIL ADDRESS: rahul.sharma@example.com

ACCOUNT(S)

ACCOUNT DETAILS
MEMBER NAME: HDFC BANK
ACCOUNT TYPE: Home Loan
ACCOUNT NUMBER: XXXX4589
OWNERSHIP: Individual
DATE OPENED / DISBURSED: 10-03-2022
DATE CLOSED: -
HIGH CREDIT / SANCTIONED AMOUNT: 45,00,000
CURRENT BALANCE: 38,50,000
EMI AMOUNT: 39,250
REPAYMENT TENURE: 240
AMOUNT OVERDUE: 0
WRITTEN-OFF AMOUNT (TOTAL): 0
SETTLEMENT AMOUNT: 0
ACCOUNT STATUS: Active
PAYMENT HISTORY
000 000 000 000 000 000
Dec-26 Nov-26 Oct-26 Sep-26 Aug-26 Jul-26

ACCOUNT DETAILS
MEMBER NAME: BAJAJ FINANCE LTD
ACCOUNT TYPE: Personal Loan
ACCOUNT NUMBER: PL9920183
OWNERSHIP: Joint
DATE OPENED / DISBURSED: 15-07-2023
HIGH CREDIT / SANCTIONED AMOUNT: 5,00,000
CURRENT BALANCE: 2,40,000
EMI: 16,500
REPAYMENT TENURE: 36 Months
AMOUNT OVERDUE: 33,000
WRITTEN-OFF AMOUNT (TOTAL): 0
SETTLEMENT AMOUNT: 0
LOAN STATUS: Active
PAYMENT HISTORY
Dec-26: 060  Nov-26: 030  Oct-26: 000  Sep-26: 000

ACCOUNT DETAILS
MEMBER NAME: SBI CARDS
ACCOUNT TYPE: Credit Card
ACCOUNT NUMBER: 4321XXXX9876
OWNERSHIP: Individual
DATE OPENED / DISBURSED: 01-02-2019
DATE CLOSED: 20-05-2024
HIGH CREDIT / SANCTIONED AMOUNT: 1,50,000
CURRENT BALANCE: 0
EMI: 0
REPAYMENT TENURE: 0
AMOUNT OVERDUE: 0
WRITTEN-OFF AMOUNT (TOTAL): 42,500
SETTLEMENT AMOUNT: 28,000
WRITTEN-OFF AND SETTLED STATUS: Post (WO) Settled
PAYMENT HISTORY
May-24: SUB  Apr-24: 090  Mar-24: 060  Feb-24: 030

ACCOUNT DETAILS
MEMBER NAME: LIC HOUSING FINANCE
ACCOUNT TYPE: Property Loan
ACCOUNT NUMBER: LICHF88210
OWNERSHIP: Individual
DATE OPENED / DISBURSED: 05-01-2018
DATE CLOSED: 10-01-2023
HIGH CREDIT / SANCTIONED AMOUNT: 12,00,000
CURRENT BALANCE: 0
EMI: 24,000
REPAYMENT TENURE: 60
AMOUNT OVERDUE: 0
WRITTEN-OFF AMOUNT (TOTAL): 0
SETTLEMENT AMOUNT: 0
PAYMENT HISTORY
000 000 000 000
Dec-22 Nov-22 Oct-22 Sep-22

ENQUIRY INFORMATION
HDFC BANK  12-11-2026  Personal Loan  5,00,000
ICICI BANK  04-09-2026  Credit Card  1,00,000
`;

test('CIBIL_EXCEL_HEADERS contains all 16 requested columns in exact order', () => {
  assert.equal(CIBIL_EXCEL_HEADERS.length, 16);
  assert.deepEqual(CIBIL_EXCEL_HEADERS, [
    'Account Type',
    'Account Number',
    'Lender Type',
    'Loan Amount / Disbd Amt / High Credit',
    'Credit Grantor / Company Name / Bank Name / Institution Name',
    'Ownership',
    'Loan Disbursement Date',
    'Loan Status',
    'Loan Closure Date',
    'Current Balance',
    'EMI',
    'Tenure',
    'Overdue Amount',
    'Total Writeoff Amount',
    'Settlement Amount',
    'Payment History Status',
  ]);
});

test('classifyLenderType accurately classifies Indian banks, HFCs, NBFCs, SFBs, and undisclosed', () => {
  assert.equal(classifyLenderType('State Bank of India'), 'Public Sector Bank');
  assert.equal(classifyLenderType('HDFC BANK'), 'Private Sector Bank');
  assert.equal(classifyLenderType('LIC HOUSING FINANCE'), 'Housing Finance Company (HFC)');
  assert.equal(classifyLenderType('BAJAJ FINANCE LTD'), 'NBFC');
  assert.equal(classifyLenderType('AU Small Finance Bank'), 'Small Finance Bank');
  assert.equal(classifyLenderType('Standard Chartered Bank'), 'Foreign Bank');
  assert.equal(classifyLenderType('Saraswat Co-operative Bank'), 'Co-operative Bank');
  assert.equal(classifyLenderType('NOT DISCLOSED'), 'Not Disclosed');
  assert.equal(classifyLenderType('HDFC Bank', 'Private Bank'), 'Private Bank');
});

test('normalization helpers parse Indian amounts, dates, tenure, and loan statuses', () => {
  assert.equal(parseIndianAmount('₹ 45,00,000'), 4500000);
  assert.equal(parseIndianAmount('Rs. 39,250.50'), 39250.5);
  assert.equal(parseIndianAmount('-'), 0);
  assert.equal(normalizeDateString('2023-07-15'), '15-07-2023');
  assert.equal(normalizeDateString('15-Aug-1991'), '15-08-1991');
  assert.equal(normalizeTenure('36'), '36 Months');
  assert.equal(normalizeTenure('5 Years'), '60 Months');
  assert.equal(deriveLoanStatus('', '10-01-2023', 0, 0, 0), 'Closed');
  assert.equal(deriveLoanStatus('Post (WO) Settled', '20-05-2024', 42500, 28000, 0), 'Post Write-Off Settled');
  assert.equal(deriveLoanStatus('', '', 0, 0, 50000), 'Active');
});

test('analyzePaymentHistoryTokens summarizes clean, delayed, and NPA DPD histories', () => {
  const clean = analyzePaymentHistoryTokens(['000', '000', '000', '000']);
  assert.match(clean.status, /Clean \(000 across 4M\)/);
  assert.equal(clean.max_dpd, 0);

  const delayed = analyzePaymentHistoryTokens(['000', '030', '060', '000']);
  assert.equal(delayed.max_dpd, 60);
  assert.equal(delayed.dpd_30_plus_count, 1);
  assert.equal(delayed.dpd_60_plus_count, 1);
  assert.match(delayed.status, /Severe Delay \(Max DPD: 60\)/);

  const npa = analyzePaymentHistoryTokens(['SUB', '090', '060']);
  assert.match(npa.status, /High Risk \(SUB\)/);
  assert.equal(npa.dpd_90_plus_count, 2);
});

test('parseCibilTextDeterministic extracts profile, all 4 accounts with 16 fields, and enquiries', () => {
  const parsed = parseCibilTextDeterministic(SAMPLE_CIBIL_CIR_TEXT);

  // Applicant & Score summary
  assert.equal(parsed.summary.applicant_name, 'RAHUL KUMAR SHARMA');
  assert.equal(parsed.summary.pan_number, 'ABCDE1234F');
  assert.equal(parsed.summary.cibil_score, 742);
  assert.equal(parsed.summary.control_number, '4829103847');
  assert.equal(parsed.summary.report_date, '28-12-2026');
  assert.equal(parsed.summary.bureau_name, 'TransUnion CIBIL');

  // Accounts
  assert.equal(parsed.accounts.length, 4);

  const [homeLoan, personalLoan, creditCard, closedProp] = parsed.accounts;

  assert.equal(homeLoan.account_type, 'Home Loan');
  assert.equal(homeLoan.account_number, 'XXXX4589');
  assert.equal(homeLoan.credit_grantor, 'HDFC BANK');
  assert.equal(homeLoan.lender_type, 'Private Sector Bank');
  assert.equal(homeLoan.loan_amount, 4500000);
  assert.equal(homeLoan.ownership, 'Individual');
  assert.equal(homeLoan.loan_disbursement_date, '10-03-2022');
  assert.equal(homeLoan.loan_status, 'Active');
  assert.equal(homeLoan.current_balance, 3850000);
  assert.equal(homeLoan.emi, 39250);
  assert.equal(homeLoan.tenure, '240 Months');
  assert.equal(homeLoan.overdue_amount, 0);
  assert.match(homeLoan.payment_history_status, /Clean \(000 across 6M\)/);

  assert.equal(personalLoan.account_type, 'Personal Loan');
  assert.equal(personalLoan.lender_type, 'NBFC');
  assert.equal(personalLoan.ownership, 'Joint');
  assert.equal(personalLoan.overdue_amount, 33000);
  assert.match(personalLoan.payment_history_status, /Max DPD: 60/);

  assert.equal(creditCard.account_type, 'Credit Card');
  assert.equal(creditCard.loan_status, 'Post Write-Off Settled');
  assert.equal(creditCard.loan_closure_date, '20-05-2024');
  assert.equal(creditCard.total_writeoff_amount, 42500);
  assert.equal(creditCard.settlement_amount, 28000);
  assert.match(creditCard.payment_history_status, /High Risk \(SUB\)/);

  assert.equal(closedProp.lender_type, 'Housing Finance Company (HFC)');
  assert.equal(closedProp.loan_status, 'Closed');
  assert.equal(closedProp.loan_closure_date, '10-01-2023');

  // Totals
  assert.equal(parsed.summary.total_accounts, 4);
  assert.equal(parsed.summary.total_sanctioned, 6350000);
  assert.equal(parsed.summary.total_current_balance, 4090000);
  assert.equal(parsed.summary.total_overdue, 33000);
  assert.equal(parsed.summary.total_writeoff, 42500);
  assert.equal(parsed.summary.total_settlement, 28000);

  // Enquiries
  assert.equal(parsed.enquiries.length, 2);
  assert.equal(parsed.enquiries[0].enquiry_date, '12-11-2026');
  assert.equal(parsed.enquiries[0].enquiry_amount, 500000);
});

test('buildCibilAnalysisWorkbook produces valid OOXML .xlsx with all 16 headers and 4 sheets', () => {
  const parsed = parseCibilTextDeterministic(SAMPLE_CIBIL_CIR_TEXT);
  const bytes = buildCibilAnalysisWorkbook({
    ...parsed,
    file_name: 'rahul_cibil.pdf',
    created_at: '2026-12-30T10:00:00Z',
  });

  // Verify PKZIP signature
  assert.equal(bytes[0], 0x50);
  assert.equal(bytes[1], 0x4b);
  assert.equal(bytes[2], 0x03);
  assert.equal(bytes[3], 0x04);

  const decoded = new TextDecoder().decode(bytes);
  // All 4 sheets present in workbook XML
  assert.ok(decoded.includes('CIBIL Complete Analysis'));
  assert.ok(decoded.includes('Applicant &amp; Score Summary'));
  assert.ok(decoded.includes('DPD Payment History'));
  assert.ok(decoded.includes('Credit Enquiries'));

  // Every single one of the 16 requested column headers must appear in the sheet XML
  for (const h of CIBIL_EXCEL_HEADERS) {
    assert.ok(decoded.includes(h), `Missing Excel column header: ${h}`);
  }
  assert.ok(decoded.includes('HDFC BANK'));
  assert.ok(decoded.includes('BAJAJ FINANCE LTD'));
  assert.ok(decoded.includes('TOTAL (4 Accounts)'));
});

test('PDF fallback stream extractor reads uncompressed PDF text and detects encrypted PDFs', async () => {
  const fakeUncompressedPdf = `%PDF-1.4
1 0 obj << /Length 120 >>
stream
BT
(TRANSUNION CIBIL SCORE: 780) Tj
T*
(MEMBER NAME: ICICI BANK) Tj
T*
(ACCOUNT TYPE: Auto Loan) Tj
T*
(ACCOUNT NUMBER: AL123456) Tj
T*
(HIGH CREDIT: 800000) Tj
T*
(CURRENT BALANCE: 350000) Tj
ET
endstream
endobj
%%EOF`;
  const pdfBytes = new TextEncoder().encode(fakeUncompressedPdf);
  assert.equal(isPdfEncryptedBytes(pdfBytes), false);

  const text = await extractTextFromPdfBytesFallback(pdfBytes);
  assert.ok(text.includes('ICICI BANK'));
  assert.ok(text.includes('Auto Loan'));

  const analysis = await analyzeCibilDocument({
    env: {},
    pdfBytes,
    fileName: 'sample.pdf',
  });
  assert.equal(analysis.error, undefined);
  assert.equal(analysis.summary.cibil_score, 780);
  assert.equal(analysis.accounts.length, 1);
  assert.equal(analysis.accounts[0].credit_grantor, 'ICICI BANK');
  assert.equal(analysis.accounts[0].lender_type, 'Private Sector Bank');

  // Encrypted PDF detection
  const encryptedBytes = new TextEncoder().encode('%PDF-1.7\n1 0 obj << /Encrypt 5 0 R >> endobj\n%%EOF');
  assert.equal(isPdfEncryptedBytes(encryptedBytes), true);
  const encRes = await analyzeCibilDocument({
    env: {},
    pdfBytes: encryptedBytes,
    fileName: 'locked.pdf',
  });
  assert.equal(encRes.code, 'PASSWORD_REQUIRED');
});

test('cibil_reports/ R2 prefix is strictly admin-only and never public', () => {
  assert.equal(isAdminOnlyDownloadKey('cibil_reports/abc/report.pdf'), true);
  assert.equal(isPublicDownloadKey('cibil_reports/abc/report.pdf'), false);
});

test('schema.sql, worker.js, openapi.js, and CRM UI are properly wired', () => {
  const schema = readFileSync(join(root, 'schema.sql'), 'utf8');
  const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
  const openapiSrc = readFileSync(join(root, 'worker/openapi.js'), 'utf8');
  const dashboardSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/dashboard_layout.dart'), 'utf8');
  const cibilPageSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/cibil_analyzer_page.dart'), 'utf8');
  const apiSvcSrc = readFileSync(join(root, 'dhankund_crm/lib/api_service.dart'), 'utf8');
  const loanFetchSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/loan_financial_fetch_page.dart'), 'utf8');
  const webIndexSrc = readFileSync(join(root, 'dhankund_crm/web/index.html'), 'utf8');

  assert.ok(schema.includes('CREATE TABLE IF NOT EXISTS cibil_analyses'));
  assert.ok(workerSrc.includes('registerCibilAnalyzerRoutes'));
  assert.ok(openapiSrc.includes('/api/v1/admin/cibil/analyze'));
  assert.ok(openapiSrc.includes('/api/v1/admin/cibil/analyses/{id}/excel'));
  assert.ok(dashboardSrc.includes('CIBIL PDF Analyzer'));
  assert.ok(dashboardSrc.includes('CibilAnalyzerPage'));
  assert.ok(cibilPageSrc.includes('Download Complete Excel (.xlsx)'));
  assert.ok(apiSvcSrc.includes('/api/v1/admin/cibil/analyze'));
  assert.ok(loanFetchSrc.includes('Upload CIBIL PDF'));
  assert.ok(webIndexSrc.includes('window.dhankundExtractPdfText'));
});
