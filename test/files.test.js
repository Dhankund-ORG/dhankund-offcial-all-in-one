import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import {
  normalizeFileKey,
  isSafeFileKey,
  isPublicDownloadKey,
  isAdminOnlyDownloadKey,
  isAllowedContentType,
  isAllowedUploadKey,
  inferContentType,
  MAX_UPLOAD_BYTES,
} from '../worker/files.js';
import { signFileKey, verifyFileKey } from '../worker/auth.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');

// ---------- file key policy ----------

test('normalizeFileKey strips leading slashes and whitespace', () => {
  assert.equal(normalizeFileKey('  /blog/a.png '), 'blog/a.png');
  assert.equal(normalizeFileKey(null), '');
});

test('public prefixes stay public, private documents do not', () => {
  for (const key of [
    'blog/cover.png',
    'banners/1_banner.png',
    'bank_policies/1.pdf',
    'admin_posts_images/1.png',
    'news_feed_images/1.png',
    'profile_pictures/1.png',
    'status_media/1.png',
    'one_pager_123_policy.pdf',
  ]) {
    assert.equal(isPublicDownloadKey(key), true, key + ' must be public');
  }

  for (const key of [
    'kyc_documents/aadhaar.pdf',
    'bank_proofs/passbook.pdf',
    'banker_ids/id.png',
    'dsa_gumasta/license.pdf',
    'referrals/documents/x.pdf',
    'aadhaar.pdf',
    'loans/aadhaar.pdf',
  ]) {
    assert.equal(isPublicDownloadKey(key), false, key + ' must be private');
  }
});

test('unsafe file keys are rejected', () => {
  assert.equal(isSafeFileKey(''), false);
  assert.equal(isSafeFileKey('../etc/passwd'), false);
  assert.equal(isSafeFileKey('a/../../b'), false);
  assert.equal(isSafeFileKey('a\\b'), false);
  assert.equal(isSafeFileKey('a\u0000b'), false);
  assert.equal(isSafeFileKey('x'.repeat(513)), false);
  assert.equal(isSafeFileKey('kyc_documents/aadhaar.pdf'), true);
});

test('upload content types block executable markup', () => {
  assert.equal(isAllowedContentType('image/png'), true);
  assert.equal(isAllowedContentType('application/pdf'), true);
  assert.equal(isAllowedContentType('application/octet-stream'), true);
  assert.equal(isAllowedContentType('text/html'), false);
  assert.equal(isAllowedContentType('image/svg+xml'), false);
  assert.equal(isAllowedContentType('application/javascript'), false);
});

test('only admin/staff may write public content, users stay in their own folders', () => {
  assert.equal(isAllowedUploadKey('one_pager_1.pdf', false), false);
  assert.equal(isAllowedUploadKey('one_pager_1.pdf', true), true);
  assert.equal(isAllowedUploadKey('kyc_documents/x.pdf', false), true);
  assert.equal(isAllowedUploadKey('news_feed_images/x.png', false), true);
  assert.equal(isAllowedUploadKey('bank_policies/x.pdf', false), true);
  assert.equal(isAllowedUploadKey('blog/x.png', false), false);
  assert.equal(isAllowedUploadKey('banners/x.png', false), false);
  assert.equal(isAllowedUploadKey('admin_posts_images/x.png', false), false);
  assert.equal(isAllowedUploadKey('blog/x.png', true), true);
  assert.equal(isAllowedUploadKey('../x', true), false);
});

test('upload size cap is 25 MB', () => {
  assert.equal(MAX_UPLOAD_BYTES, 25 * 1024 * 1024);
});

test('octet-stream uploads get a real content type from the extension', () => {
  assert.equal(inferContentType('blog/a.png', 'application/octet-stream'), 'image/png');
  assert.equal(inferContentType('bank_policies/a.pdf', 'application/octet-stream'), 'application/pdf');
  assert.equal(inferContentType('kyc/a.JPG', ''), 'image/jpeg');
  assert.equal(inferContentType('blog/a.png', 'image/png'), 'image/png');
  assert.equal(inferContentType('unknown.bin', 'application/octet-stream'), 'application/octet-stream');
});

// ---------- signed URLs ----------

test('signed file key verifies and rejects tampering', async () => {
  const secret = 'test-secret';
  const key = 'kyc_documents/aadhaar.pdf';
  const signed = await signFileKey(key, secret, 600);
  assert.equal(await verifyFileKey(key, secret, signed.exp, signed.sig), true);
  assert.equal(await verifyFileKey('kyc_documents/other.pdf', secret, signed.exp, signed.sig), false);
  assert.equal(await verifyFileKey(key, 'wrong-secret', signed.exp, signed.sig), false);
  assert.equal(await verifyFileKey(key, secret, signed.exp, 'not-a-signature'), false);
});

test('expired signed file key is rejected', async () => {
  const secret = 'test-secret';
  const key = 'kyc_documents/aadhaar.pdf';
  const expired = Math.floor(Date.now() / 1000) - 10;
  const signed = await signFileKey(key, secret, 1);
  // Re-sign the same key for a time in the past by checking the verifier directly.
  assert.equal(await verifyFileKey(key, secret, expired, signed.sig), false);
});

// ---------- route wiring ----------

