import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { buildGroundedLoanReply } from '../worker/app_features.js';
import { isPublicDownloadKey, inferContentType, isAllowedContentType } from '../worker/files.js';

test('banker my-policy endpoint matches only banker own records, never bank_name alone', () => {
  const workerSrc = fs.readFileSync(new URL('../worker.js', import.meta.url), 'utf8');
  const start = workerSrc.indexOf("app.get('/api/v1/banker/my-policy'");
  assert.ok(start > 0, 'my-policy route must exist in worker.js');
  const snippet = workerSrc.slice(start, start + 1400);
  assert.ok(
    !snippet.includes('lower(trim(bank_name)) = lower(trim(?))'),
    'my-policy query must NOT match other bankers policies purely by bank_name'
  );
  assert.ok(snippet.includes('uploaded_by_uid = ?'), 'my-policy must match uploaded_by_uid');
});

test('worker.js supports Range streaming for promo videos and mounts registerAppFeatureRoutes', () => {
  const workerSrc = fs.readFileSync(new URL('../worker.js', import.meta.url), 'utf8');
  assert.ok(workerSrc.includes('registerAppFeatureRoutes(app,'), 'registerAppFeatureRoutes must be registered');
  assert.ok(workerSrc.includes("'Accept-Ranges': 'bytes'"), 'download handler must advertise Accept-Ranges');
  assert.ok(workerSrc.includes('status: 206'), 'download handler must support HTTP 206 partial video responses');
});

test('files.js allows app_videos/ public streaming and MP4 MIME inference', () => {
  assert.equal(isPublicDownloadKey('app_videos/1700000000_promo.mp4'), true);
  assert.equal(inferContentType('app_videos/1700000000_promo.mp4', 'application/octet-stream'), 'video/mp4');
  assert.equal(isAllowedContentType('video/mp4'), true);
});

test('buildGroundedLoanReply returns accurate English & Hindi loan guidance and live bank policy match', () => {
  const enDocs = buildGroundedLoanReply('What documents are required for Personal Loan?', { lang: 'en' });
  assert.ok(enDocs.includes('PAN Card'), 'English personal loan docs should include PAN Card');
  assert.ok(enDocs.includes('Salary Slips'), 'English personal loan docs should include Salary Slips');

  const hiDocs = buildGroundedLoanReply('पर्सनल लोन के लिए क्या दस्तावेज़ चाहिए?', { lang: 'hi' });
  assert.ok(hiDocs.includes('पैन कार्ड'), 'Hindi personal loan docs should be in Devanagari');
  assert.ok(hiDocs.includes('सैलरी स्लिप'), 'Hindi personal loan docs should mention salary slip');

  const bankMatch = buildGroundedLoanReply('Tell me about HDFC Bank policy', {
    lang: 'en',
    policies: [
      {
        bank_name: 'HDFC Bank',
        loan_type: 'Personal Loan',
        min_cibil: 720,
        min_ticket_size: '₹1 Lakh',
        max_ticket_size: '₹40 Lakh',
        interest_rate: '10.75% p.a.',
      },
    ],
  });
  assert.ok(bankMatch.includes('HDFC Bank'));
  assert.ok(bankMatch.includes('720'));
  assert.ok(bankMatch.includes('10.75% p.a.'));
});
