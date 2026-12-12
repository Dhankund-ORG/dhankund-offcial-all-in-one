// CRM Internal Office Chat (WhatsApp-style, strictly CRM admin/staff only)
// + Admin-only CRM Staff Account Management + Durable Object real-time hub.
//
// Security guarantees:
//   - Completely isolated from external WhatsApp Cloud API (wa_* tables).
//   - Only active `admin` and `staff` users can access any route or WebSocket.
//   - Strict room membership checks on every read/write/react/delete/read-receipt.
//   - Short-lived single-purpose WS ticket (60s) so session JWT never appears in URLs.

import { all, first, run, insertRow, updateRow, safeJson, nowIso, randomId } from './db.js';
import { hashPassword, signSession, verifySession } from './auth.js';
import { isSafeFileKey, normalizeFileKey } from './files.js';

export const CHAT_MESSAGE_TYPES = ['text', 'image', 'document', 'audio', 'system'];
export const MAX_MESSAGE_LENGTH = 4000;
export const MAX_GROUP_NAME_LENGTH = 100;
export const MAX_GROUP_MEMBERS = 100;

let crmChatSchemaEnsured = false;

export async function ensureCrmChatSchema(env) {
  if (crmChatSchemaEnsured || !env || !env.DB) return;
  try {
    await run(env, `CREATE TABLE IF NOT EXISTS crm_chat_rooms (
      id TEXT PRIMARY KEY,
      type TEXT NOT NULL DEFAULT 'direct',
      name TEXT,
      description TEXT,
      avatar_url TEXT,
      direct_key TEXT UNIQUE,
      created_by TEXT,
      last_message_text TEXT,
      last_message_at TEXT,
      last_message_by TEXT,
      created_at TEXT,
      updated_at TEXT
    )`);
    await run(env, `CREATE TABLE IF NOT EXISTS crm_chat_members (
      room_id TEXT NOT NULL,
      user_id TEXT NOT NULL,
      role TEXT NOT NULL DEFAULT 'member',
      joined_at TEXT,
      last_read_at TEXT,
      muted INTEGER NOT NULL DEFAULT 0,
      PRIMARY KEY (room_id, user_id)
    )`);
    await run(env, `CREATE TABLE IF NOT EXISTS crm_chat_messages (
      id TEXT PRIMARY KEY,
      room_id TEXT NOT NULL,
      sender_id TEXT NOT NULL,
      sender_name TEXT,
      type TEXT NOT NULL DEFAULT 'text',
      body TEXT,
      attachment_url TEXT,
      attachment_name TEXT,
      attachment_mime TEXT,
      attachment_size INTEGER,
      reply_to_id TEXT,
      reactions_json TEXT,
      deleted_at TEXT,
      created_at TEXT
    )`);
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_crm_chat_rooms_updated ON crm_chat_rooms (last_message_at)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_crm_chat_members_user ON crm_chat_members (user_id, room_id)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_crm_chat_messages_room ON crm_chat_messages (room_id, created_at)');
    crmChatSchemaEnsured = true;
  } catch (err) {
    console.error('ensureCrmChatSchema warning:', err && err.message);
  }
}

export function resetCrmChatSchemaCache() {
  crmChatSchemaEnsured = false;
}

export function makeDirectKey(userIdA, userIdB) {
  const pair = [String(userIdA || '').trim(), String(userIdB || '').trim()].sort();
  return 'direct:' + pair[0] + ':' + pair[1];
}

export function isValidChatMessageType(type) {
  return CHAT_MESSAGE_TYPES.includes(String(type || '').toLowerCase());
}

export function isValidChatAttachmentUrl(rawUrl) {
  const u = String(rawUrl == null ? '' : rawUrl).trim();
  if (!u || u.length > 1024) return false;
  if (u.startsWith('/api/v1/download/')) {
    const encoded = u.slice('/api/v1/download/'.length).split('?')[0];
    try {
      const decoded = normalizeFileKey(decodeURIComponent(encoded));
      return isSafeFileKey(decoded) && decoded.startsWith('crm_chat/');
    } catch (_) {
      const normalized = normalizeFileKey(encoded);
      return isSafeFileKey(normalized) && normalized.startsWith('crm_chat/');
    }
  }
  return false;
}

export function previewTextForMessage(msg) {
  const type = String((msg && msg.type) || 'text').toLowerCase();
  const body = String((msg && msg.body) || '').trim();
  const name = String((msg && msg.attachment_name) || '').trim();
  if (msg && msg.deleted_at) return 'This message was deleted';
  if (type === 'image') return body ? ('Photo: ' + body.slice(0, 80)) : 'Photo';
  if (type === 'audio') return name ? ('Audio: ' + name.slice(0, 80)) : 'Audio / Call Recording';
  if (type === 'document') return name ? ('Document: ' + name.slice(0, 80)) : 'Document';
  if (type === 'system') return body.slice(0, 120);
  return body.slice(0, 120);
}

export function toggleReaction(currentReactions, emoji, userId) {
  const map = Object.assign({}, (currentReactions && typeof currentReactions === 'object') ? currentReactions : {});
  const key = String(emoji || '').trim().slice(0, 16);
  const uid = String(userId || '').trim();
  if (!key || !uid) return map;
  const list = Array.isArray(map[key]) ? map[key].map(String) : [];
  const idx = list.indexOf(uid);
  if (idx >= 0) {
    list.splice(idx, 1);
    if (list.length === 0) delete map[key];
    else map[key] = list;
  } else {
    list.push(uid);
    map[key] = list;
  }
  return map;
}

function isUserActiveRow(row) {
  if (!row) return false;
  if (row.is_active === 0 || row.is_active === false || row.is_active === '0') return false;
  return true;
}

function isSuperAdminRole(role) {
  return String(role || '').trim().toLowerCase() === 'admin';
}

