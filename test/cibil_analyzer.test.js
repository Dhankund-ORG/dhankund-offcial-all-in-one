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

test('CRIF High Mark multi-page report extracts ALL 12 loans (Active, Closed, Not Disclosed, Write-off) without dropping any', () => {
  const crifAccountsText = Array.from({ length: 12 }, (_, idx) => {
    const n = idx + 1;
    const isClosed = n > 7;
    const isNotDisclosed = n === 4 || n === 5 || n === 6;
    const grantor = isNotDisclosed
      ? 'NOT DISCLOSED'
      : ['BAJAJ FINANCE LIMITED', 'HDFC BANK', 'KOTAK MAHINDRA BANK', 'LIC HOUSING FINANCE', 'STATE BANK OF INDIA', 'IDFC FIRST BANK', 'TATA CAPITAL', 'AXIS BANK', 'ICICI BANK'][idx % 9];
    const type = isNotDisclosed ? 'Consumer Loan' : ['Personal Loan', 'Home Loan', 'Credit Card', 'Auto Loan', 'Business Loan', 'Gold Loan'][idx % 6];
    const pageBreak = n % 3 === 1 ? `\n--- PAGE ${Math.floor(idx / 3) + 2} OF 6 ---\n` : '\n';
    return `${pageBreak}Account Type: ${type} | Account #: ${isNotDisclosed ? 'XXXX' : `CRIF${1000 + n}`} | Ownership: Individual | Status: ${isClosed ? 'Closed' : 'Active'}
Credit Grantor: ${grantor} | Disbursed Dt: ${String(n).padStart(2, '0')}-04-2023 | Close Dt: ${isClosed ? '15-10-2025' : '-'}
Disbursed Amt: ${(n * 100000).toLocaleString('en-IN')} | Current Bal: ${isClosed ? '0' : (n * 50000).toLocaleString('en-IN')} | Overdue Amt: ${n === 2 ? '12,000' : '0'} | InstlAmt/Freq: ₹${(n * 2500).toLocaleString('en-IN')}/Monthly
Tenure: ${12 + n * 6} | Write-Off Amt: ${n === 10 ? '15,000' : '0'} | Settlement Amt: ${n === 10 ? '10,000' : '0'}
Payment History / Asset Classification:
Dec:26 | Nov:26 | Oct:26 | Sep:26
${n === 2 ? '030/STD | 000/STD | 000/STD | 000/STD' : (n === 10 ? '090/SUB | 060/STD | 030/STD | LOS' : '000/STD | 000/STD | 000/STD | 000/STD')}`;
  }).join('\n\n');

  const fullCrifReport = `--- PAGE 1 OF 6 ---
CRIF HIGH MARK CREDIT INFORMATION REPORT
PERFORM CONSUMER 2.0: 758
CHM REF#: CHM-2026-99182
DATE OF ISSUE: 28-12-2026
CONSUMER NAME: PRAVEEN KUMAR VERMA
PAN: BDFPV5541K
ACCOUNT SUMMARY
Number of Accounts: 12 | Active Accounts: 7 | Closed Accounts: 5
CREDIT ENQUIRIES: 3

ACCOUNT INFORMATION
${crifAccountsText}

ENQUIRY INFORMATION
HDFC BANK | 10-12-2026 | Personal Loan | 5,00,000
`;

  const parsed = parseCibilTextDeterministic(fullCrifReport);
  assert.equal(parsed.summary.bureau_name, 'CRIF High Mark');
  assert.equal(parsed.summary.cibil_score, 758);
  assert.equal(parsed.summary.expected_accounts_in_report, 12);
  assert.equal(parsed.summary.pdf_page_count, 6);
  // MUST extract EVERY SINGLE ONE of the 12 accounts (including all 3 NOT DISCLOSED Consumer Loans!)
  assert.equal(parsed.accounts.length, 12);
  assert.equal(parsed.accounts[0].emi, 2500);
  assert.equal(parsed.accounts[1].overdue_amount, 12000);
  assert.match(parsed.accounts[1].payment_history_status, /Max DPD: 30/);
  assert.equal(parsed.accounts[9].total_writeoff_amount, 15000);
  assert.equal(parsed.accounts[9].settlement_amount, 10000);
  assert.match(parsed.accounts[9].payment_history_status, /High Risk/);

  // Verify Excel includes all 12 rows
  const xlsx = buildCibilAnalysisWorkbook(parsed);
  const xmlText = new TextDecoder().decode(xlsx);
  assert.ok(xmlText.includes('TOTAL (12 Accounts)'));
});

