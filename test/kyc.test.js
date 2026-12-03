import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
const earningsSrc = readFileSync(join(root, 'DSA-Banker-flutter app/lib/presentation/shared/my_earnings_screen.dart'), 'utf8');
const profileSrc = readFileSync(join(root, 'DSA-Banker-flutter app/lib/presentation/shared/my_profile_screen.dart'), 'utf8');
const crmKycSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/kyc_bank_page.dart'), 'utf8');

test('KYC submission stores details but never marks the user as verified', () => {
  const start = workerSrc.indexOf("app.post('/api/v1/me/kyc'");
  assert.ok(start > 0, '/api/v1/me/kyc route must exist');
  const end = workerSrc.indexOf("app.post('/api/v1/me/bank'", start);
  const block = workerSrc.slice(start, end);

  assert.equal(block.includes('kyc_completed: 1'), false, 'submitting PAN/Aadhaar must not complete KYC');
  assert.equal(block.includes('kycCompleted: true'), false, 'submitting PAN/Aadhaar must not complete KYC');
  assert.ok(block.includes('kycPan'), 'the submitted PAN must still be stored');
  assert.ok(block.includes('kycAadhaar'), 'the submitted Aadhaar must still be stored');
  assert.ok(block.includes('kycDocUrl'), 'the uploaded document must still be stored');
  assert.ok(block.includes('pendingReview: true'), 'the app must be able to show "in review"');
});

test('the CRM has an admin verification step for submitted KYC', () => {
  assert.ok(crmKycSrc.includes('_kycPendingUsers'), 'CRM must list users whose KYC is pending');
  assert.ok(crmKycSrc.includes('updateKycVerification'), 'CRM must be able to approve KYC');
});

test('the DSA app does not claim KYC was approved on submit', () => {
  assert.equal(earningsSrc.includes('Approved successfully'), false);
  assert.equal(earningsSrc.includes('Aadhaar verified'), false);
  assert.ok(earningsSrc.includes('Awaiting admin verification'));
  assert.ok(earningsSrc.includes('Submit for Verification'));
  assert.equal(profileSrc.includes('instant digital verification'), false);
});

test('changing submitted KYC details resets an existing verification', () => {
  const start = workerSrc.indexOf("app.post('/api/v1/me/kyc'");
  const end = workerSrc.indexOf("app.post('/api/v1/me/bank'", start);
  const block = workerSrc.slice(start, end);

  assert.ok(block.includes('SELECT kyc_completed'), 'the route must know whether the user is verified');
  assert.ok(block.includes('identityChanged'), 'the route must compare the submitted identity');
  assert.ok(block.includes('verificationReset'), 'a changed identity must reset verification');
  assert.ok(block.includes('kyc_completed = 0') || block.includes('rowPatch.kyc_completed = 0'), 'the column must be cleared');
  assert.ok(block.includes('verificationReset: verificationReset'), 'the app must learn that verification was reset');
});