test('device registration requires a session and ignores a body user_id', () => {
  const start = workerSrc.indexOf("app.post('/api/v1/devices'");
  const block = workerSrc.slice(start, start + 1200);
  assert.ok(block.includes("auth"), 'devices route must use the auth middleware');
  assert.ok(block.includes('c.get(\'user\')'), 'devices route must read the session user');
  assert.ok(block.includes('me.sub'), 'devices route must store the session user id');
  assert.ok(!block.includes('b.user_id'), 'devices route must not trust a body user_id');
});

test('download route separates public keys from private documents', () => {
  const start = workerSrc.indexOf("app.get('/api/v1/download/:filename{.*}'");
  const block = workerSrc.slice(start, start + 2000);
  assert.ok(block.includes('isPublicDownloadKey'), 'download route must classify keys');
  assert.ok(block.includes('verifyFileKey'), 'download route must accept signed URLs');
  assert.ok(block.includes('Unauthorized'), 'private downloads must reject anonymous callers');
  assert.ok(block.includes('!owner && !isAdminRole(me.role)'), 'legacy private objects must stay admin-only');
  assert.ok(block.includes("'X-Content-Type-Options': 'nosniff'"), 'downloads must be nosniff');
});

test('upload route records owner metadata and enforces limits', () => {
  const start = workerSrc.indexOf("app.post('/api/v1/upload'");
  const block = workerSrc.slice(start, start + 1500);
  assert.ok(block.includes('customMetadata'), 'upload must record the owner');
  assert.ok(block.includes('MAX_UPLOAD_BYTES'), 'upload must enforce a size cap');
  assert.ok(block.includes('isAllowedContentType'), 'upload must validate content type');
  assert.ok(block.includes('isAllowedUploadKey'), 'upload must validate the key');
});

test('contact lead is rate limited and escapes email HTML', () => {
  const start = workerSrc.indexOf("app.post('/api/v1/contact-lead'");
  const nextRoute = workerSrc.indexOf("app.get('/api/v1/broadcasts'", start);
  const block = workerSrc.slice(start, nextRoute > start ? nextRoute : start + 6000);
  assert.ok(block.includes('checkClientIpBlocked'), 'contact lead must honour IP blocks');
  assert.ok(block.includes("'contact-lead'"), 'contact lead must log a rate-limit action');
  assert.ok(block.includes('honeypot'), 'contact lead must detect bots');
  assert.ok(block.includes('escapeHtml'), 'contact lead must escape email HTML');
});

test('forwarding a lead signs private documents for the banker', () => {
  const start = workerSrc.indexOf('async function shareableDocumentUrl');
  assert.ok(start >= 0, 'share-file-banker must prepare the document URL');
  const block = workerSrc.slice(start, start + 3000);
  assert.ok(block.includes('isPublicDownloadKey'), 'public documents must stay unsigned');
  assert.ok(block.includes('signFileKey'), 'private documents must be signed');
  assert.ok(block.includes('30 * 24 * 60 * 60'), 'shared documents must live for 30 days');
  assert.ok(block.includes('isAdminRole(me.role)'), 'only an owner or admin may share a private object');
  assert.ok(block.includes('R2_BUCKET.head'), 'missing objects must not be shared');
});

test('share-file-banker stores the prepared document URL', () => {
  const start = workerSrc.indexOf("app.post('/api/v1/crm/share-file-banker'");
  const block = workerSrc.slice(start, start + 2200);
  assert.ok(block.includes('shareableDocumentUrl(c.env, me, b.document_url)'), 'route must prepare document_url');
  assert.ok(block.includes('document_url: documentUrl'), 'route must store the prepared document_url');
  assert.ok(!block.includes('document_url: b.document_url'), 'route must not store a raw private key');
});

test('audio call recordings and office spreadsheets are allowed while daily_leads and crm_chat stay admin-only', () => {
  assert.equal(isAllowedContentType('audio/mpeg'), true);
  assert.equal(isAllowedContentType('audio/wav'), true);
  assert.equal(isAllowedContentType('audio/mp4'), true);
  assert.equal(isAllowedContentType('text/csv'), true);
  assert.equal(inferContentType('daily_leads/recordings/call.mp3', 'application/octet-stream'), 'audio/mpeg');
  assert.equal(inferContentType('crm_chat/room1/note.m4a', 'application/octet-stream'), 'audio/mp4');
  assert.equal(inferContentType('daily_leads/docs/sheet.xlsx', ''), 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');

  assert.equal(isPublicDownloadKey('daily_leads/recordings/call.mp3'), false);
  assert.equal(isPublicDownloadKey('crm_chat/dm_1/secret.pdf'), false);
  assert.equal(isAdminOnlyDownloadKey('daily_leads/recordings/call.mp3'), true);
  assert.equal(isAdminOnlyDownloadKey('crm_chat/dm_1/secret.pdf'), true);
  assert.equal(isAdminOnlyDownloadKey('kyc_documents/aadhaar.pdf'), false);
  assert.equal(isAllowedUploadKey('daily_leads/recordings/call.mp3', false), false);
  assert.equal(isAllowedUploadKey('crm_chat/dm_1/secret.pdf', false), false);
  assert.equal(isAllowedUploadKey('daily_leads/recordings/call.mp3', true), true);
  assert.equal(isAllowedUploadKey('crm_chat/dm_1/secret.pdf', true), true);
});