function formatMessageRow(row, replyLookup) {
  const deleted = !!row.deleted_at;
  const reply = (row.reply_to_id && replyLookup && replyLookup.get(row.reply_to_id)) || null;
  return {
    id: row.id,
    room_id: row.room_id,
    sender_id: row.sender_id,
    sender_name: row.sender_name || 'Office Staff',
    type: deleted ? 'text' : (row.type || 'text'),
    body: deleted ? 'This message was deleted' : (row.body || ''),
    attachment_url: deleted ? null : (row.attachment_url || null),
    attachment_name: deleted ? null : (row.attachment_name || null),
    attachment_mime: deleted ? null : (row.attachment_mime || null),
    attachment_size: deleted ? null : (row.attachment_size || null),
    reply_to_id: row.reply_to_id || null,
    reply_to: reply ? {
      id: reply.id,
      sender_name: reply.sender_name || 'Office Staff',
      type: reply.deleted_at ? 'text' : (reply.type || 'text'),
      preview: previewTextForMessage(reply),
    } : null,
    reactions: deleted ? {} : safeJson(row.reactions_json, {}),
    deleted: deleted,
    deleted_at: row.deleted_at || null,
    created_at: row.created_at || null,
  };
}

async function broadcastToUsers(env, userIds, event) {
  if (!env || !env.CRM_CHAT_ROOM || !Array.isArray(userIds) || !userIds.length) return;
  try {
    const id = env.CRM_CHAT_ROOM.idFromName('office-chat-hub');
    const stub = env.CRM_CHAT_ROOM.get(id);
    await stub.fetch('https://crm-chat.internal/broadcast', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ userIds: userIds, event: event }),
    });
  } catch (err) {
    console.error('crm_chat broadcast warning:', err && err.message);
  }
}

async function disconnectUserSockets(env, userId) {
  if (!env || !env.CRM_CHAT_ROOM || !userId) return;
  try {
    const id = env.CRM_CHAT_ROOM.idFromName('office-chat-hub');
    const stub = env.CRM_CHAT_ROOM.get(id);
    await stub.fetch('https://crm-chat.internal/disconnect', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ userId: String(userId) }),
    });
  } catch (err) {
    console.error('crm_chat disconnect warning:', err && err.message);
  }
}

async function getRoomMemberIds(env, roomId) {
  const rows = await all(env, 'SELECT user_id FROM crm_chat_members WHERE room_id = ?', [roomId]);
  return rows.map(function (r) { return String(r.user_id); });
}

async function requireRoomMembership(env, roomId, userId) {
  const member = await first(
    env,
    'SELECT * FROM crm_chat_members WHERE room_id = ? AND user_id = ?',
    [roomId, userId]
  );
  if (!member) return null;
  const room = await first(env, 'SELECT * FROM crm_chat_rooms WHERE id = ?', [roomId]);
  if (!room) return null;
  return { room: room, member: member };
}

