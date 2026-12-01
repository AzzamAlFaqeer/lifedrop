import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { createTestServer, demoUsers } from './helpers.js';

let server;
before(async () => {
  server = await createTestServer();
});
after(() => server.close());

function daysAgo(days) {
  const date = new Date(Date.now() - days * 86400000);
  return date.toISOString().slice(0, 10);
}

test('donations: record, list, validation, last_donation tracking, delete', async () => {
  const donor = await server.register({ phone: '+966500000021', name: 'متبرع سجل', group: 'O+', city: 'الرياض' });

  const future = await server.api('POST', '/donations', { token: donor.token, body: { donated_on: daysAgo(-3) } });
  assert.equal(future.status, 400);
  assert.equal(future.json.error, 'future_date');

  const bad = await server.api('POST', '/donations', { token: donor.token, body: { donated_on: 'not-a-date' } });
  assert.equal(bad.status, 400);

  const first = await server.api('POST', '/donations', { token: donor.token, body: { donated_on: daysAgo(100), kind: 'whole_blood', note: 'تبرع أول' } });
  assert.equal(first.status, 201);
  assert.deepEqual(first.json.badges_awarded, ['first_drop']);

  // An earlier date must not move last_donation_on backwards.
  const older = await server.api('POST', '/donations', { token: donor.token, body: { donated_on: daysAgo(200) } });
  assert.equal(older.status, 201);
  assert.deepEqual(older.json.badges_awarded, []);

  const me = await server.api('GET', '/donors/me', { token: donor.token });
  assert.equal(String(me.json.last_donation_on).slice(0, 10), daysAgo(100));

  const list = await server.api('GET', '/donations', { token: donor.token });
  assert.equal(list.status, 200);
  assert.equal(list.json.results?.length ?? list.json.length, 2);

  const id = (list.json.results ?? list.json)[0].id;
  const del = await server.api('DELETE', `/donations/${id}`, { token: donor.token });
  assert.equal(del.status, 204);

  const other = await server.register({ phone: '+966500000022', name: 'آخر', group: 'A+', city: 'الرياض' });
  const listAfter = await server.api('GET', '/donations', { token: donor.token });
  const remainingId = (listAfter.json.results ?? listAfter.json)[0].id;
  const forbidden = await server.api('DELETE', `/donations/${remainingId}`, { token: other.token });
  assert.equal(forbidden.status, 404);
});

test('donations: badge milestones award once and progress is reported', async () => {
  const donor = await server.register({ phone: '+966500000023', name: 'متبرع شارات', group: 'B+', city: 'جدة' });
  for (let i = 1; i <= 5; i++) {
    const res = await server.api('POST', '/donations', { token: donor.token, body: { donated_on: daysAgo(30 * (6 - i)) } });
    assert.equal(res.status, 201);
  }
  const badges = await server.api('GET', '/donations/badges', { token: donor.token });
  assert.equal(badges.json.donation_count, 5);
  const keys = badges.json.earned.map((b) => b.key);
  assert.ok(keys.includes('first_drop'));
  assert.ok(keys.includes('regular'));
  assert.equal(keys.filter((k) => k === 'first_drop').length, 1);
  assert.deepEqual(badges.json.next_milestone, { key: 'committed', threshold: 10, remaining: 5 });
  assert.ok(badges.json.catalog.length >= 6);
});

test('donations: first-accept badge on accepting a contact request', async () => {
  const seeker = await server.register({ phone: '+966500000024', name: 'طالب شارة', group: 'A+', city: 'الرياض' });
  const donor = await server.register({ phone: '+966500000025', name: 'متبرع يقبل', group: 'O-', city: 'الرياض' });

  const created = await server.api('POST', '/requests', { token: seeker.token, body: { donor_id: donor.id, message: 'نحتاج تبرعًا عاجلًا' } });
  assert.equal(created.status, 201);

  const accepted = await server.api('POST', `/requests/${created.json.id}/accept`, { token: donor.token });
  assert.equal(accepted.status, 200);

  const badges = await server.api('GET', '/donations/badges', { token: donor.token });
  const keys = badges.json.earned.map((b) => b.key);
  assert.ok(keys.includes('first_accept'));

  // Accepting again later must not duplicate the badge (enforced by the PK).
  const seeker2 = await server.register({ phone: '+966500000026', name: 'طالب آخر', group: 'A+', city: 'الرياض' });
  const created2 = await server.api('POST', '/requests', { token: seeker2.token, body: { donor_id: donor.id, message: 'طلب ثانٍ' } });
  await server.api('POST', `/requests/${created2.json.id}/accept`, { token: donor.token });
  const badges2 = await server.api('GET', '/donations/badges', { token: donor.token });
  assert.equal(badges2.json.earned.filter((b) => b.key === 'first_accept').length, 1);
});

