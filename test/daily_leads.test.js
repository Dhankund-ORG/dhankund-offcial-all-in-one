import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import {
  DAILY_LEAD_STATUSES,
  normalizeStatus,
  isValidAttachmentUrl,
  normalizeAttachments,
  normalizeDailyLeadInput,
  rowToDailyLead,
  buildConvertedLoanPayload,
} from '../worker/daily_leads.js';
import {
  extractDailyLeadsFromRows,
  parseSpreadsheetBuffer,
  indexToColLetter,
} from '../worker/spreadsheet.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const schemaSql = readFileSync(join(root, 'schema.sql'), 'utf8');
const dailyLeadsSrc = readFileSync(join(root, 'worker/daily_leads.js'), 'utf8');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
const crmDailyLeadsPageSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/daily_leads_page.dart'), 'utf8');
const crmDailyLeadDetailSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/daily_lead_detail_page.dart'), 'utf8');
const crmDailyLeadHelpersSrc = readFileSync(join(root, 'dhankund_crm/lib/daily_leads_helpers.dart'), 'utf8');

test('daily_leads table and indexes exist in schema.sql and runtime migration', () => {
  assert.ok(schemaSql.includes('CREATE TABLE IF NOT EXISTS daily_leads'));
  for (const idx of [
    'idx_daily_leads_status',
    'idx_daily_leads_followup',
    'idx_daily_leads_created',
    'idx_daily_leads_mobile',
  ]) {
    assert.ok(schemaSql.includes(idx), 'schema.sql must define ' + idx);
    assert.ok(dailyLeadsSrc.includes(idx), 'ensureDailyLeadsSchema must define ' + idx);
  }
});

test('normalizeStatus falls back to New for unknown values', () => {
  assert.equal(normalizeStatus('follow-up'), 'Follow-up');
  assert.equal(normalizeStatus('CONVERTED'), 'Converted');
  assert.equal(normalizeStatus('not interested'), 'Not Interested');
  assert.equal(normalizeStatus('invalid'), 'New');
  assert.ok(DAILY_LEAD_STATUSES.includes('Converted'));
});

test('normalizeDailyLeadInput validates required fields and follow-up timestamps', () => {
  assert.ok(normalizeDailyLeadInput({}).error);
  assert.ok(normalizeDailyLeadInput({ name: 'Ramesh' }).error);
  assert.ok(normalizeDailyLeadInput({ name: 'Ramesh', mobile_no: '12345' }).error);
  assert.ok(
    normalizeDailyLeadInput({ name: 'Ramesh', mobile_no: '9876543210', next_followup_at: 'not-a-date' }).error
  );

  const ok = normalizeDailyLeadInput({
    name: '  Ramesh Verma ',
    mobile_no: '9876543210',
    loan_amount: '1500000',
    loan_type: 'Business Loan',
    referred_by: 'Suresh DSA',
    description: 'Needs OD limit next week',
    next_followup_at: '2026-12-10T11:00:00Z',
    attachments: [
      { kind: 'document', name: 'pan.pdf', url: '/api/v1/download/daily_leads%2Fdocs%2Fpan.pdf' },
      { kind: 'call_recording', name: 'call1.mp3', url: '/api/v1/download/daily_leads%2Frecordings%2Fcall1.mp3' },
      { kind: 'document', name: 'evil.js', url: 'javascript:alert(1)' },
    ],
  });

  assert.equal(ok.error, undefined);
  assert.equal(ok.data.name, 'Ramesh Verma');
  assert.equal(ok.data.mobile_no, '9876543210');
  assert.equal(ok.data.loan_amount, '1500000');
  assert.equal(ok.data.loan_type, 'Business Loan');
  assert.equal(ok.data.referred_by, 'Suresh DSA');
  assert.equal(ok.data.next_followup_at, '2026-12-10T11:00:00.000Z');
  const parsedAtts = JSON.parse(ok.data.attachments_json);
  assert.equal(parsedAtts.length, 2, 'unsafe javascript: attachment must be stripped');
  assert.equal(parsedAtts[0].kind, 'document');
  assert.equal(parsedAtts[1].kind, 'call_recording');
});

test('isValidAttachmentUrl rejects traversal and active schemes', () => {
  assert.equal(isValidAttachmentUrl('/api/v1/download/daily_leads%2Fdocs%2Fa.pdf'), true);
  assert.equal(isValidAttachmentUrl('/api/v1/download/..%2Fsecret'), false);
  assert.equal(isValidAttachmentUrl('javascript:alert(1)'), false);
  assert.equal(isValidAttachmentUrl(''), false);
});

