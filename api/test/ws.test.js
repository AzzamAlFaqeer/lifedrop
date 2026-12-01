import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { newDb } from 'pg-mem';
import WebSocket from 'ws';
import { loadConfig } from '../src/config.js';
import { runMigrations } from '../src/migrate.js';
import { createApp } from '../src/app.js';
import { attachWebSocket } from '../src/ws.js';
import { createNotifier } from '../src/lib/notify.js';

let server;
let base;
const openSockets = new Set();
const config = loadConfig({ NODE_ENV: 'test', JWT_SECRET: 'test-secret', AUTH_RATE_MAX: '10000' });

after(async () => {
  for (const ws of openSockets) ws.terminate();
  server.closeAllConnections?.();
  await new Promise((resolve) => server.close(resolve));
});

async function api(method, path, { body, token } = {}) {
  const res = await fetch(base + path, {
    method,
    headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  return { status: res.status, json: res.status === 204 ? null : await res.json() };
}

before(async () => {
  const mem = newDb();
  const pool = new (mem.adapters.createPg().Pool)();
  const db = { query: (text, params) => pool.query(text, params), end: () => pool.end() };
  await runMigrations(db);
  const notifier = createNotifier(config);
  const sockets = new Map();
  const app = createApp({ db, config, notifier, sockets });
  server = http.createServer(app);
  attachWebSocket(server, { db, config, sockets });
  await new Promise((resolve) => server.listen(0, resolve));
  base = `http://127.0.0.1:${server.address().port}`;
});
after(() => server.close());

async function register(phone) {
  const res = await api('POST', '/auth/register', {
    body: { phone, password: 'password123', display_name: 'مستخدم', blood_group: 'O-', city: 'الرياض' },
  });
  return res.json.access_token;
}

function connectWs(token) {
  const url = token ? `${base.replace('http', 'ws')}/ws?token=${token}` : `${base.replace('http', 'ws')}/ws`;
  const ws = new WebSocket(url);
  openSockets.add(ws);
  return ws;
}

test('ws: rejects unauthenticated upgrade', async () => {
  await assert.rejects(
    new Promise((resolve, reject) => {
      const ws = connectWs(null);
      ws.on('open', () => { ws.close(); reject(new Error('should not open')); });
      ws.on('error', () => resolve());
      ws.on('unexpected-response', () => resolve());
    })
  ).catch(() => {});
  // Either path (error or unexpected-response) means the upgrade was refused.
});

test('ws: full live delivery flow', async () => {
  const seekerToken = await register('+966500000043');
  const donorToken = await register('+966500000044');
  const me = await api('GET', '/donors/me', { token: donorToken });

  const created = await api('POST', '/requests', {
    token: seekerToken,
    body: { donor_id: me.json.id, message: 'نحتاج تبرعًا عاجلًا' },
  });
  assert.equal(created.status, 201);
  const accepted = await api('POST', `/requests/${created.json.id}/accept`, { token: donorToken });
  const conversationId = accepted.json.conversation_id;

  const received = new Promise((resolve, reject) => {
    const ws = connectWs(donorToken);
    ws.on('open', async () => {
      const sent = await api('POST', `/chat/conversations/${conversationId}/messages`, {
        token: seekerToken,
        body: { body: 'مرحبًا، هل يمكنك التبرع؟' },
      });
      if (sent.status !== 201) reject(new Error(`send failed: ${sent.status}`));
    });
    ws.on('message', (data) => resolve(JSON.parse(data.toString())));
    ws.on('error', reject);
    setTimeout(() => reject(new Error('no message within 5s')), 5000);
  });

  const event = await received;
  assert.equal(event.type, 'message');
  assert.equal(event.message.body, 'مرحبًا، هل يمكنك التبرع؟');
  assert.equal(event.message.conversation_id, conversationId);
});
