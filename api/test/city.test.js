import { test } from 'node:test';
import assert from 'node:assert/strict';
import { isValidCity, normalizeCity } from '../src/lib/city.js';

test('normalizes diacritics, alef variants and the definite article', () => {
  assert.equal(normalizeCity('الرِّيَاض'), 'رياض');
  assert.equal(normalizeCity('رِياض'), 'رياض');
  assert.equal(normalizeCity('إبها'), 'ابها');
});

test('collapses whitespace', () => {
  assert.equal(normalizeCity('  حفر   الباطن '), 'حفر الباطن');
});

test('validates length', () => {
  assert.equal(isValidCity('الرياض'), true);
  assert.equal(isValidCity(' '), false);
  assert.equal(isValidCity('أ'.repeat(61)), false);
});
