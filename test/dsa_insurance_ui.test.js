import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const screenSrc = readFileSync(
  join(root, 'DSA-Banker-flutter app/lib/presentation/customer_app/insurance_application_screen.dart'),
  'utf8'
);

test('the insurance form does not promise quotes or a 2-hour callback', () => {
  assert.equal(/within 2 hours/i.test(screenSrc), false, 'no unstaffed 2-hour SLA may be promised');
  assert.equal(/instant quotes/i.test(screenSrc), false, 'there is no quote engine');
  assert.equal(screenSrc.includes('२ घंटे'), false, 'the Hindi success text must not promise 2 hours');
});

test('the success dialog only confirms the application was received', () => {
  const start = screenSrc.indexOf('void _showSuccessPopup()');
  assert.ok(start > 0, 'the success dialog must exist');
  const block = screenSrc.slice(start, screenSrc.indexOf('Widget build', start));

  assert.ok(block.includes('आवेदन हमें मिल गया है'), 'the dialog confirms receipt');
  assert.ok(/will review it and contact you/i.test(block), 'the dialog describes a review, not a timed callback');
});

test('the form states that it is only a lead, not a policy', () => {
  assert.ok(
    /does not create a policy/i.test(screenSrc),
    'the screen must say that submitting does not create a policy or a premium quote'
  );
});
