import test from 'node:test';
import assert from 'node:assert/strict';
import { createTestServer, demoUsers } from './helpers.js';

test('change password: needs the current password, revokes old sessions, new password works', async () => {
  const server = await createTestServer();
  const user = await server.register(demoUsers.donor1);
  const phone = demoUsers.donor1.phone;

  assert.equal((await server.api('POST', '/auth/change-password', { body: { current_password: 'password123', new_password: 'newpassword456' } })).status, 401);
  assert.equal((await server.api('POST', '/auth/change-password', { token: user.token, body: { current_password: 'wrong-one', new_password: 'newpassword456' } })).status, 403);
  assert.equal((await server.api('POST', '/auth/change-password', { token: user.token, body: { current_password: 'password123', new_password: 'short' } })).status, 400);
  assert.equal((await server.api('POST', '/auth/change-password', { token: user.token, body: { current_password: 'password123', new_password: 'password123' } })).status, 400);

  const ok = await server.api('POST', '/auth/change-password', { token: user.token, body: { current_password: 'password123', new_password: 'newpassword456' } });
  assert.equal(ok.status, 200);
  assert.ok(ok.json.access_token && ok.json.refresh_token);

  // The refresh token issued at registration no longer works.
  const old = await server.api('POST', '/auth/refresh', { body: { refresh_token: user.raw.refresh_token } });
  assert.equal(old.status, 401);
  const fresh = await server.api('POST', '/auth/refresh', { body: { refresh_token: ok.json.refresh_token } });
  assert.equal(fresh.status, 200);

  assert.equal((await server.api('POST', '/auth/login', { body: { phone, password: 'password123' } })).status, 401);
  assert.equal((await server.api('POST', '/auth/login', { body: { phone, password: 'newpassword456' } })).status, 200);
  await server.close();
});

test('delete account: wrong password keeps it, right password removes everything about the user', async () => {
  const server = await createTestServer();
  const seeker = await server.register(demoUsers.seeker);
  const donor = await server.register(demoUsers.donor1);
  await server.api('POST', '/devices', { token: donor.token, body: { token: 'fcm-token-zzz999', platform: 'android' } });
  await server.api('POST', '/donations', { token: donor.token, body: { donated_on: '2026-01-10', kind: 'whole_blood' } });
  const made = await server.api('POST', '/cases', { token: seeker.token, body: { blood_group: 'O-', city: 'الرياض', hospital: 'مستشفى تجريبي', note: 'اختبار', urgency: 'normal' } });
  assert.ok([200, 201].includes(made.status), JSON.stringify(made.json));

  assert.equal((await server.api('DELETE', '/auth/account', { body: { password: 'password123' } })).status, 401);
  assert.equal((await server.api('DELETE', '/auth/account', { token: donor.token, body: { password: 'nope-nope' } })).status, 403);
  assert.equal((await server.api('DELETE', '/auth/account', { token: donor.token, body: {} })).status, 400);
  assert.equal((await server.db.query('SELECT 1 FROM users WHERE id = $1', [donor.id])).rows.length, 1);

  assert.equal((await server.api('DELETE', '/auth/account', { token: donor.token, body: { password: 'password123' } })).status, 204);
  for (const table of ['users', 'consent_settings', 'devices', 'donations', 'refresh_tokens']) {
    const col = table === 'users' ? 'id' : 'user_id';
    const { rows } = await server.db.query(`SELECT 1 FROM ${table} WHERE ${col} = $1`, [donor.id]);
    assert.equal(rows.length, 0, table);
  }
  // The other user is untouched, and the deleted user cannot log in again.
  assert.equal((await server.db.query('SELECT 1 FROM users WHERE id = $1', [seeker.id])).rows.length, 1);
  assert.equal((await server.api('POST', '/auth/login', { body: { phone: demoUsers.donor1.phone, password: 'password123' } })).status, 401);
  await server.close();
});
