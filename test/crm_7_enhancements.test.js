import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { deflateRawSync } from 'node:zlib';

import {
  cleanPhoneCell,
  parseCsvText,
  parseSpreadsheetBuffer,
  extractDailyLeadsFromRows,
} from '../worker/spreadsheet.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
const dailyLeadsSrc = readFileSync(join(root, 'worker/daily_leads.js'), 'utf8');
const crmKycSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/kyc_bank_page.dart'), 'utf8');
const crmAppPolicySrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/app_uploaded_policies_page.dart'), 'utf8');
const crmBankerPolicySrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/banker_policies_page.dart'), 'utf8');
const crmBannersSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/banners_page.dart'), 'utf8');
const crmShareFilesSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/share_files_with_bankers_page.dart'), 'utf8');
const dsaEarningsSrc = readFileSync(join(root, 'DSA-Banker-flutter app/lib/presentation/shared/my_earnings_screen.dart'), 'utf8');

// Helper: build a minimal valid ZIP (.xlsx) with EOCD + Central Directory
function buildMinimalZip(entries) {
  const localParts = [];
  const cdParts = [];
  let offset = 0;

  for (const { name, content, deflate } of entries) {
    const nameBuf = Buffer.from(name, 'utf8');
    const rawBuf = Buffer.from(content, 'utf8');
    const dataBuf = deflate ? deflateRawSync(rawBuf) : rawBuf;
    const method = deflate ? 8 : 0;

    const localHeader = Buffer.alloc(30);
    localHeader.writeUInt32LE(0x04034b50, 0);
    localHeader.writeUInt16LE(20, 4);
    localHeader.writeUInt16LE(method, 8);
    localHeader.writeUInt32LE(dataBuf.length, 18);
    localHeader.writeUInt32LE(rawBuf.length, 22);
    localHeader.writeUInt16LE(nameBuf.length, 26);

    localParts.push(localHeader, nameBuf, dataBuf);

    const cdHeader = Buffer.alloc(46);
    cdHeader.writeUInt32LE(0x02014b50, 0);
    cdHeader.writeUInt16LE(20, 4);
    cdHeader.writeUInt16LE(20, 6);
    cdHeader.writeUInt16LE(method, 10);
    cdHeader.writeUInt32LE(dataBuf.length, 20);
    cdHeader.writeUInt32LE(rawBuf.length, 24);
    cdHeader.writeUInt16LE(nameBuf.length, 28);
    cdHeader.writeUInt32LE(offset, 42);

    cdParts.push(cdHeader, nameBuf);
    offset += localHeader.length + nameBuf.length + dataBuf.length;
  }

  const cdBuf = Buffer.concat(cdParts);
  const eocd = Buffer.alloc(22);
  eocd.writeUInt32LE(0x06054b50, 0);
  eocd.writeUInt16LE(entries.length, 8);
  eocd.writeUInt16LE(entries.length, 10);
  eocd.writeUInt32LE(cdBuf.length, 12);
  eocd.writeUInt32LE(offset, 16);

  return new Uint8Array(Buffer.concat([...localParts, cdBuf, eocd]));
}

// 1. KYC & Bank Account verification sync tests
test('bank submission enters CRM pending review and resets verification on changes', () => {
  const start = workerSrc.indexOf("app.post('/api/v1/me/bank'");
  assert.ok(start > 0, '/api/v1/me/bank route must exist');
  const end = workerSrc.indexOf("app.get('/api/v1/me/loans'", start);
  const block = workerSrc.slice(start, end);

  assert.equal(block.includes('bank_details_completed: 1'), false, 'submitting bank details must not bypass CRM review');
  assert.ok(block.includes('bankChanged'), 'must compare submitted bank details');
  assert.ok(block.includes('verificationReset'), 'must reset verification when bank account changes');
  assert.ok(block.includes('pendingReview: true'), 'must signal pending review');
  assert.ok(dsaEarningsSrc.includes('bankSubmitted'), 'DSA app must show in-review state for submitted bank details');
});

