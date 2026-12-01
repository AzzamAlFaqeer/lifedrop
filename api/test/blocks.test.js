import test from 'node:test';
import assert from 'node:assert/strict';
import { createTestServer, demoUsers } from './helpers.js';

test('blocks: list shows only my blocked people, unblock restores contact requests', async () => {
  const server = await createTestServer();
  const seeker = await server.register(demoUsers.seeker);
  const donor = await server.register(demoUsers.donor1);
  const other = await server.register(demoUsers.donor2);

  assert.equal((await server.api('GET', '/blocks')).status, 401);
  assert.deepEqual((await server.api('GET', '/blocks', { token: donor.token })).json.results, []);

  const req = await server.api('POST', '/requests', { token: seeker.token, body: { donor_id: donor.id, message: 'طلب أول' } });
  assert.equal(req.status, 201);
  assert.equal((await server.api('POST', `/requests/${req.json.id}/block`, { token: donor.token })).status, 200);

  const list = (await server.api('GET', '/blocks', { token: donor.token })).json.results;
  assert.equal(list.length, 1);
  assert.equal(list[0].user_id, seeker.id);
  assert.equal(list[0].first_name, 'طالب');
  assert.ok(!JSON.stringify(list).includes('966'), 'no phone number in the list');
  // The blocked person cannot see who blocked them.
  assert.deepEqual((await server.api('GET', '/blocks', { token: seeker.token })).json.results, []);

  const blocked = await server.api('POST', '/requests', { token: seeker.token, body: { donor_id: donor.id, message: 'مرة ثانية' } });
  assert.equal(blocked.status, 404);

  // Unblocking something that is not blocked, or someone else's block, is a 404.
  assert.equal((await server.api('DELETE', `/blocks/${seeker.id}`, { token: other.token })).status, 404);
  assert.equal((await server.api('DELETE', `/blocks/${other.id}`, { token: donor.token })).status, 404);
  assert.equal((await server.db.query('SELECT 1 FROM blocks')).rows.length, 1);

  assert.equal((await server.api('DELETE', `/blocks/${seeker.id}`, { token: donor.token })).status, 204);
  assert.deepEqual((await server.api('GET', '/blocks', { token: donor.token })).json.results, []);
  const again = await server.api('POST', '/requests', { token: seeker.token, body: { donor_id: donor.id, message: 'بعد فك الحظر' } });
  assert.equal(again.status, 201);
  await server.close();
});
