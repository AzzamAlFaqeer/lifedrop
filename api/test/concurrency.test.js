import test from 'node:test';
import assert from 'node:assert/strict';
import { createTestServer, demoUsers } from './helpers.js';

test('200 concurrent users can search donors and list cases without errors', async () => {
  const server = await createTestServer();
  const user = await server.register(demoUsers.donor1);
  const codes = await Promise.all(
    Array.from({ length: 200 }, async () => {
      const a = await server.api('GET', '/donors/search?blood_group=A%2B', { token: user.token });
      const b = await server.api('GET', '/cases', { token: user.token });
      return `${a.status}/${b.status}`;
    }),
  );
  assert.ok(codes.every((c) => c === '200/200'), `unexpected statuses: ${[...new Set(codes)].join(',')}`);
  await server.close();
});

test('concurrent registrations from one IP are rate limited, never 5xx', async () => {
  const server = await createTestServer({ AUTH_RATE_MAX: '10' });
  const statuses = await Promise.all(
    Array.from({ length: 40 }, (_, i) =>
      server.api('POST', '/auth/register', {
        body: { phone: `+96650222${1000 + i}`, password: 'password123', display_name: `U${i}`, blood_group: 'A+', city: 'Riyadh' },
      }).then((r) => r.status),
    ),
  );
  try {
  assert.ok(statuses.every((s) => s === 201 || s === 429), `unexpected statuses: ${[...new Set(statuses)].join(',')}`);
  assert.ok(statuses.includes(429), 'rate limiter should trigger');
  } finally { await server.close(); }
});
