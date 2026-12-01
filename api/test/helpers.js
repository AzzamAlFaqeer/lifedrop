import http from 'node:http';
import { newDb } from 'pg-mem';
import { loadConfig } from '../src/config.js';
import { runMigrations } from '../src/migrate.js';
import { createApp } from '../src/app.js';
import { createNotifier } from '../src/lib/notify.js';

// Spins up the full app against an in-memory Postgres (pg-mem), with the
// memory notifier, on an ephemeral port.
export async function createTestServer(env = {}) {
  const config = loadConfig({ NODE_ENV: 'test', JWT_SECRET: 'test-secret', AUTH_RATE_MAX: '10000', ...env });
  const mem = newDb();
  const adapter = mem.adapters.createPg();
  const pool = new adapter.Pool();
  const db = { query: (text, params) => pool.query(text, params), end: () => pool.end() };
  await runMigrations(db);
  const notifier = createNotifier(config);
  const sockets = new Map();
  const app = createApp({ db, config, notifier, sockets });
  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, resolve));
  const base = `http://127.0.0.1:${server.address().port}`;

  async function api(method, path, { body, token } = {}) {
    const res = await fetch(base + path, {
      method,
      headers: {
        'content-type': 'application/json',
        ...(token ? { authorization: `Bearer ${token}` } : {}),
      },
      body: body ? JSON.stringify(body) : undefined,
    });
    const json = res.status === 204 ? null : await res.json().catch(() => null);
    return { status: res.status, json };
  }

  async function register(user) {
    const res = await api('POST', '/auth/register', {
      body: { phone: user.phone, password: 'password123', display_name: user.name, blood_group: user.group, city: user.city },
    });
    if (res.status !== 201) throw new Error(`register failed: ${res.status} ${JSON.stringify(res.json)}`);
    const { rows } = await db.query('SELECT id FROM users WHERE phone = $1', [user.phone]);
    return { token: res.json.access_token ?? res.json.accessToken, id: rows[0].id, raw: res.json };
  }

  return { api, db, notifier, register, close: () => server.close() };
}

export const demoUsers = {
  seeker: { phone: '+966500000001', name: 'طالب تجريبي', group: 'A+', city: 'الرياض' },
  donor1: { phone: '+966500000002', name: 'متبرع تجريبي', group: 'O-', city: 'الرياض' },
  donor2: { phone: '+966500000003', name: 'متبرعة تجريبية', group: 'A+', city: 'الرياض' },
  donor3: { phone: '+966500000004', name: 'متبرع بعيد', group: 'O-', city: 'جدة' },
};
