import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import {
  makeDirectKey,
  isValidChatMessageType,
  isValidChatAttachmentUrl,
  previewTextForMessage,
  toggleReaction,
  CrmChatRoom,
} from '../worker/crm_chat.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const schemaSql = readFileSync(join(root, 'schema.sql'), 'utf8');
const wranglerToml = readFileSync(join(root, 'wrangler.toml'), 'utf8');
const crmChatSrc = readFileSync(join(root, 'worker/crm_chat.js'), 'utf8');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');

test('internal office chat tables, indexes, and Durable Object bindings are declared cleanly', () => {
  for (const table of ['crm_chat_rooms', 'crm_chat_members', 'crm_chat_messages']) {
    assert.ok(schemaSql.includes('CREATE TABLE IF NOT EXISTS ' + table), 'schema.sql missing ' + table);
    assert.ok(crmChatSrc.includes('CREATE TABLE IF NOT EXISTS ' + table), 'ensureCrmChatSchema missing ' + table);
  }
  for (const idx of [
    'idx_crm_chat_rooms_updated',
    'idx_crm_chat_members_user',
    'idx_crm_chat_messages_room',
  ]) {
    assert.ok(schemaSql.includes(idx), 'schema.sql missing ' + idx);
    assert.ok(crmChatSrc.includes(idx), 'ensureCrmChatSchema missing ' + idx);
  }
  assert.ok(schemaSql.includes('is_active INTEGER NOT NULL DEFAULT 1'));
  assert.ok(wranglerToml.includes('name = "CRM_CHAT_ROOM"'));
  assert.ok(wranglerToml.includes('class_name = "CrmChatRoom"'));
  assert.ok(wranglerToml.includes('new_sqlite_classes = ["CrmChatRoom"]'));
  assert.ok(workerSrc.includes('export { WhatsappBroadcastSender, CrmChatRoom }'));
});

test('makeDirectKey produces symmetric deterministic room keys', () => {
  assert.equal(makeDirectKey('u_b', 'u_a'), 'direct:u_a:u_b');
  assert.equal(makeDirectKey('u_a', 'u_b'), 'direct:u_a:u_b');
});

test('isValidChatAttachmentUrl strictly requires private crm_chat/ R2 downloads', () => {
  assert.equal(isValidChatAttachmentUrl('/api/v1/download/crm_chat%2Froom1%2Ffile.pdf'), true);
  assert.equal(isValidChatAttachmentUrl('/api/v1/download/blog%2Fpublic.png'), false);
  assert.equal(isValidChatAttachmentUrl('/api/v1/download/crm_chat%2F..%2Fsecret.pdf'), false);
  assert.equal(isValidChatAttachmentUrl('https://evil.example/file.pdf'), false);
  assert.equal(isValidChatAttachmentUrl(''), false);
});

test('isValidChatMessageType and previewTextForMessage handle all message kinds', () => {
  assert.equal(isValidChatMessageType('text'), true);
  assert.equal(isValidChatMessageType('image'), true);
  assert.equal(isValidChatMessageType('document'), true);
  assert.equal(isValidChatMessageType('audio'), true);
  assert.equal(isValidChatMessageType('script'), false);

  assert.equal(previewTextForMessage({ type: 'text', body: 'Hello team' }), 'Hello team');
  assert.equal(previewTextForMessage({ type: 'image', body: '' }), 'Photo');
  assert.equal(previewTextForMessage({ type: 'audio', attachment_name: 'call.mp3' }), 'Audio: call.mp3');
  assert.equal(previewTextForMessage({ type: 'document', attachment_name: 'policy.pdf' }), 'Document: policy.pdf');
  assert.equal(previewTextForMessage({ type: 'text', body: 'Secret', deleted_at: '2026-12-07T00:00:00Z' }), 'This message was deleted');
});

test('toggleReaction adds and removes reactions per user without duplicates', () => {
  let r = {};
  r = toggleReaction(r, '👍', 'u1');
  assert.deepEqual(r, { '👍': ['u1'] });
  r = toggleReaction(r, '👍', 'u2');
  assert.deepEqual(r, { '👍': ['u1', 'u2'] });
  r = toggleReaction(r, '👍', 'u1');
  assert.deepEqual(r, { '👍': ['u2'] });
  r = toggleReaction(r, '👍', 'u2');
  assert.deepEqual(r, {});
});

test('office chat routes enforce active staff auth, membership isolation, and super-admin staff management', () => {
  assert.ok(workerSrc.includes('registerCrmChatRoutes(app,'));
  assert.ok(crmChatSrc.includes('requireActiveStaff'));
  assert.ok(crmChatSrc.includes('requireSuperAdmin'));
  assert.ok(crmChatSrc.includes('requireRoomMembership'));
  // Completely isolated from external Meta WhatsApp tables
  assert.equal(crmChatSrc.includes('wa_messages'), false);
  assert.equal(crmChatSrc.includes('wa_contacts'), false);
  // Deactivated accounts are blocked at login, /me, and /refresh
  assert.ok(workerSrc.includes('Account is deactivated'));
});

test('CrmChatRoom Durable Object broadcasts events only to targeted user sockets', async () => {
  const sent = { u1: [], u2: [] };
  const fakeState = {
    getWebSockets(tag) {
      if (tag === 'user:u1') return [{ send: (m) => sent.u1.push(m) }];
      if (tag === 'user:u2') return [{ send: (m) => sent.u2.push(m) }];
      return [];
    },
  };
  const room = new CrmChatRoom(fakeState, {});
  const res = await room.fetch(new Request('https://crm-chat.internal/broadcast', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ userIds: ['u1'], event: { type: 'message_created', room_id: 'dm_1' } }),
  }));
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.delivered, 1);
  assert.equal(sent.u1.length, 1);
  assert.equal(sent.u2.length, 0);
});