test('donations: personal reminder from own interval, never before setup', async () => {
  const donor = await server.register({ phone: '+966500000027', name: 'متبرع تذكير', group: 'O-', city: 'الرياض' });

  const empty = await server.api('GET', '/donations/reminder', { token: donor.token });
  assert.deepEqual(empty.json, { enabled: false });

  await server.api('PUT', '/donors/me/consent', { token: donor.token, body: { reminder_interval_days: 90 } });
  const stillEmpty = await server.api('GET', '/donations/reminder', { token: donor.token });
  assert.deepEqual(stillEmpty.json, { enabled: false });

  await server.api('POST', '/donations', { token: donor.token, body: { donated_on: daysAgo(10) } });
  const reminder = await server.api('GET', '/donations/reminder', { token: donor.token });
  assert.equal(reminder.json.enabled, true);
  assert.equal(reminder.json.interval_days, 90);
  assert.equal(reminder.json.days_left, 80);
  assert.equal(reminder.json.due, false);

  const donor2 = await server.register({ phone: '+966500000028', name: 'متبرع مستحق', group: 'A-', city: 'الرياض' });
  await server.api('PUT', '/donors/me/consent', { token: donor2.token, body: { reminder_interval_days: 30 } });
  await server.api('POST', '/donations', { token: donor2.token, body: { donated_on: daysAgo(40) } });
  const due = await server.api('GET', '/donations/reminder', { token: donor2.token });
  assert.equal(due.json.due, true);
  assert.ok(due.json.days_left < 0);
});

test('reports: file on a user, moderation inbox, resolve, permissions', async () => {
  const reporter = await server.register({ phone: '+966500000029', name: 'مبلغ', group: 'A+', city: 'الرياض' });
  const reported = await server.register({ phone: '+966500000030', name: 'مبلغ عنه', group: 'O+', city: 'الرياض' });
  const moderator = await server.register({ phone: '+966500000031', name: 'مشرف', group: 'B+', city: 'الرياض' });
  await server.db.query('UPDATE users SET is_moderator = true WHERE id = $1', [moderator.id]);

  const selfReport = await server.api('POST', '/reports', { token: reporter.token, body: { reported_id: reporter.id, reason: 'نفسي' } });
  assert.equal(selfReport.status, 400);

  const noTarget = await server.api('POST', '/reports', { token: reporter.token, body: { reason: 'بدون هدف' } });
  assert.equal(noTarget.status, 400);

  const filed = await server.api('POST', '/reports', { token: reporter.token, body: { reported_id: reported.id, reason: 'إساءة استخدام التطبيق' } });
  assert.equal(filed.status, 201);

  // Non-moderators cannot read or act on the inbox.
  const denied = await server.api('GET', '/reports', { token: reporter.token });
  assert.equal(denied.status, 403);
  const deniedPatch = await server.api('PATCH', `/reports/${filed.json.id}`, { token: reporter.token, body: { status: 'resolved' } });
  assert.equal(deniedPatch.status, 403);

  const inbox = await server.api('GET', '/reports', { token: moderator.token });
  assert.equal(inbox.status, 200);
  const row = inbox.json.results.find((r) => r.id === filed.json.id);
  assert.ok(row);
  assert.equal(row.reported_first_name, 'مبلغ');
  assert.equal(row.reporter_first_name, 'مبلغ');
  assert.equal(row.status, 'open');

  const resolved = await server.api('PATCH', `/reports/${filed.json.id}`, { token: moderator.token, body: { status: 'resolved' } });
  assert.equal(resolved.status, 200);

  const after = await server.api('GET', '/reports', { token: moderator.token });
  assert.equal(after.json.results.some((r) => r.id === filed.json.id), false);
  const resolvedList = await server.api('GET', '/reports?status=resolved', { token: moderator.token });
  assert.equal(resolvedList.json.results.some((r) => r.id === filed.json.id), true);
});

test('reports: filing from a conversation targets the other party', async () => {
  const seeker = await server.register({ phone: '+966500000034', name: 'طالب بلاغ', group: 'A+', city: 'الرياض' });
  const donor = await server.register({ phone: '+966500000035', name: 'متبرع بلاغ', group: 'O-', city: 'الرياض' });

  const created = await server.api('POST', '/requests', { token: seeker.token, body: { donor_id: donor.id, message: 'نحتاج تبرعًا' } });
  const accepted = await server.api('POST', `/requests/${created.json.id}/accept`, { token: donor.token });
  const conversationId = accepted.json.conversation_id;

  const filed = await server.api('POST', '/reports', { token: seeker.token, body: { conversation_id: conversationId, reason: 'سلوك مسيء' } });
  assert.equal(filed.status, 201);
  const { rows } = await server.db.query('SELECT reported_id FROM reports WHERE id = $1', [filed.json.id]);
  assert.equal(rows[0].reported_id, donor.id);

  // Outsiders cannot report through a conversation they are not part of.
  const outsider = await server.register({ phone: '+966500000036', name: 'خارجي', group: 'B+', city: 'جدة' });
  const denied = await server.api('POST', '/reports', { token: outsider.token, body: { conversation_id: conversationId, reason: 'لست طرفًا' } });
  assert.equal(denied.status, 404);
});

test('reports: filing on a case targets its creator', async () => {
  const reporter = await server.register({ phone: '+966500000032', name: 'مبلغ عن حالة', group: 'A+', city: 'الرياض' });
  const creator = await server.register({ phone: '+966500000033', name: 'صاحب حالة', group: 'O-', city: 'الرياض' });

  const created = await server.api('POST', '/cases', { token: creator.token, body: { blood_group: 'O-', city: 'الرياض', urgency: 'urgent' } });
  assert.equal(created.status, 201);

  const filed = await server.api('POST', '/reports', { token: reporter.token, body: { case_id: created.json.id, reason: 'حالة مشبوهة' } });
  assert.equal(filed.status, 201);

  const { rows } = await server.db.query('SELECT reported_id FROM reports WHERE id = $1', [filed.json.id]);
  assert.equal(rows[0].reported_id, creator.id);

  // Cannot report your own case.
  const ownCase = await server.api('POST', '/reports', { token: creator.token, body: { case_id: created.json.id, reason: 'حالتي' } });
  assert.equal(ownCase.status, 400);
});
