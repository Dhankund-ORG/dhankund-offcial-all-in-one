import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
const schemaSrc = readFileSync(join(root, 'schema.sql'), 'utf8');
const crmApiSrc = readFileSync(join(root, 'dhankund_crm/lib/api_service.dart'), 'utf8');
const pageSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/broadcast_page.dart'), 'utf8');

const routeStart = workerSrc.indexOf("app.post('/api/v1/broadcasts'");
const routeBlock = workerSrc.slice(routeStart, workerSrc.indexOf("app.post('/api/v1/push'", routeStart));

test('a broadcast actually sends the emails through the configured provider', () => {
  assert.ok(routeStart > 0, 'the broadcast route must exist');
  assert.ok(routeBlock.includes('sendEmail(c.env'), 'the route must call the shared email helper');
  assert.ok(routeBlock.includes('broadcastEmailHtml'), 'emails need an HTML body');
  assert.ok(routeBlock.includes('text: mailBody'), 'emails need a text body');
  assert.equal(routeBlock.includes('Broadcast recorded'), false);
});

test('recipients are real users from the selected audiences', () => {
  assert.ok(routeBlock.includes('broadcastRoles'), 'audience labels must map to user roles');
  assert.ok(routeBlock.includes("FROM users WHERE lower(role) IN"), 'recipients must come from users');
  assert.ok(routeBlock.includes('BROADCAST_EMAIL_RE'), 'invalid addresses must be skipped');
  assert.ok(routeBlock.includes('BROADCAST_EMAIL_CAP'), 'a per-request cap must exist');
  assert.ok(routeBlock.includes('email_skipped'), 'skipped recipients must be reported');
  assert.ok(routeBlock.includes('\\{\\{\\s*name'), 'the {{name}} placeholder must be supported');
});

test('push broadcasts respect the selected audiences', () => {
  assert.ok(routeBlock.includes('JOIN users u ON t.user_id = u.id'), 'push tokens must be filtered by audience');
  assert.equal(routeBlock.includes("SELECT token FROM fcm_tokens'"), false, 'push must not go to every token');
});

test('history records what was actually delivered', () => {
  for (const col of ['email_sent', 'email_failed', 'email_skipped', 'push_sent']) {
    assert.ok(schemaSrc.includes(col), `schema.sql must define ${col}`);
    assert.ok(workerSrc.includes(`ADD COLUMN ${col}`) || workerSrc.includes(`${col} INTEGER NOT NULL DEFAULT 0`), `existing databases must get ${col}`);
    assert.ok(routeBlock.includes(col + ':'), `the route must store ${col}`);
  }
  assert.ok(workerSrc.includes('ensureBroadcastSchema'), 'the schema must be upgraded before writing');
});

test('the CRM composer reports real delivery instead of "recorded"', () => {
  assert.equal(pageSrc.includes('Broadcast recorded'), false, 'the old no-op message must be gone');
  assert.ok(pageSrc.includes('Email sent to'), 'the result snackbar must show what was sent');
  assert.ok(pageSrc.includes('email_failed'), 'failures must be surfaced');
  assert.ok(pageSrc.includes('email_skipped'), 'skipped recipients must be surfaced');
  assert.ok(pageSrc.includes('EMAIL PREVIEW'), 'the preview must describe an email');
  assert.equal(pageSrc.includes('WHATSAPP PREVIEW'), false, 'this page does not send WhatsApp');
  assert.equal(pageSrc.includes('via WhatsApp and Email'), false, 'the copy must not promise WhatsApp delivery');
  assert.ok(crmApiSrc.includes('Future<Map<String, dynamic>> createBroadcast'), 'the client must read the delivery result');
  assert.equal(crmApiSrc.includes('recipient_count'), false, 'the client must not dictate the recipient count');
});
