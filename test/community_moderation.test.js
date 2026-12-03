import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
const crmApiSrc = readFileSync(join(root, 'dhankund_crm/lib/api_service.dart'), 'utf8');
const pageSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/community_page.dart'), 'utf8');

test('admins can delete announcements, timeline posts and statuses on the server', () => {
  for (const route of [
    "app.delete('/api/v1/admin-posts/:id'",
    "app.delete('/api/v1/news-feed/:id'",
    "app.delete('/api/v1/statuses/:id'",
  ]) {
    const start = workerSrc.indexOf(route);
    assert.ok(start > 0, `${route} must exist`);
    const end = workerSrc.indexOf('});', start);
    const block = workerSrc.slice(start, end);
    assert.ok(block.includes('isAdminRole'), `${route} must let an admin remove any item`);
    assert.ok(block.includes('uid = ?'), `${route} must still let the author remove their own item`);
  }
});

test('the CRM API client exposes the moderation calls', () => {
  assert.ok(crmApiSrc.includes('deleteAdminPost'), 'announcement delete must be callable');
  assert.ok(crmApiSrc.includes('deleteNewsFeedPost'), 'timeline post delete must be callable');
  assert.ok(crmApiSrc.includes('deleteStatus'), 'status delete must be callable');
  assert.ok(crmApiSrc.includes("ApiClient.delete('/api/v1/admin-posts/'"), 'must call the announcement route');
  assert.ok(crmApiSrc.includes("ApiClient.delete('/api/v1/news-feed/'"), 'must call the timeline route');
  assert.ok(crmApiSrc.includes("ApiClient.delete('/api/v1/statuses/'"), 'must call the status route');
});

test('the community page lets an admin remove content and reports failures', () => {
  assert.ok(pageSrc.includes('_deleteAdminPost'), 'announcements need a delete action');
  assert.ok(pageSrc.includes('_deleteNewsFeedPost'), 'timeline posts need a delete action');
  assert.ok(pageSrc.includes('_deleteStatus'), 'statuses need a delete action');

  for (const tooltip of [
    'Delete announcement',
    'Delete timeline post',
    'Delete status',
  ]) {
    assert.ok(pageSrc.includes(`tooltip: '${tooltip}'`), `the ${tooltip} action must be visible`);
  }

  // The destructive action must be confirmed and must not lie when it fails.
  assert.ok(pageSrc.includes('_confirmDelete'), 'deletion must ask for confirmation');
  assert.ok(pageSrc.includes('could not be deleted'), 'a failed delete must be reported');
  assert.ok(pageSrc.includes('removeWhere'), 'the item must be removed without a full reload');
  assert.ok(pageSrc.includes('await _loadCommunityData();'), 'a failed delete must restore the list');
});
