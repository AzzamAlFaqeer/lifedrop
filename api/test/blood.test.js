import { test } from 'node:test';
import assert from 'node:assert/strict';
import { BLOOD_GROUPS, canDonateTo, compatibleDonorGroups, isValidGroup } from '../src/lib/blood.js';

test('O- donates to everyone', () => {
  for (const group of BLOOD_GROUPS) assert.ok(canDonateTo('O-', group));
});

test('AB+ receives from everyone', () => {
  assert.deepEqual(compatibleDonorGroups('AB+'), BLOOD_GROUPS);
});

test('O+ receives only from O- and O+', () => {
  assert.deepEqual(compatibleDonorGroups('O+'), ['O-', 'O+']);
});

test('A+ receives from O-, O+, A-, A+', () => {
  assert.deepEqual(compatibleDonorGroups('A+'), ['O-', 'O+', 'A-', 'A+']);
});

test('AB- receives from O-, A-, B-, AB-', () => {
  assert.deepEqual(compatibleDonorGroups('AB-'), ['O-', 'A-', 'B-', 'AB-']);
});

test('rejects invalid groups', () => {
  assert.equal(isValidGroup('X+'), false);
  assert.equal(canDonateTo('X+', 'O-'), false);
});