test('CRM kyc-bank-users endpoint orders by latest update and syncs columns with JSON data', () => {
  assert.ok(
    workerSrc.includes('ORDER BY COALESCE(updated_at, created_at) DESC'),
    'kyc-bank-users must return latest updated records first'
  );
  const kycPatchIdx = workerSrc.indexOf("app.patch('/api/v1/users/:uid/kyc'");
  const bankPatchIdx = workerSrc.indexOf("app.patch('/api/v1/users/:uid/bank'");
  const deleteIdx = workerSrc.indexOf("app.delete('/api/v1/users/:uid'", bankPatchIdx);
  const kycPatchBlock = workerSrc.slice(kycPatchIdx, bankPatchIdx);
  const bankPatchBlock = workerSrc.slice(bankPatchIdx, deleteIdx);

  assert.ok(kycPatchBlock.includes('mergeUserData'), 'KYC verification patch must sync users.data JSON');
  assert.ok(bankPatchBlock.includes('mergeUserData'), 'Bank verification patch must sync users.data JSON');
  assert.ok(crmKycSrc.includes('_kycVerifiedUsers'), 'CRM KYC tab must list KYC-verified users independently');
  assert.ok(crmKycSrc.includes('_bankVerifiedUsers'), 'CRM Bank tab must list Bank-verified users independently');
});

// 2 & 4. Policies professional color palette & bold bank name visibility
test('App Uploaded Policies displays bank name in dark bold text and uses PolicyPalette', () => {
  assert.ok(crmAppPolicySrc.includes('PolicyPalette'), 'App Uploaded Policies must use PolicyPalette');
  assert.equal(crmAppPolicySrc.includes('Colors.cyanAccent'), false, 'neon cyanAccent must be removed');
  assert.equal(crmAppPolicySrc.includes('Colors.pinkAccent'), false, 'neon pinkAccent must be removed');
  assert.equal(crmAppPolicySrc.includes('color: Colors.white, letterSpacing: 0.5'), false, 'invisible white heading must be removed');
  assert.ok(crmAppPolicySrc.includes('FontWeight.w800'), 'Bank name must be displayed in bold letters');
});

// 3. Banker Policies dynamic summary cards & clean palette
test('Banker Policies computes live KPI summary cards instead of hardcoded static values', () => {
  assert.ok(crmBankerPolicySrc.includes('computeBankPolicySummary'), 'must compute live KPI metrics');
  assert.equal(crmBankerPolicySrc.includes("value: '7 Banks'"), false, 'hardcoded 7 Banks must be removed');
  assert.equal(crmBankerPolicySrc.includes("value: '9 / 10 Policies'"), false, 'hardcoded M-Profile count must be removed');
  assert.equal(crmBankerPolicySrc.includes("value: '₹50K to ₹10 Cr'"), false, 'hardcoded ticket size must be removed');
  assert.equal(crmBankerPolicySrc.includes('Colors.cyanAccent'), false, 'neon cyanAccent must be removed');
});

// 5. Share Files with Bankers
test('bankers-matching-policy parses Indian currency strings and sorts matched bankers first', () => {
  const start = workerSrc.indexOf("app.get('/api/v1/crm/bankers-matching-policy'");
  const block = workerSrc.slice(start, start + 3500);
  assert.ok(block.includes('parsePolicyRupeeAmount'), 'must parse formatted rupee ticket amounts');
  assert.ok(block.includes('status IS NULL'), 'must include legacy approved policies with NULL status');
  assert.ok(block.includes('results.sort'), 'must sort policy-matched bankers first');
  assert.ok(crmShareFilesSrc.includes('_uploadCustomFile'), 'CRM must allow direct file upload');
  assert.ok(crmShareFilesSrc.includes('_extractLoanDocuments'), 'CRM must show all customer files from a loan');
});

// 6. App Banners CORS & Cropper
test('download route attaches CORS headers so Flutter Web CRM renders R2 banner images', () => {
  const start = workerSrc.indexOf("app.get('/api/v1/download/:filename{.*}'");
  const block = workerSrc.slice(start, start + 2600);
  assert.ok(block.includes("headers['Access-Control-Allow-Origin']"), 'download response must set Access-Control-Allow-Origin');
  assert.ok(block.includes("'Cross-Origin-Resource-Policy': 'cross-origin'"), 'download response must allow cross-origin embedding');
  assert.ok(crmBannersSrc.includes('BannerImageEditorDialog'), 'CRM banners page must integrate image crop/edit studio');
  assert.ok(crmBannersSrc.includes('ApiClient.resolveMediaUrl'), 'CRM banners page must normalize banner image URLs');
});

// 7. Daily Leads Excel / CSV bulk import
test('cleanPhoneCell handles +91, leading zero, formatting, and Excel scientific notation', () => {
  assert.equal(cleanPhoneCell('+91 98765-43210'), '9876543210');
  assert.equal(cleanPhoneCell('09876543210'), '9876543210');
  assert.equal(cleanPhoneCell('9.87654321E+09'), '9876543210');
  assert.equal(cleanPhoneCell('9876543210.0'), '9876543210');
});