export function registerCrmChatRoutes(app, deps) {
  const { requireAdmin, readJson, ensureUserSchema } = deps;

  // Guard: verify the caller is STILL an active admin/staff row in D1.
  // Protects confidential office chat immediately if an employee is deactivated.
  async function requireActiveStaff(c, next) {
    await ensureUserSchema(c.env);
    const me = c.get('user');
    const row = await first(c.env, 'SELECT id, name, email, role, is_active FROM users WHERE id = ?', [me.sub]);
    if (!row || !isUserActiveRow(row)) {
      return c.json({ error: 'Account is inactive or not authorized' }, 403);
    }
    const role = String(row.role || '').toLowerCase();
    if (role !== 'admin' && role !== 'staff') {
      return c.json({ error: 'CRM staff access required' }, 403);
    }
    c.set('staffUser', row);
    await next();
  }

  async function requireSuperAdmin(c, next) {
    const staff = c.get('staffUser');
    if (!staff || !isSuperAdminRole(staff.role)) {
      return c.json({ error: 'Only main CRM Administrators can manage office staff accounts' }, 403);
    }
    await next();
  }

  // ==================== CRM STAFF MANAGEMENT (ADMIN ONLY) ====================

  app.get('/api/v1/crm-staff', requireAdmin, requireActiveStaff, requireSuperAdmin, async function (c) {
    const rows = await all(
      c.env,
      "SELECT id, email, name, mobile, role, designation, is_active, created_at, updated_at FROM users WHERE lower(role) IN ('admin', 'staff') ORDER BY created_at ASC"
    );
    return c.json(rows.map(function (r) {
      const roleLower = (r.role || 'staff').toLowerCase();
      return {
        id: r.id,
        email: r.email || '',
        name: r.name || '',
        mobile: r.mobile || '',
        role: roleLower,
        designation: (r.designation && String(r.designation).trim()) || (roleLower === 'admin' ? 'Administrator' : 'Relationship Executive'),
        is_active: isUserActiveRow(r),
        created_at: r.created_at || null,
        updated_at: r.updated_at || null,
      };
    }));
  });

  app.post('/api/v1/crm-staff', requireAdmin, requireActiveStaff, requireSuperAdmin, async function (c) {
    const b = await readJson(c);
    const name = String(b.name || '').trim().slice(0, 120);
    const email = String(b.email || '').trim().toLowerCase();
    const mobile = String(b.mobile || '').trim().slice(0, 32);
    const password = String(b.password || '');
    const roleRaw = String(b.role || 'staff').trim().toLowerCase();
    const role = roleRaw === 'admin' ? 'admin' : 'staff';

    if (!name) return c.json({ error: 'Employee name is required' }, 400);
    if (!email || !email.includes('@')) return c.json({ error: 'Valid email is required' }, 400);
    if (password.length < 6) return c.json({ error: 'Password must be at least 6 characters' }, 400);

    const existing = await first(c.env, 'SELECT id FROM users WHERE lower(email) = lower(?)', [email]);
    if (existing) return c.json({ error: 'An account with this email already exists' }, 409);

    const now = nowIso();
    const id = 'staff_' + randomId();
    const hash = await hashPassword(password);
    await insertRow(c.env, 'users', {
      id: id,
      email: email,
      password_hash: hash,
      role: role,
      name: name,
      mobile: mobile || null,
      kyc_completed: 1,
      bank_details_completed: 1,
      profile_completed: 1,
      is_active: 1,
      data: JSON.stringify({ uid: id, role: role, name: name, passwordSetByUser: true, createdViaCrmStaff: true }),
      created_at: now,
      updated_at: now,
    });

    return c.json({
      success: true,
      employee: {
        id: id,
        email: email,
        name: name,
        mobile: mobile,
        role: role,
        is_active: true,
        created_at: now,
      },
    }, 201);
  });

  app.patch('/api/v1/crm-staff/:id', requireAdmin, requireActiveStaff, requireSuperAdmin, async function (c) {
    const targetId = c.req.param('id');
    const me = c.get('staffUser');
    const target = await first(c.env, "SELECT * FROM users WHERE id = ? AND lower(role) IN ('admin', 'staff')", [targetId]);
    if (!target) return c.json({ error: 'Employee not found' }, 404);

    const b = await readJson(c);
    const patch = { updated_at: nowIso() };
    if (b.name !== undefined) {
      const name = String(b.name || '').trim().slice(0, 120);
      if (!name) return c.json({ error: 'Name cannot be empty' }, 400);
      patch.name = name;
    }
    if (b.mobile !== undefined) {
      patch.mobile = String(b.mobile || '').trim().slice(0, 32) || null;
    }
    if (b.designation !== undefined) {
      patch.designation = String(b.designation || '').trim().slice(0, 120) || null;
    }
    if (b.role !== undefined) {
      const newRole = String(b.role || '').trim().toLowerCase() === 'admin' ? 'admin' : 'staff';
      if (String(targetId) === String(me.id) && newRole !== 'admin') {
        return c.json({ error: 'You cannot demote your own admin account' }, 400);
      }
      patch.role = newRole;
    }
    if (b.is_active !== undefined) {
      const active = !!b.is_active;
      if (String(targetId) === String(me.id) && !active) {
        return c.json({ error: 'You cannot deactivate your own account' }, 400);
      }
      patch.is_active = active ? 1 : 0;
    }
    if (b.password !== undefined && String(b.password).length > 0) {
      const pwd = String(b.password);
      if (pwd.length < 6) return c.json({ error: 'Password must be at least 6 characters' }, 400);
      patch.password_hash = await hashPassword(pwd);
    }

    await updateRow(c.env, 'users', 'id', targetId, patch);
    if (patch.is_active === 0) {
      await disconnectUserSockets(c.env, targetId);
    }
    const fresh = await first(c.env, 'SELECT id, email, name, mobile, role, designation, is_active, created_at, updated_at FROM users WHERE id = ?', [targetId]);
    const freshRole = (fresh.role || 'staff').toLowerCase();
    return c.json({
      success: true,
      employee: {
        id: fresh.id,
        email: fresh.email || '',
        name: fresh.name || '',
        mobile: fresh.mobile || '',
        role: freshRole,
        designation: (fresh.designation && String(fresh.designation).trim()) || (freshRole === 'admin' ? 'Administrator' : 'Relationship Executive'),
        is_active: isUserActiveRow(fresh),
        created_at: fresh.created_at || null,
        updated_at: fresh.updated_at || null,
      },
    });
  });

  // ==================== OFFICE CHAT DIRECTORY & WEBSOCKET ====================

  app.get('/api/v1/crm-chat/employees', requireAdmin, requireActiveStaff, async function (c) {
    await ensureCrmChatSchema(c.env);
    const rows = await all(
      c.env,
      "SELECT id, name, email, mobile, role, profile_picture_url, is_active FROM users WHERE lower(role) IN ('admin', 'staff') ORDER BY name ASC"
    );
    const active = rows.filter(isUserActiveRow).map(function (r) {
      return {
        id: r.id,
        name: r.name || r.email || 'Office Staff',
        email: r.email || '',
        mobile: r.mobile || '',
        role: (r.role || 'staff').toLowerCase(),
        profile_picture_url: r.profile_picture_url || null,
      };
    });
    return c.json(active);
  });

  app.post('/api/v1/crm-chat/ws-ticket', requireAdmin, requireActiveStaff, async function (c) {
    const me = c.get('staffUser');
    const exp = Math.floor(Date.now() / 1000) + 60;
    const ticket = await signSession(
      { sub: me.id, role: me.role, name: me.name || me.email, purpose: 'crm_chat_ws', exp: exp },
      c.env.SESSION_SECRET || ''
    );
    return c.json({ ticket: ticket, expiresIn: 60 });
  });

  app.get('/api/v1/crm-chat/ws', async function (c) {
    if ((c.req.header('Upgrade') || '').toLowerCase() !== 'websocket') {
      return c.json({ error: 'Expected WebSocket upgrade' }, 426);
    }
    const ticket = (c.req.query('ticket') || '').trim();
    if (!ticket) return c.json({ error: 'Missing ticket' }, 401);
    const payload = await verifySession(ticket, c.env.SESSION_SECRET || '');
    if (!payload || payload.purpose !== 'crm_chat_ws' || !payload.sub) {
      return c.json({ error: 'Invalid or expired ticket' }, 401);
    }
    await ensureUserSchema(c.env);
    const userRow = await first(c.env, 'SELECT id, name, role, is_active FROM users WHERE id = ?', [payload.sub]);
    const role = String((userRow && userRow.role) || '').toLowerCase();
    if (!userRow || !isUserActiveRow(userRow) || (role !== 'admin' && role !== 'staff')) {
      return c.json({ error: 'Forbidden' }, 403);
    }
    if (!c.env || !c.env.CRM_CHAT_ROOM) {
      return c.json({ error: 'Real-time chat service unavailable' }, 503);
    }
    const id = c.env.CRM_CHAT_ROOM.idFromName('office-chat-hub');
    const stub = c.env.CRM_CHAT_ROOM.get(id);
    const headers = new Headers(c.req.raw.headers);
    headers.set('X-Chat-User-Id', String(userRow.id));
    headers.set('X-Chat-User-Name', String(userRow.name || 'Office Staff'));
    return stub.fetch(new Request('https://crm-chat.internal/ws', { headers: headers }));
  });

  // ==================== ROOMS (DIRECT & GROUP) ====================

  app.get('/api/v1/crm-chat/rooms', requireAdmin, requireActiveStaff, async function (c) {
    await ensureCrmChatSchema(c.env);
    const me = c.get('staffUser');
    const myMemberships = await all(
      c.env,
      'SELECT * FROM crm_chat_members WHERE user_id = ?',
      [me.id]
    );
    if (!myMemberships.length) return c.json([]);

    const roomIds = myMemberships.map(function (m) { return m.room_id; });
    const placeholders = roomIds.map(function () { return '?'; }).join(',');
    const [rooms, allMembers, usersRows] = await Promise.all([
      all(c.env, 'SELECT * FROM crm_chat_rooms WHERE id IN (' + placeholders + ') ORDER BY COALESCE(last_message_at, updated_at, created_at) DESC', roomIds),
      all(c.env, 'SELECT * FROM crm_chat_members WHERE room_id IN (' + placeholders + ')', roomIds),
      all(c.env, "SELECT id, name, email, role, profile_picture_url, is_active FROM users WHERE lower(role) IN ('admin', 'staff')"),
    ]);

    const usersById = new Map();
    for (const u of usersRows) usersById.set(String(u.id), u);
    const myMembershipByRoom = new Map();
    for (const m of myMemberships) myMembershipByRoom.set(m.room_id, m);
    const membersByRoom = new Map();
    for (const m of allMembers) {
      if (!membersByRoom.has(m.room_id)) membersByRoom.set(m.room_id, []);
      membersByRoom.get(m.room_id).push(m);
    }

    const out = [];
    for (const room of rooms) {
      const members = membersByRoom.get(room.id) || [];
      const mine = myMembershipByRoom.get(room.id);
      const lastReadAt = (mine && mine.last_read_at) || '';
      const unreadRow = lastReadAt
        ? await first(
            c.env,
            'SELECT COUNT(*) AS cnt FROM crm_chat_messages WHERE room_id = ? AND sender_id != ? AND deleted_at IS NULL AND created_at > ?',
            [room.id, me.id, lastReadAt]
          )
        : await first(
            c.env,
            'SELECT COUNT(*) AS cnt FROM crm_chat_messages WHERE room_id = ? AND sender_id != ? AND deleted_at IS NULL',
            [room.id, me.id]
          );
      const unreadCount = Number((unreadRow && (unreadRow.cnt != null ? unreadRow.cnt : unreadRow['COUNT(*)'])) || 0);

      let displayName = room.name || 'Office Group';
      let peer = null;
      if (room.type === 'direct') {
        const other = members.find(function (m) { return String(m.user_id) !== String(me.id); }) || mine;
        const otherUser = other ? usersById.get(String(other.user_id)) : null;
        if (otherUser) {
          displayName = otherUser.name || otherUser.email || 'Office Staff';
          peer = {
            id: otherUser.id,
            name: displayName,
            email: otherUser.email || '',
            role: (otherUser.role || 'staff').toLowerCase(),
            profile_picture_url: otherUser.profile_picture_url || null,
            is_active: isUserActiveRow(otherUser),
          };
        }
      }

      out.push({
        id: room.id,
        type: room.type,
        name: displayName,
        description: room.description || '',
        avatar_url: room.avatar_url || null,
        created_by: room.created_by || null,
        my_role: (mine && mine.role) || 'member',
        member_count: members.length,
        peer: peer,
        unread_count: unreadCount,
        last_message_text: room.last_message_text || '',
        last_message_at: room.last_message_at || room.updated_at || room.created_at || null,
        last_message_by: room.last_message_by || null,
        created_at: room.created_at || null,
      });
    }
    return c.json(out);
  });

  app.post('/api/v1/crm-chat/rooms/direct', requireAdmin, requireActiveStaff, async function (c) {
    await ensureCrmChatSchema(c.env);
    const me = c.get('staffUser');
    const b = await readJson(c);
    const targetUserId = String(b.user_id || '').trim();
    if (!targetUserId) return c.json({ error: 'user_id is required' }, 400);
    if (targetUserId === String(me.id)) return c.json({ error: 'Cannot create a direct chat with yourself' }, 400);

    const target = await first(
      c.env,
      "SELECT id, name, email, role, is_active FROM users WHERE id = ? AND lower(role) IN ('admin', 'staff')",
      [targetUserId]
    );
    if (!target || !isUserActiveRow(target)) {
      return c.json({ error: 'Target employee not found or inactive' }, 404);
    }

    const directKey = makeDirectKey(me.id, target.id);
    let room = await first(c.env, 'SELECT * FROM crm_chat_rooms WHERE direct_key = ?', [directKey]);
    const now = nowIso();
    if (!room) {
      const roomId = 'dm_' + randomId();
      await insertRow(c.env, 'crm_chat_rooms', {
        id: roomId,
        type: 'direct',
        name: null,
        description: null,
        avatar_url: null,
        direct_key: directKey,
        created_by: me.id,
        last_message_text: '',
        last_message_at: now,
        last_message_by: null,
        created_at: now,
        updated_at: now,
      });
      await insertRow(c.env, 'crm_chat_members', {
        room_id: roomId, user_id: me.id, role: 'member', joined_at: now, last_read_at: now, muted: 0,
      });
      await insertRow(c.env, 'crm_chat_members', {
        room_id: roomId, user_id: target.id, role: 'member', joined_at: now, last_read_at: null, muted: 0,
      });
      room = await first(c.env, 'SELECT * FROM crm_chat_rooms WHERE id = ?', [roomId]);
      await broadcastToUsers(c.env, [me.id, target.id], { type: 'room_created', room_id: roomId });
    }
    return c.json({
      success: true,
      room: {
        id: room.id,
        type: 'direct',
        name: target.name || target.email || 'Office Staff',
        peer: {
          id: target.id,
          name: target.name || target.email || 'Office Staff',
          email: target.email || '',
          role: (target.role || 'staff').toLowerCase(),
        },
      },
    });
  });

  app.post('/api/v1/crm-chat/rooms/group', requireAdmin, requireActiveStaff, async function (c) {
    await ensureCrmChatSchema(c.env);
    const me = c.get('staffUser');
    const b = await readJson(c);
    const name = String(b.name || '').trim().slice(0, MAX_GROUP_NAME_LENGTH);
    const description = String(b.description || '').trim().slice(0, 500);
    if (!name) return c.json({ error: 'Group name is required' }, 400);

    const rawMembers = Array.isArray(b.member_ids) ? b.member_ids : [];
    const uniqueIds = new Set([String(me.id)]);
    for (const id of rawMembers) {
      const s = String(id || '').trim();
      if (s) uniqueIds.add(s);
    }
    if (uniqueIds.size > MAX_GROUP_MEMBERS) {
      return c.json({ error: 'Group exceeds maximum member limit' }, 400);
    }

    const idsList = Array.from(uniqueIds);
    const placeholders = idsList.map(function () { return '?'; }).join(',');
    const validUsers = await all(
      c.env,
      "SELECT id, name, is_active FROM users WHERE id IN (" + placeholders + ") AND lower(role) IN ('admin', 'staff')",
      idsList
    );
    const activeIds = validUsers.filter(isUserActiveRow).map(function (u) { return String(u.id); });
    if (!activeIds.includes(String(me.id))) activeIds.push(String(me.id));

    const now = nowIso();
    const roomId = 'grp_' + randomId();
    const creatorName = me.name || me.email || 'Admin';
    const sysText = creatorName + ' created group "' + name + '"';

    await insertRow(c.env, 'crm_chat_rooms', {
      id: roomId,
      type: 'group',
      name: name,
      description: description || null,
      avatar_url: null,
      direct_key: null,
      created_by: me.id,
      last_message_text: sysText,
      last_message_at: now,
      last_message_by: creatorName,
      created_at: now,
      updated_at: now,
    });

    for (const uid of activeIds) {
      await insertRow(c.env, 'crm_chat_members', {
        room_id: roomId,
        user_id: uid,
        role: uid === String(me.id) ? 'admin' : 'member',
        joined_at: now,
        last_read_at: uid === String(me.id) ? now : null,
        muted: 0,
      });
    }

    await insertRow(c.env, 'crm_chat_messages', {
      id: randomId(),
      room_id: roomId,
      sender_id: me.id,
      sender_name: creatorName,
      type: 'system',
      body: sysText,
      attachment_url: null,
      attachment_name: null,
      attachment_mime: null,
      attachment_size: null,
      reply_to_id: null,
      reactions_json: '{}',
      deleted_at: null,
      created_at: now,
    });

    await broadcastToUsers(c.env, activeIds, { type: 'room_created', room_id: roomId });
    return c.json({
      success: true,
      room: {
        id: roomId,
        type: 'group',
        name: name,
        description: description,
        member_count: activeIds.length,
        created_at: now,
      },
    }, 201);
  });

  app.get('/api/v1/crm-chat/rooms/:roomId', requireAdmin, requireActiveStaff, async function (c) {
    await ensureCrmChatSchema(c.env);
    const me = c.get('staffUser');
    const roomId = c.req.param('roomId');
    const access = await requireRoomMembership(c.env, roomId, me.id);
    if (!access) return c.json({ error: 'Chat room not found or access denied' }, 404);

    const memberRows = await all(c.env, 'SELECT * FROM crm_chat_members WHERE room_id = ? ORDER BY joined_at ASC', [roomId]);
    const userIds = memberRows.map(function (m) { return m.user_id; });
    const usersRows = userIds.length
      ? await all(c.env, 'SELECT id, name, email, role, profile_picture_url, is_active FROM users WHERE id IN (' + userIds.map(function () { return '?'; }).join(',') + ')', userIds)
      : [];
    const usersById = new Map();
    for (const u of usersRows) usersById.set(String(u.id), u);

    const members = memberRows.map(function (m) {
      const u = usersById.get(String(m.user_id)) || {};
      return {
        user_id: m.user_id,
        name: u.name || u.email || 'Office Staff',
        email: u.email || '',
        staff_role: (u.role || 'staff').toLowerCase(),
        group_role: m.role || 'member',
        is_active: isUserActiveRow(u),
        joined_at: m.joined_at || null,
        last_read_at: m.last_read_at || null,
      };
    });

    return c.json({
      id: access.room.id,
      type: access.room.type,
      name: access.room.name || '',
      description: access.room.description || '',
      created_by: access.room.created_by || null,
      my_role: access.member.role || 'member',
      members: members,
      created_at: access.room.created_at || null,
    });
  });

  app.patch('/api/v1/crm-chat/rooms/:roomId', requireAdmin, requireActiveStaff, async function (c) {
    await ensureCrmChatSchema(c.env);
    const me = c.get('staffUser');
    const roomId = c.req.param('roomId');
    const access = await requireRoomMembership(c.env, roomId, me.id);
    if (!access) return c.json({ error: 'Chat room not found or access denied' }, 404);
    if (access.room.type !== 'group') return c.json({ error: 'Only group rooms can be edited' }, 400);
    if (access.member.role !== 'admin' && !isSuperAdminRole(me.role)) {
      return c.json({ error: 'Only group admins can update group details' }, 403);
    }

    const b = await readJson(c);
    const patch = { updated_at: nowIso() };
    if (b.name !== undefined) {
      const name = String(b.name || '').trim().slice(0, MAX_GROUP_NAME_LENGTH);
      if (!name) return c.json({ error: 'Group name cannot be empty' }, 400);
      patch.name = name;
    }
    if (b.description !== undefined) {
      patch.description = String(b.description || '').trim().slice(0, 500) || null;
    }
    await updateRow(c.env, 'crm_chat_rooms', 'id', roomId, patch);
    const memberIds = await getRoomMemberIds(c.env, roomId);
    await broadcastToUsers(c.env, memberIds, { type: 'room_updated', room_id: roomId });
    return c.json({ success: true });
  });

  app.post('/api/v1/crm-chat/rooms/:roomId/members', requireAdmin, requireActiveStaff, async function (c) {
    await ensureCrmChatSchema(c.env);
    const me = c.get('staffUser');
    const roomId = c.req.param('roomId');
    const access = await requireRoomMembership(c.env, roomId, me.id);
    if (!access) return c.json({ error: 'Chat room not found or access denied' }, 404);
    if (access.room.type !== 'group') return c.json({ error: 'Members can only be added to groups' }, 400);
    if (access.member.role !== 'admin' && !isSuperAdminRole(me.role)) {
      return c.json({ error: 'Only group admins can add members' }, 403);
    }

    const b = await readJson(c);
    const incoming = Array.isArray(b.member_ids) ? b.member_ids : (b.user_id ? [b.user_id] : []);
    if (!incoming.length) return c.json({ error: 'member_ids is required' }, 400);

    const existingIds = new Set(await getRoomMemberIds(c.env, roomId));
    const addedNames = [];
    const now = nowIso();

    for (const rawId of incoming) {
      const uid = String(rawId || '').trim();
      if (!uid || existingIds.has(uid)) continue;
      if (existingIds.size >= MAX_GROUP_MEMBERS) break;
      const u = await first(c.env, "SELECT id, name, email, role, is_active FROM users WHERE id = ? AND lower(role) IN ('admin', 'staff')", [uid]);
      if (!u || !isUserActiveRow(u)) continue;
      await insertRow(c.env, 'crm_chat_members', {
        room_id: roomId, user_id: uid, role: 'member', joined_at: now, last_read_at: null, muted: 0,
      });
      existingIds.add(uid);
      addedNames.push(u.name || u.email || 'Staff');
    }

    if (addedNames.length) {
      const actorName = me.name || me.email || 'Admin';
      const sysBody = actorName + ' added ' + addedNames.join(', ');
      await insertRow(c.env, 'crm_chat_messages', {
        id: randomId(), room_id: roomId, sender_id: me.id, sender_name: actorName,
        type: 'system', body: sysBody, attachment_url: null, attachment_name: null,
        attachment_mime: null, attachment_size: null, reply_to_id: null,
        reactions_json: '{}', deleted_at: null, created_at: now,
      });
      await updateRow(c.env, 'crm_chat_rooms', 'id', roomId, {
        last_message_text: sysBody, last_message_at: now, last_message_by: actorName, updated_at: now,
      });
      await broadcastToUsers(c.env, Array.from(existingIds), { type: 'room_updated', room_id: roomId });
    }
    return c.json({ success: true, added: addedNames.length });
  });

  app.delete('/api/v1/crm-chat/rooms/:roomId/members/:userId', requireAdmin, requireActiveStaff, async function (c) {
    await ensureCrmChatSchema(c.env);
    const me = c.get('staffUser');
    const roomId = c.req.param('roomId');
    const targetUserId = c.req.param('userId');
    const access = await requireRoomMembership(c.env, roomId, me.id);
    if (!access) return c.json({ error: 'Chat room not found or access denied' }, 404);
    if (access.room.type !== 'group') return c.json({ error: 'Cannot remove members from a direct chat' }, 400);

    const isSelf = String(targetUserId) === String(me.id);
    if (!isSelf && access.member.role !== 'admin' && !isSuperAdminRole(me.role)) {
      return c.json({ error: 'Only group admins can remove other members' }, 403);
    }

    const memberIdsBefore = await getRoomMemberIds(c.env, roomId);
    await run(c.env, 'DELETE FROM crm_chat_members WHERE room_id = ? AND user_id = ?', [roomId, targetUserId]);

    const target = await first(c.env, 'SELECT name, email FROM users WHERE id = ?', [targetUserId]);
    const targetName = (target && (target.name || target.email)) || 'Member';
    const actorName = me.name || me.email || 'Admin';
    const now = nowIso();
    const sysBody = isSelf ? (actorName + ' left the group') : (actorName + ' removed ' + targetName);
    await insertRow(c.env, 'crm_chat_messages', {
      id: randomId(), room_id: roomId, sender_id: me.id, sender_name: actorName,
      type: 'system', body: sysBody, attachment_url: null, attachment_name: null,
      attachment_mime: null, attachment_size: null, reply_to_id: null,
      reactions_json: '{}', deleted_at: null, created_at: now,
    });
    await updateRow(c.env, 'crm_chat_rooms', 'id', roomId, {
      last_message_text: sysBody, last_message_at: now, last_message_by: actorName, updated_at: now,
    });
    await broadcastToUsers(c.env, memberIdsBefore, { type: 'room_updated', room_id: roomId });
    return c.json({ success: true });
  });

  // ==================== MESSAGES, REACTIONS, DELETE, READ ====================

  app.get('/api/v1/crm-chat/rooms/:roomId/messages', requireAdmin, requireActiveStaff, async function (c) {
    await ensureCrmChatSchema(c.env);
    const me = c.get('staffUser');
    const roomId = c.req.param('roomId');
    const access = await requireRoomMembership(c.env, roomId, me.id);
    if (!access) return c.json({ error: 'Chat room not found or access denied' }, 404);

    const limit = Math.max(1, Math.min(Number(c.req.query('limit')) || 80, 200));
    const rows = await all(
      c.env,
      'SELECT * FROM crm_chat_messages WHERE room_id = ? ORDER BY created_at DESC LIMIT ' + limit,
      [roomId]
    );
    const ordered = rows.reverse();
    const replyLookup = new Map();
    for (const r of ordered) replyLookup.set(r.id, r);

    // Resolve reply targets that might be older than the fetched slice.
    const missingReplyIds = ordered
      .map(function (r) { return r.reply_to_id; })
      .filter(function (id) { return id && !replyLookup.has(id); });
    if (missingReplyIds.length) {
      const uniq = Array.from(new Set(missingReplyIds));
      const older = await all(
        c.env,
        'SELECT * FROM crm_chat_messages WHERE room_id = ? AND id IN (' + uniq.map(function () { return '?'; }).join(',') + ')',
        [roomId].concat(uniq)
      );
      for (const r of older) replyLookup.set(r.id, r);
    }

    // Include latest read timestamp of other members for WhatsApp-style blue ticks.
    const otherMembers = await all(
      c.env,
      'SELECT user_id, last_read_at FROM crm_chat_members WHERE room_id = ? AND user_id != ?',
      [roomId, me.id]
    );
    let maxOtherReadAt = null;
    for (const m of otherMembers) {
      if (m.last_read_at && (!maxOtherReadAt || m.last_read_at > maxOtherReadAt)) {
        maxOtherReadAt = m.last_read_at;
      }
    }

    return c.json({
      room_id: roomId,
      max_other_read_at: maxOtherReadAt,
      messages: ordered.map(function (r) { return formatMessageRow(r, replyLookup); }),
    });
  });

  app.post('/api/v1/crm-chat/rooms/:roomId/messages', requireAdmin, requireActiveStaff, async function (c) {
    await ensureCrmChatSchema(c.env);
    const me = c.get('staffUser');
    const roomId = c.req.param('roomId');
    const access = await requireRoomMembership(c.env, roomId, me.id);
    if (!access) return c.json({ error: 'Chat room not found or access denied' }, 404);

    const b = await readJson(c);
    const typeRaw = String(b.type || 'text').trim().toLowerCase();
    const type = (typeRaw === 'image' || typeRaw === 'document' || typeRaw === 'audio') ? typeRaw : 'text';
    const body = String(b.body || '').trim().slice(0, MAX_MESSAGE_LENGTH);
    const attachmentUrl = b.attachment_url ? String(b.attachment_url).trim() : null;
    const attachmentName = b.attachment_name ? String(b.attachment_name).trim().slice(0, 180) : null;
    const attachmentMime = b.attachment_mime ? String(b.attachment_mime).trim().slice(0, 120) : null;
    const sizeNum = Number(b.attachment_size);
    const attachmentSize = Number.isFinite(sizeNum) && sizeNum >= 0 ? Math.floor(sizeNum) : null;
    const replyToId = b.reply_to_id ? String(b.reply_to_id).trim() : null;

    if (type === 'text' && !body) {
      return c.json({ error: 'Message body is required' }, 400);
    }
    if (type !== 'text') {
      if (!attachmentUrl || !isValidChatAttachmentUrl(attachmentUrl)) {
        return c.json({ error: 'Valid private crm_chat attachment URL is required' }, 400);
      }
    }

    let replyRow = null;
    if (replyToId) {
      replyRow = await first(c.env, 'SELECT * FROM crm_chat_messages WHERE id = ? AND room_id = ?', [replyToId, roomId]);
    }

    const now = nowIso();
    const msgId = randomId();
    const senderName = me.name || me.email || 'Office Staff';
    const row = {
      id: msgId,
      room_id: roomId,
      sender_id: me.id,
      sender_name: senderName,
      type: type,
      body: body,
      attachment_url: attachmentUrl,
      attachment_name: attachmentName,
      attachment_mime: attachmentMime,
      attachment_size: attachmentSize,
      reply_to_id: replyRow ? replyRow.id : null,
      reactions_json: '{}',
      deleted_at: null,
      created_at: now,
    };

    await insertRow(c.env, 'crm_chat_messages', row);
    const preview = previewTextForMessage(row);
    await updateRow(c.env, 'crm_chat_rooms', 'id', roomId, {
      last_message_text: preview,
      last_message_at: now,
      last_message_by: senderName,
      updated_at: now,
    });
    await run(
      c.env,
      'UPDATE crm_chat_members SET last_read_at = ? WHERE room_id = ? AND user_id = ?',
      [now, roomId, me.id]
    );

    const replyLookup = new Map();
    if (replyRow) replyLookup.set(replyRow.id, replyRow);
    const formatted = formatMessageRow(row, replyLookup);

    const memberIds = await getRoomMemberIds(c.env, roomId);
    await broadcastToUsers(c.env, memberIds, {
      type: 'message_created',
      room_id: roomId,
      message: formatted,
    });

    return c.json({ success: true, message: formatted }, 201);
  });

  app.post('/api/v1/crm-chat/rooms/:roomId/messages/:messageId/react', requireAdmin, requireActiveStaff, async function (c) {
    await ensureCrmChatSchema(c.env);
    const me = c.get('staffUser');
    const roomId = c.req.param('roomId');
    const messageId = c.req.param('messageId');
    const access = await requireRoomMembership(c.env, roomId, me.id);
    if (!access) return c.json({ error: 'Chat room not found or access denied' }, 404);

    const msg = await first(c.env, 'SELECT * FROM crm_chat_messages WHERE id = ? AND room_id = ?', [messageId, roomId]);
    if (!msg || msg.deleted_at) return c.json({ error: 'Message not found' }, 404);

    const b = await readJson(c);
    const emoji = String(b.emoji || '').trim().slice(0, 16);
    if (!emoji) return c.json({ error: 'emoji is required' }, 400);

    const nextReactions = toggleReaction(safeJson(msg.reactions_json, {}), emoji, me.id);
    await updateRow(c.env, 'crm_chat_messages', 'id', messageId, {
      reactions_json: JSON.stringify(nextReactions),
    });

    const memberIds = await getRoomMemberIds(c.env, roomId);
    await broadcastToUsers(c.env, memberIds, {
      type: 'message_reacted',
      room_id: roomId,
      message_id: messageId,
      reactions: nextReactions,
    });
    return c.json({ success: true, reactions: nextReactions });
  });

  app.delete('/api/v1/crm-chat/rooms/:roomId/messages/:messageId', requireAdmin, requireActiveStaff, async function (c) {
    await ensureCrmChatSchema(c.env);
    const me = c.get('staffUser');
    const roomId = c.req.param('roomId');
    const messageId = c.req.param('messageId');
    const access = await requireRoomMembership(c.env, roomId, me.id);
    if (!access) return c.json({ error: 'Chat room not found or access denied' }, 404);

    const msg = await first(c.env, 'SELECT * FROM crm_chat_messages WHERE id = ? AND room_id = ?', [messageId, roomId]);
    if (!msg) return c.json({ error: 'Message not found' }, 404);
    if (String(msg.sender_id) !== String(me.id) && !isSuperAdminRole(me.role)) {
      return c.json({ error: 'You can only delete your own messages' }, 403);
    }

    const now = nowIso();
    await updateRow(c.env, 'crm_chat_messages', 'id', messageId, {
      deleted_at: now,
      body: '',
      attachment_url: null,
      attachment_name: null,
      reactions_json: '{}',
    });

    const memberIds = await getRoomMemberIds(c.env, roomId);
    await broadcastToUsers(c.env, memberIds, {
      type: 'message_deleted',
      room_id: roomId,
      message_id: messageId,
      deleted_at: now,
    });
    return c.json({ success: true });
  });

  app.post('/api/v1/crm-chat/rooms/:roomId/read', requireAdmin, requireActiveStaff, async function (c) {
    await ensureCrmChatSchema(c.env);
    const me = c.get('staffUser');
    const roomId = c.req.param('roomId');
    const access = await requireRoomMembership(c.env, roomId, me.id);
    if (!access) return c.json({ error: 'Chat room not found or access denied' }, 404);

    const now = nowIso();
    await run(
      c.env,
      'UPDATE crm_chat_members SET last_read_at = ? WHERE room_id = ? AND user_id = ?',
      [now, roomId, me.id]
    );

    const memberIds = await getRoomMemberIds(c.env, roomId);
    await broadcastToUsers(c.env, memberIds, {
      type: 'room_read',
      room_id: roomId,
      user_id: me.id,
      read_at: now,
    });
    return c.json({ success: true, read_at: now });
  });
}

