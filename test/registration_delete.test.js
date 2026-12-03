import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
const openapiSrc = readFileSync(join(root, 'worker/openapi.js'), 'utf8');

function deleteRouteBody() {
  const start = workerSrc.indexOf("app.delete('/api/v1/registrations/:id'");
  assert.notEqual(start, -1, 'DELETE /api/v1/registrations/:id must be registered');
  const rest = workerSrc.slice(start);
  const next = rest.indexOf('\napp.', 1);
  return next === -1 ? rest : rest.slice(0, next);
}

test('registration delete route exists and is admin only', () => {
  const route = deleteRouteBody();
  assert.ok(route.includes('requireAdmin'), 'deleting a registration must require an admin');
  assert.ok(route.includes('DELETE FROM registrations WHERE id = ?'), 'the route must delete the registration row');
  assert.ok(route.includes("c.req.param('id')"), 'the route must read the id from the path');
});

test('registration delete route is documented in OpenAPI', () => {
  assert.ok(
    openapiSrc.includes("method: 'DELETE', path: '/api/v1/registrations/{id}'"),
    'OpenAPI must document the registration delete route',
  );
});