test('normalizeAttachments caps attachment count and defaults kind safely', () => {
  const list = normalizeAttachments([
    { kind: 'unknown', name: 'doc.pdf', url: '/api/v1/download/daily_leads%2Fdocs%2Fdoc.pdf' },
    { kind: 'call_recording', name: 'rec.wav', url: '/api/v1/download/daily_leads%2Frecordings%2Frec.wav' },
  ]);
  assert.equal(list.length, 2);
  assert.equal(list[0].kind, 'document');
  assert.equal(list[1].kind, 'call_recording');
});

test('buildConvertedLoanPayload carries lead details, documents, call recordings, and notes into loan_applications', () => {
  const lead = rowToDailyLead({
    id: 'dl_1',
    lead_id: '0712260045000001',
    name: 'Anita Sharma',
    mobile_no: '9988776655',
    loan_amount: '2500000',
    loan_type: 'Home Loan',
    referred_by: 'Branch Manager',
    description: 'Property finalized in Indore',
    status: 'Interested',
    attachments_json: JSON.stringify([
      { kind: 'document', name: 'salary.pdf', url: '/api/v1/download/daily_leads%2Fdocs%2Fsalary.pdf' },
      { kind: 'call_recording', name: 'discussion.mp3', url: '/api/v1/download/daily_leads%2Frecordings%2Fdiscussion.mp3' },
    ]),
    created_by: 'staff_1',
  });

  const payload = buildConvertedLoanPayload(lead, { leadId: lead.lead_id });
  assert.equal(payload.full_name, 'Anita Sharma');
  assert.equal(payload.mobile_number, '9988776655');
  assert.equal(payload.loan_amount, '2500000');
  assert.equal(payload.loan_type, 'Home Loan');
  assert.equal(payload.referrer_name, 'Branch Manager');
  assert.equal(payload.status, 'Pending');
  assert.equal(payload.applicant_documents.daily_lead_document_1, '/api/v1/download/daily_leads%2Fdocs%2Fsalary.pdf');
  assert.equal(payload.applicant_documents.daily_lead_call_recording_1, '/api/v1/download/daily_leads%2Frecordings%2Fdiscussion.mp3');
  assert.equal(payload.applicant_documents.daily_lead_notes, 'Property finalized in Indore');
});

test('all daily leads routes are registered in worker.js and guarded by requireAdmin', () => {
  assert.ok(workerSrc.includes('registerDailyLeadsRoutes(app,'));
  for (const route of [
    "app.get('/api/v1/daily-leads', requireAdmin",
    "app.post('/api/v1/daily-leads', requireAdmin",
    "app.put('/api/v1/daily-leads/:id', requireAdmin",
    "app.patch('/api/v1/daily-leads/:id/status', requireAdmin",
    "app.delete('/api/v1/daily-leads/:id', deleteGuard",
    "app.post('/api/v1/daily-leads/:id/convert-to-loan', requireAdmin",
  ]) {
    assert.ok(dailyLeadsSrc.includes(route), 'missing guarded route: ' + route);
  }
  assert.ok(workerSrc.includes('requirePrimaryAdmin'), 'worker.js must pass primary admin delete guard');
});

test('Daily leads alternate_mobile_no is supported in schema, validation, conversion, and safe runtime migration', () => {
  assert.ok(schemaSql.includes('alternate_mobile_no TEXT'));
  assert.ok(!schemaSql.includes('idx_daily_leads_alt_mobile'), 'index must only be created after runtime ALTER TABLE');
  assert.ok(dailyLeadsSrc.includes('ALTER TABLE daily_leads ADD COLUMN alternate_mobile_no TEXT'));
  assert.ok(dailyLeadsSrc.includes('idx_daily_leads_alt_mobile'));

  // Reject short alternate mobile when provided
  assert.ok(
    normalizeDailyLeadInput({ name: 'Ramesh', mobile_no: '9876543210', alternate_mobile_no: '12345' }).error
  );

  // Deduplicate if alternate mobile equals primary mobile
  const sameRes = normalizeDailyLeadInput({
    name: 'Ramesh',
    mobile_no: '9876543210',
    alternate_mobile_no: '+91 9876543210',
  });
  assert.equal(sameRes.error, undefined);
  assert.equal(sameRes.data.alternate_mobile_no, null);

  // Preserve distinct alternate mobile
  const okRes = normalizeDailyLeadInput({
    name: 'Ramesh',
    mobile_no: '9876543210',
    alternate_mobile_no: '9123456789',
  });
  assert.equal(okRes.error, undefined);
  assert.equal(okRes.data.alternate_mobile_no, '9123456789');

  const lead = rowToDailyLead({
    id: 'dl_alt',
    lead_id: '0712260045000002',
    name: 'Ramesh',
    mobile_no: '9876543210',
    alternate_mobile_no: '9123456789',
    loan_type: 'Personal Loan',
    attachments_json: '[]',
  });
  assert.equal(lead.alternate_mobile_no, '9123456789');
  const loanPayload = buildConvertedLoanPayload(lead, { leadId: lead.lead_id });
  assert.equal(loanPayload.applicant_documents.daily_lead_alternate_mobile, '9123456789');
});

