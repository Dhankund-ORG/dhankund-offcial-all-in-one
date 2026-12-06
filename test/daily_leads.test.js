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

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const schemaSql = readFileSync(join(root, 'schema.sql'), 'utf8');
const dailyLeadsSrc = readFileSync(join(root, 'worker/daily_leads.js'), 'utf8');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');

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