test('TransUnion CIBIL 4-column no-colon layout with single ACCOUNT DETAILS header extracts ALL accounts', () => {
  const noColonCibil = `
TRANSUNION CIBIL SCORE: 721
CONSUMER NAME: AMIT JOSHI
TOTAL ACCOUNTS: 5

ACCOUNT DETAILS
ACCOUNT | DATES | AMOUNTS | STATUS
MEMBER NAME  HDFC BANK | OPENED  01-01-2021 | HIGH CREDIT  10,00,000 | STATUS  Active
ACCOUNT TYPE  Personal Loan | CLOSED  - | CURRENT BALANCE  4,20,000
ACCOUNT NUMBER  PL001 | REPORTED  30-11-2026 | EMI  24,500
OWNERSHIP  Individual | | REPAYMENT TENURE  48

ACCOUNT | DATES | AMOUNTS | STATUS
MEMBER NAME  NOT DISCLOSED | OPENED  10-05-2022 | HIGH CREDIT  2,50,000 | STATUS  Active
ACCOUNT TYPE  Credit Card | CLOSED  - | CURRENT BALANCE  45,000
ACCOUNT NUMBER  NOT DISCLOSED | REPORTED  30-11-2026 | AMOUNT OVERDUE  0
OWNERSHIP  Individual

ACCOUNT | DATES | AMOUNTS | STATUS
MEMBER NAME  NOT DISCLOSED | OPENED  18-09-2022 | HIGH CREDIT  1,80,000 | STATUS  Closed
ACCOUNT TYPE  Consumer Loan | CLOSED  20-09-2023 | CURRENT BALANCE  0
ACCOUNT NUMBER  NOT DISCLOSED | REPORTED  30-09-2023 | AMOUNT OVERDUE  0
OWNERSHIP  Individual

ACCOUNT | DATES | AMOUNTS | STATUS
MEMBER NAME  SBI | OPENED  11-02-2020 | HIGH CREDIT  35,00,000 | STATUS  Active
ACCOUNT TYPE  Home Loan | CLOSED  - | CURRENT BALANCE  29,00,000
ACCOUNT NUMBER  HL9988 | REPORTED  30-11-2026 | EMI  31,200
OWNERSHIP  Joint | | REPAYMENT TENURE  240

ACCOUNT | DATES | AMOUNTS | STATUS
MEMBER NAME  AXIS BANK | OPENED  05-06-2019 | HIGH CREDIT  6,00,000 | STATUS  Closed
ACCOUNT TYPE  Auto Loan | CLOSED  05-06-2024 | CURRENT BALANCE  0
ACCOUNT NUMBER  AL5544 | REPORTED  30-06-2024 | EMI  12,500
OWNERSHIP  Individual | | REPAYMENT TENURE  60
`;
  const parsed = parseCibilTextDeterministic(noColonCibil);
  assert.equal(parsed.accounts.length, 5);
  assert.equal(parsed.accounts[0].credit_grantor, 'HDFC BANK');
  assert.equal(parsed.accounts[0].loan_amount, 1000000);
  assert.equal(parsed.accounts[0].emi, 24500);
  assert.equal(parsed.accounts[1].credit_grantor, 'Not Disclosed');
  assert.equal(parsed.accounts[3].lender_type, 'Public Sector Bank');
  assert.equal(parsed.accounts[4].loan_status, 'Closed');
});