test('Spreadsheet parser auto-detects alternate mobile in named header, duplicate Mobile header, or immediately next column', async () => {
  assert.equal(indexToColLetter(0), 'A');
  assert.equal(indexToColLetter(2), 'C');
  assert.equal(indexToColLetter(26), 'AA');

  // Case 1: Explicit Alternate Mobile header
  const csvNamed = [
    'Name,Mobile No,Alternate Mobile,Loan Type,Loan Amount',
    'Rajesh Sharma,9876543210,9123456789,Home Loan,2500000',
    'Sunita Devi,+91 9988776655,,Personal Loan,500000',
    'Duplicate Alt,9811111111,9811111111,Business Loan,1000000',
  ].join('\n');
  const parsedNamed = await parseSpreadsheetBuffer(new TextEncoder().encode(csvNamed));
  const extNamed = extractDailyLeadsFromRows(parsedNamed.rows);
  assert.equal(extNamed.detectedColumns.mobile_no, 1);
  assert.equal(extNamed.detectedColumns.alternate_mobile_no, 2);
  assert.equal(extNamed.alternateMobileCount, 1);
  assert.equal(extNamed.validLeads[0].mobile_no, '9876543210');
  assert.equal(extNamed.validLeads[0].alternate_mobile_no, '9123456789');
  assert.equal(extNamed.validLeads[1].alternate_mobile_no, '');
  assert.equal(extNamed.validLeads[2].alternate_mobile_no, '', 'identical alt mobile must be deduplicated');

  // Case 2: Alternate mobile in NEXT column with blank header (exact user scenario!)
  const rowsNextColBlankHeader = [
    ['Name', 'Mobile No', '', 'Loan Type'],
    ['Vikram Patel', '9826012345', '9826099999', 'Business Loan'],
    ['Meena Joshi', '9893011111', '', 'Personal Loan'],
  ];
  const extNext = extractDailyLeadsFromRows(rowsNextColBlankHeader);
  assert.equal(extNext.detectedColumns.mobile_no, 1);
  assert.equal(extNext.detectedColumns.alternate_mobile_no, 2);
  assert.equal(extNext.validLeads[0].alternate_mobile_no, '9826099999');
  assert.equal(extNext.validLeads[1].alternate_mobile_no, '');
  assert.equal(extNext.columns.length, 4);
  assert.equal(extNext.columns[2].letter, 'C');

  // Case 3: Headerless spreadsheet with Name | Primary Mobile | Alternate Mobile in next column
  const rowsNoHeader = [
    ['Amit Kumar', '9876500001', '9.876500002E+09'],
    ['Neha Verma', '9876500003', ''],
  ];
  const extNoHeader = extractDailyLeadsFromRows(rowsNoHeader);
  assert.equal(extNoHeader.hasHeader, false);
  assert.equal(extNoHeader.detectedColumns.name, 0);
  assert.equal(extNoHeader.detectedColumns.mobile_no, 1);
  assert.equal(extNoHeader.detectedColumns.alternate_mobile_no, 2);
  assert.equal(extNoHeader.validLeads[0].alternate_mobile_no, '9876500002');

  // Case 4: User disables alternate mobile or overrides column explicitly
  const extDisabled = extractDailyLeadsFromRows(rowsNextColBlankHeader, { altMobileCol: 'none' });
  assert.equal(extDisabled.detectedColumns.alternate_mobile_no, undefined);
  assert.equal(extDisabled.validLeads[0].alternate_mobile_no, '');

  const rowsCustomCol = [
    ['Name', 'Mobile', 'City', 'Extra Col'],
    ['Deepak', '9876543210', 'Indore', '9999988888'],
  ];
  const extCustom = extractDailyLeadsFromRows(rowsCustomCol, { altMobileCol: 3 });
  assert.equal(extCustom.detectedColumns.alternate_mobile_no, 3);
  assert.equal(extCustom.validLeads[0].alternate_mobile_no, '9999988888');
});

test('CRM Daily Leads UI exposes Alternate Mobile selection in Excel import, form, search, and detail view', () => {
  assert.ok(crmDailyLeadsPageSrc.includes('Alternate Mobile No.'));
  assert.ok(crmDailyLeadsPageSrc.includes('Select Alternate Mobile Column'));
  assert.ok(crmDailyLeadsPageSrc.includes('alternate_mobile_no'));
  assert.ok(crmDailyLeadsPageSrc.includes('Call Alt'));
  assert.ok(crmDailyLeadDetailSrc.includes('Alternate Mobile Number'));
  assert.ok(crmDailyLeadDetailSrc.includes('Send Greeting To:'));
  assert.ok(crmDailyLeadHelpersSrc.includes("lead['alternate_mobile_no']"));
});
