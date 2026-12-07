import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import {
  normalizeB2bRole,
  isB2bRegistrationRole,
  expandRegistrationQueryRoles,
  syncMissingB2bRegistrations,
  syncProfilePatchToRegistration,
} from '../worker/b2b_registrations.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');

const safeJson = (val, fallback) => {
  try {
    return val ? JSON.parse(val) : fallback;
  } catch {
    return fallback;
  }
};

test('role normalization and query expansion group partners, connectors, builders, and brokers', () => {
  assert.equal(normalizeB2bRole('DSA'), 'dsa');
  assert.equal(normalizeB2bRole('Banker'), 'banker');
  assert.equal(normalizeB2bRole('Connector / Partner'), 'connector');
  assert.equal(normalizeB2bRole('Builder'), 'builder');
  assert.equal(normalizeB2bRole('Customer'), 'customer');

  assert.equal(isB2bRegistrationRole('dsa'), true);
  assert.equal(isB2bRegistrationRole('banker'), true);
  assert.equal(isB2bRegistrationRole('connector'), true);
  assert.equal(isB2bRegistrationRole('partner'), true);
  assert.equal(isB2bRegistrationRole('customer'), false);
  assert.equal(isB2bRegistrationRole('admin'), false);
  assert.equal(isB2bRegistrationRole('staff'), false);

  assert.deepEqual(expandRegistrationQueryRoles('DSA'), ['dsa']);
  assert.deepEqual(expandRegistrationQueryRoles('Banker'), ['banker']);
  assert.deepEqual(expandRegistrationQueryRoles('Partner'), ['partner', 'connector', 'builder', 'broker']);
});

test('syncMissingB2bRegistrations backfills unsynced B2B mobile app signups without duplicating existing rows', async () => {
  const users = [
    {
      id: 'u_dsa_1',
      role: 'dsa',
      name: 'Rajesh DSA',
      email: 'rajesh@example.com',
      mobile: '9876543210',
      company: 'Rajesh Finserv',
      profile_completed: 0,
      data: JSON.stringify({ role: 'dsa', profileCompleted: false }),
      created_at: '2026-12-06T10:00:00.000Z',
    },
    {
      id: 'u_banker_1',
      role: 'banker',
      name: 'Sneha Banker',
      email: 'sneha@bank.com',
      mobile: '9123456780',
      profile_completed: 0,
      data: JSON.stringify({ role: 'banker', profileCompleted: false }),
      created_at: '2026-12-06T11:00:00.000Z',
    },
    {
      id: 'u_conn_1',
      role: 'connector',
      name: 'Vikas Connector',
      email: 'vikas@conn.com',
      mobile: '9988776655',
      profile_completed: 0,
      data: JSON.stringify({ role: 'connector', profileCompleted: false }),
      created_at: '2026-12-06T12:00:00.000Z',
    },
    {
      id: 'u_existing',
      role: 'dsa',
      name: 'Already Synced',
      email: 'synced@example.com',
      mobile: '9000000000',
      profile_completed: 1,
      data: JSON.stringify({ role: 'dsa', profileCompleted: true }),
      created_at: '2026-12-01T10:00:00.000Z',
    },
  ];

  const existingRegs = [{ uid: 'u_existing', email_l: 'synced@example.com' }];
  const insertedRows = [];
  let seq = 1;

  const count = await syncMissingB2bRegistrations({}, {
    all: async (_env, sql) => (sql.includes('FROM users') ? users : existingRegs),
    insertRow: async (_env, table, cols) => {
      assert.equal(table, 'registrations');
      insertedRows.push(cols);
    },
    safeJson,
    nowIso: () => '2026-12-07T00:00:00.000Z',
    randomId: () => `reg_${seq++}`,
  });

  assert.equal(count, 3);
  assert.equal(insertedRows.length, 3);
  assert.deepEqual(insertedRows.map((r) => r.uid), ['u_dsa_1', 'u_banker_1', 'u_conn_1']);
  assert.deepEqual(insertedRows.map((r) => r.role), ['dsa', 'banker', 'connector']);
  assert.equal(insertedRows[0].status, 'pending');
  assert.equal(insertedRows[0].created_at, '2026-12-06T10:00:00.000Z');
  assert.equal(JSON.parse(insertedRows[0].data).signupOnly, true);
});

test('syncProfilePatchToRegistration mirrors mobile profile updates into CRM registrations', async () => {
  let updatedPayload = null;
  const ok = await syncProfilePatchToRegistration(
    {},
    'u_dsa_1',
    { company: 'Updated DSA Corp', mobile: '9999988888', address: 'Vijay Nagar, Indore' },
    {
      first: async () => ({ id: 'reg_1', uid: 'u_dsa_1', data: JSON.stringify({ uid: 'u_dsa_1' }) }),
      updateRow: async (_env, table, col, id, payload) => {
        assert.equal(table, 'registrations');
        assert.equal(col, 'id');
        assert.equal(id, 'reg_1');
        updatedPayload = payload;
      },
      safeJson,
      nowIso: () => '2026-12-07T10:00:00.000Z',
    },
  );

  assert.equal(ok, true);
  assert.equal(updatedPayload.company, 'Updated DSA Corp');
  assert.equal(updatedPayload.mobile, '9999988888');
  assert.equal(updatedPayload.address, 'Vijay Nagar, Indore');
});

test('worker wires B2B registration auto-create on signup, backfill on list, and sync on profile update', () => {
  assert.ok(workerSrc.includes('isB2bRegistrationRole(role)'), 'signup must auto-create pending registration for B2B roles');
  assert.ok(workerSrc.includes('syncMissingB2bRegistrations('), 'GET /api/v1/registrations & overview must backfill unsynced B2B users');
  assert.ok(workerSrc.includes('syncProfilePatchToRegistration('), 'PUT /api/v1/me/profile must sync edits to registrations');
  assert.ok(workerSrc.includes('expandRegistrationQueryRoles('), 'GET /api/v1/registrations must include connectors/builders under Partner tab');
});