test('Experian and Equifax multi-page tabular credit reports extract ALL rows across page breaks', () => {
  const multiPageTable = `--- PAGE 1 OF 3 ---
EXPERIAN CREDIT REPORT
EXPERIAN SCORE: 790
CONSUMER NAME: NEHA SHARMA
ACCOUNT INFORMATION
| Account Type | Account # | Credit Grantor | Ownership | Disbursed Dt | Status | Close Dt | Disbursed Amt | Current Bal | EMI | Tenure | Overdue Amt | Payment History |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Home Loan | HL101 | ICICI BANK | Individual | 12-01-2021 | Active | - | 50,00,000 | 41,00,000 | 43,000 | 240 | 0 | Clean (000) |
| Credit Card | CC202 | HDFC BANK | Individual | 05-03-2020 | Active | - | 3,00,000 | 18,000 | 0 | - | 0 | Clean (000) |
--- PAGE 2 OF 3 ---
| Personal Loan | PL303 | TATA CAPITAL | Individual | 10-08-2022 | Closed | 10-08-2025 | 4,00,000 | 0 | 13,500 | 36 | 0 | Clean (000) |
| Auto Loan | AL404 | KOTAK MAHINDRA BANK | Joint | 14-11-2023 | Active | - | 9,50,000 | 6,20,000 | 19,800 | 60 | 0 | Clean (000) |
--- PAGE 3 OF 3 ---
| Gold Loan | GL505 | MUTHOOT FINANCE | Individual | 01-02-2024 | Closed | 01-02-2025 | 1,20,000 | 0 | 0 | 12 | 0 | Clean (000) |
| Business Loan | BL606 | IDFC FIRST BANK | Individual | 15-05-2024 | Active | - | 15,00,000 | 11,40,000 | 48,200 | 36 | 0 | Clean (000) |
`;
  const parsed = parseCibilTextDeterministic(multiPageTable);
  assert.equal(parsed.summary.bureau_name, 'Experian');
  assert.equal(parsed.accounts.length, 6);
  assert.equal(parsed.accounts[4].lender_type, 'NBFC');
  assert.equal(parsed.accounts[5].credit_grantor, 'IDFC FIRST BANK');
});

test('analyzeCibilDocument invokes Workers AI completeness pass when deterministic extracts fewer than expected accounts', async () => {
  const unusualReportText = `
CRIF HIGH MARK CREDIT REPORT
CRIF SCORE: 735
CONSUMER NAME: VIKRAM PATEL
Number of Accounts: 4
ACCOUNT INFORMATION
Account 1: Home Loan from HDFC Bank disbursed 01-01-2020 amount 3000000 balance 2200000 active
Account 2: Personal Loan from Bajaj Finance disbursed 05-05-2022 amount 500000 balance 150000 active
Account 3: Credit Card from Axis Bank limit 200000 balance 25000 active
Account 4: Auto Loan from SBI disbursed 10-10-2019 amount 700000 closed 10-10-2024
`;
  let aiCalled = false;
  const mockEnv = {
    AI: {
      run: async () => {
        aiCalled = true;
        return {
          response: JSON.stringify({
            applicant_name: 'VIKRAM PATEL',
            cibil_score: 735,
            bureau_name: 'CRIF High Mark',
            accounts: [
              { account_type: 'Home Loan', credit_grantor: 'HDFC Bank', loan_amount: 3000000, current_balance: 2200000, loan_status: 'Active', loan_disbursement_date: '01-01-2020' },
              { account_type: 'Personal Loan', credit_grantor: 'Bajaj Finance', loan_amount: 500000, current_balance: 150000, loan_status: 'Active', loan_disbursement_date: '05-05-2022' },
              { account_type: 'Credit Card', credit_grantor: 'Axis Bank', loan_amount: 200000, current_balance: 25000, loan_status: 'Active' },
              { account_type: 'Auto Loan', credit_grantor: 'SBI', loan_amount: 700000, current_balance: 0, loan_status: 'Closed', loan_disbursement_date: '10-10-2019', loan_closure_date: '10-10-2024' },
            ],
          }),
        };
      },
    },
  };

  const res = await analyzeCibilDocument({
    env: mockEnv,
    extractedText: unusualReportText,
    fileName: 'crif_unusual.pdf',
  });
  assert.equal(aiCalled, true);
  assert.equal(res.accounts.length, 4);
  assert.equal(res.summary.total_accounts, 4);
  assert.equal(res.accounts[1].lender_type, 'NBFC');
  assert.equal(res.accounts[3].lender_type, 'Public Sector Bank');
});