// ==================== DURABLE OBJECT (WEBSOCKET HIBERNATION) ====================

export class CrmChatRoom {
  constructor(state, env) {
    this.state = state;
    this.env = env;
  }

  async fetch(request) {
    const url = new URL(request.url);
    if (url.pathname === '/ws') {
      const userId = request.headers.get('X-Chat-User-Id') || '';
      const userName = request.headers.get('X-Chat-User-Name') || 'Office Staff';
      if (!userId) return new Response('Unauthorized', { status: 401 });

      const pair = new WebSocketPair();
      const client = pair[0];
      const server = pair[1];
      this.state.acceptWebSocket(server, ['user:' + userId]);
      if (typeof server.serializeAttachment === 'function') {
        server.serializeAttachment({ userId: userId, userName: userName });
      }
      return new Response(null, { status: 101, webSocket: client });
    }

    if (url.pathname === '/broadcast' && request.method === 'POST') {
      let body = {};
      try { body = await request.json(); } catch (_) { body = {}; }
      const userIds = Array.isArray(body.userIds) ? body.userIds : [];
      const payload = JSON.stringify(body.event || {});
      let delivered = 0;
      for (const uid of userIds) {
        const sockets = this.state.getWebSockets('user:' + String(uid));
        for (const ws of sockets) {
          try {
            ws.send(payload);
            delivered += 1;
          } catch (_) {}
        }
      }
      return new Response(JSON.stringify({ delivered: delivered }), {
        headers: { 'Content-Type': 'application/json' },
      });
    }

    if (url.pathname === '/disconnect' && request.method === 'POST') {
      let body = {};
      try { body = await request.json(); } catch (_) { body = {}; }
      const uid = String(body.userId || '');
      if (uid) {
        const sockets = this.state.getWebSockets('user:' + uid);
        for (const ws of sockets) {
          try { ws.close(4003, 'Account deactivated'); } catch (_) {}
        }
      }
      return new Response(JSON.stringify({ ok: true }), {
        headers: { 'Content-Type': 'application/json' },
      });
    }

    return new Response('Not found', { status: 404 });
  }

