import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createRateLimiter } from '../src/lib/ratelimit.js';
import { withinContactHours } from '../src/lib/notify.js';

test('rate limiter blocks after the cap within the window', () => {
  const limiter = createRateLimiter();
  for (let i = 0; i < 3; i++) assert.equal(limiter.allow('k', 3, 60), true);
  assert.equal(limiter.allow('k', 3, 60), false);
  assert.equal(limiter.allow('other', 3, 60), true);
});

test('contact hours: no window means always allowed', () => {
  assert.equal(withinContactHours({ contact_from: null, contact_to: null }, 3, new Date('2026-01-01T00:00:00Z')), true);
});

test('contact hours: day window in local offset', () => {
  const consent = { contact_from: '08:00', contact_to: '22:00' };
  // 12:00 UTC = 15:00 local (+3): inside. 01:00 UTC = 04:00 local: outside.
  assert.equal(withinContactHours(consent, 3, new Date('2026-01-01T12:00:00Z')), true);
  assert.equal(withinContactHours(consent, 3, new Date('2026-01-01T01:00:00Z')), false);
});

test('contact hours: overnight window', () => {
  const consent = { contact_from: '20:00', contact_to: '06:00' };
  assert.equal(withinContactHours(consent, 3, new Date('2026-01-01T20:00:00Z')), true); // 23:00 local
  assert.equal(withinContactHours(consent, 3, new Date('2026-01-01T12:00:00Z')), false); // 15:00 local
});