test('CSV spreadsheet parsing extracts Name, Mobile, and optional fields with validation', async () => {
  const csv = [
    'Customer Name,Mobile Number,Loan Amount,Loan Type,Remarks',
    'Ramesh Sharma,+91 98765 43210,1500000,Home Loan,"Indore, Vijay Nagar"',
    'Anita Verma,9.123456789E+09,500000,Personal Loan,Salaried',
    'Bad Phone,12345,200000,Business Loan,Invalid',
  ].join('\n');

  const parsed = await parseSpreadsheetBuffer(new TextEncoder().encode(csv));
  assert.equal(parsed.format, 'csv');
  const extracted = extractDailyLeadsFromRows(parsed.rows);
  assert.equal(extracted.hasHeader, true);
  assert.equal(extracted.validLeads.length, 2);
  assert.equal(extracted.invalidRows.length, 1);
  assert.equal(extracted.validLeads[0].name, 'Ramesh Sharma');
  assert.equal(extracted.validLeads[0].mobile_no, '9876543210');
  assert.equal(extracted.validLeads[0].description, 'Indore, Vijay Nagar');
  assert.equal(extracted.validLeads[1].name, 'Anita Verma');
  assert.equal(extracted.validLeads[1].mobile_no, '9123456789');
  assert.equal(extracted.invalidRows[0].rowNumber, 4);
});

test('headerless 2-column Name & Mobile spreadsheet is auto-detected', () => {
  const rows = parseCsvText('Vikram Joshi,9988776655\nPooja Patel,9876501234');
  const extracted = extractDailyLeadsFromRows(rows);
  assert.equal(extracted.hasHeader, false);
  assert.equal(extracted.validLeads.length, 2);
  assert.equal(extracted.validLeads[0].name, 'Vikram Joshi');
  assert.equal(extracted.validLeads[0].mobile_no, '9988776655');
  assert.equal(extracted.validLeads[1].name, 'Pooja Patel');
  assert.equal(extracted.validLeads[1].mobile_no, '9876501234');
});

test('modern Excel .xlsx (deflated ZIP with sharedStrings + sheet1) parses cleanly into leads', async () => {
  const sharedStringsXml = `<?xml version="1.0" encoding="UTF-8"?>
    <sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
      <si><t>Name</t></si>
      <si><t>Mobile No</t></si>
      <si><t>Suresh &amp; Sons</t></si>
      <si><t>Priya Tiwari</t></si>
    </sst>`;
  const sheet1Xml = `<?xml version="1.0" encoding="UTF-8"?>
    <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
      <sheetData>
        <row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c></row>
        <row r="2"><c r="A2" t="s"><v>2</v></c><c r="B2"><v>9826012345</v></c></row>
        <row r="3"><c r="A3" t="s"><v>3</v></c><c r="B3"><v>9.755512345E+09</v></c></row>
      </sheetData>
    </worksheet>`;

  const xlsxBytes = buildMinimalZip([
    { name: 'xl/sharedStrings.xml', content: sharedStringsXml, deflate: true },
    { name: 'xl/worksheets/sheet1.xml', content: sheet1Xml, deflate: true },
  ]);

  const parsed = await parseSpreadsheetBuffer(xlsxBytes);
  assert.equal(parsed.format, 'xlsx');
  const extracted = extractDailyLeadsFromRows(parsed.rows);
  assert.equal(extracted.validLeads.length, 2);
  assert.equal(extracted.validLeads[0].name, 'Suresh & Sons');
  assert.equal(extracted.validLeads[0].mobile_no, '9826012345');
  assert.equal(extracted.validLeads[1].name, 'Priya Tiwari');
  assert.equal(extracted.validLeads[1].mobile_no, '9755512345');
});

test('legacy binary .xls returns an actionable error message', async () => {
  const ole2 = new Uint8Array([0xd0, 0xcf, 0x11, 0xe0, 0xa1, 0xb1, 0x1a, 0xe1, 0x00, 0x00]);
  const parsed = await parseSpreadsheetBuffer(ole2);
  assert.ok(parsed.error && parsed.error.includes('.xlsx'));
});

test('daily leads bulk Excel import routes are registered and guarded by requireAdmin', () => {
  assert.ok(dailyLeadsSrc.includes("app.post('/api/v1/daily-leads/import/parse', requireAdmin"));
  assert.ok(dailyLeadsSrc.includes("app.post('/api/v1/daily-leads/bulk', requireAdmin"));
});
