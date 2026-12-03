import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { createTestServer } from './helpers.js';
import { seedDemo } from '../src/lib/seed-data.js';

// The demo seed must leave the urgent-cases feed non-empty: the web and
// emulator captures (and anyone running `npm run dev`) log in as the first
// demo donor and land on the cases screen.
let server;
before(async () => {
  server = await createTestServer();
  await seedDemo(server.db);
});
after(() => server.close());

test('seed: demo login sees open cases, unfiltered and by city', async () => {
  const login = await server.api('POST', '/auth/login', {
    body: { phone: '+966500000001', password: 'password123' },
  });
  assert.equal(login.status, 200);
  const token = login.json.access_token;

  const all = await server.api('GET', '/cases', { token });
  assert.equal(all.status, 200);
  assert.ok(all.json.results.length >= 3, `expected >= 3 open cases, got ${all.json.results.length}`);

  const riyadh = await server.api('GET', '/cases?city=الرياض', { token });
  assert.equal(riyadh.status, 200);
  assert.ok(riyadh.json.results.length >= 2, 'Riyadh should have at least two demo cases');
  assert.ok(riyadh.json.results.every((c) => c.city === 'الرياض'));

  // The demo login (O-, Riyadh) is compatible with the critical A+ case.
  const critical = all.json.results.find((c) => c.urgency === 'critical');
  assert.ok(critical, 'expected a critical demo case');
  assert.equal(critical.blood_group, 'A+');
  assert.equal(critical.city, 'الرياض');
});

test('seed: seeded cases expire in the future and are open', async () => {
  const { rows } = await server.db.query(
    "SELECT COUNT(*)::int AS n FROM cases WHERE status = 'open' AND expires_at > now()"
  );
  assert.ok(rows[0].n >= 3);
});
