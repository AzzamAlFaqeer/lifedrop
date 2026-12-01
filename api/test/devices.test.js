import test from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync } from 'node:crypto';
import { createTestServer, demoUsers } from './helpers.js';
import { createNotifier } from '../src/lib/notify.js';

// Device tokens: register, upsert, delete, chat push to the other party,
// dead-token pruning in the FCM notifier.
test('devices: register, upsert keeps one row, delete removes it', async () => {
  const server = await createTestServer();
  const user = await server.register(demoUsers.donor1);

  const created = await server.api('POST', '/devices', { token: user.token, body: { token: 'fcm-token-aaa111', platform: 'android' } });
  assert.equal(created.status, 201);
  const again = await server.api('POST', '/devices', { token: user.token, body: { token: 'fcm-token-aaa111', platform: 'android' } });
  assert.equal(again.status, 201);
  let { rows } = await server.db.query("SELECT * FROM devices WHERE fcm_token = 'fcm-token-aaa111'");
  assert.equal(rows.length, 1);
  assert.ok(rows[0].updated_at, 'upsert sets updated_at');

  const bad = await server.api('POST', '/devices', { token: user.token, body: {} });
  assert.equal(bad.status, 400);

  const del = await server.api('DELETE', '/devices/fcm-token-aaa111', { token: user.token });
  assert.equal(del.status, 200);
  ({ rows } = await server.db.query("SELECT * FROM devices WHERE fcm_token = 'fcm-token-aaa111'"));
  assert.equal(rows.length, 0);
  await server.close();
});

test('chat: a message pushes a generic notification to the other party', async () => {
  const server = await createTestServer();
  const seeker = await server.register(demoUsers.seeker);
  const donor = await server.register(demoUsers.donor2);
  await server.api('POST', '/devices', { token: donor.token, body: { token: 'fcm-token-donor999', platform: 'android' } });

  const created = await server.api('POST', '/cases', { token: seeker.token, body: { blood_group: 'A+', city: 'الرياض', urgency: 'normal', note: 'اختبار' } });
  const req1 = await server.api('POST', '/requests', { token: seeker.token, body: { donor_id: donor.id, case_id: created.json.id, message: 'مرحبا' } });
  assert.equal(req1.status, 201);
  const accepted = await server.api('POST', `/requests/${req1.json.id}/accept`, { token: donor.token });
  const conversationId = accepted.json.conversation_id;
  assert.ok(conversationId);

  const msg = await server.api('POST', `/chat/conversations/${conversationId}/messages`, { token: seeker.token, body: { body: 'أهلاً' } });
  assert.equal(msg.status, 201);
  // Push happens async after the response; give it a tick.
  await new Promise((resolve) => setTimeout(resolve, 50));
  const chatPushes = server.notifier.sent.filter((n) => n.data?.kind === 'chat_message');
  assert.equal(chatPushes.length, 1);
  assert.equal(chatPushes[0].token, 'fcm-token-donor999');
  assert.ok(!chatPushes[0].body.includes('أهلاً'), 'push body stays generic');
  await server.close();
});

test('fcm notifier: UNREGISTERED tokens are pruned from devices', async () => {
  const { privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
  const pem = privateKey.export({ type: 'pkcs8', format: 'pem' });
  const server = await createTestServer();
  const user = await server.register(demoUsers.donor1);
  await server.api('POST', '/devices', { token: user.token, body: { token: 'dead-token-12345', platform: 'android' } });

  const serviceAccount = JSON.stringify({
    client_email: 'svc@example.iam.gserviceaccount.com',
    project_id: 'demo-project',
    token_uri: 'https://oauth2.googleapis.com/token',
    private_key: pem,
  });
  const fetchImpl = async (url) => {
    if (String(url).includes('oauth2')) {
      return { ok: true, json: async () => ({ access_token: 'fake-oauth', expires_in: 3600 }) };
    }
    return { ok: false, status: 404, text: async () => JSON.stringify({ error: { details: [{ errorCode: 'UNREGISTERED' }] } }) };
  };
  const notifier = createNotifier({ fcmServiceAccountJson: serviceAccount }, { db: server.db, fetchImpl });
  assert.equal(notifier.kind, 'fcm');
  const result = await notifier.send({ token: 'dead-token-12345', title: 'x', body: 'y' });
  assert.equal(result.ok, false);
  const { rows } = await server.db.query("SELECT * FROM devices WHERE fcm_token = 'dead-token-12345'");
  assert.equal(rows.length, 0, 'dead token pruned');
  await server.close();
});

test('fcm notifier: send failure without UNREGISTERED keeps the token', async () => {
  const { privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
  const pem = privateKey.export({ type: 'pkcs8', format: 'pem' });
  const server = await createTestServer();
  const user = await server.register(demoUsers.donor1);
  await server.api('POST', '/devices', { token: user.token, body: { token: 'live-token-12345', platform: 'android' } });

  const serviceAccount = JSON.stringify({
    client_email: 'svc@example.iam.gserviceaccount.com',
    project_id: 'demo-project',
    token_uri: 'https://oauth2.googleapis.com/token',
    private_key: pem,
  });
  const fetchImpl = async (url) => {
    if (String(url).includes('oauth2')) {
      return { ok: true, json: async () => ({ access_token: 'fake-oauth', expires_in: 3600 }) };
    }
    return { ok: false, status: 500, text: async () => 'internal' };
  };
  const notifier = createNotifier({ fcmServiceAccountJson: serviceAccount }, { db: server.db, fetchImpl });
  const result = await notifier.send({ token: 'live-token-12345', title: 'x', body: 'y' });
  assert.equal(result.ok, false);
  const { rows } = await server.db.query("SELECT * FROM devices WHERE fcm_token = 'live-token-12345'");
  assert.equal(rows.length, 1, 'transient failure keeps the token');
  await server.close();
});