  async webSocketMessage(ws, message) {
    try {
      const data = JSON.parse(typeof message === 'string' ? message : new TextDecoder().decode(message));
      if (data && data.type === 'ping') {
        ws.send(JSON.stringify({ type: 'pong', ts: Date.now() }));
        return;
      }
      if (data && data.type === 'typing' && data.room_id) {
        const meta = typeof ws.deserializeAttachment === 'function' ? ws.deserializeAttachment() : null;
        if (!meta || !meta.userId || !this.env || !this.env.DB) return;
        const memberRows = await all(
          this.env,
          'SELECT user_id FROM crm_chat_members WHERE room_id = ?',
          [String(data.room_id)]
        );
        const ids = memberRows.map(function (r) { return String(r.user_id); });
        if (!ids.includes(String(meta.userId))) return;
        const evt = JSON.stringify({
          type: 'typing',
          room_id: String(data.room_id),
          user_id: String(meta.userId),
          user_name: meta.userName || 'Office Staff',
          is_typing: !!data.is_typing,
        });
        for (const uid of ids) {
          if (uid === String(meta.userId)) continue;
          for (const sock of this.state.getWebSockets('user:' + uid)) {
            try { sock.send(evt); } catch (_) {}
          }
        }
      }
    } catch (_) {}
  }

  async webSocketClose(ws, code, reason) {
    try { ws.close(code || 1000, reason || 'Closed'); } catch (_) {}
  }

  async webSocketError(ws) {
    try { ws.close(1011, 'Error'); } catch (_) {}
  }
}
