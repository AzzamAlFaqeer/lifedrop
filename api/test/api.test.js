import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { createTestServer, demoUsers } from './helpers.js';
import { expireOpenCases } from '../src/lib/cases-lifecycle.js';

let server;
before(async () => {
  server = await createTestServer();
});
after(() => server.close());

test('auth: register, reject weak input, login, refresh, logout', async () => {
  const bad = await server.api('POST', '/auth/register', { body: { phone: 'abc', password: 'x', display_name: '', blood_group: 'X+', city: 'ا' } });
  assert.equal(bad.status, 400);

  const user = await server.register(demoUsers.seeker);
  assert.ok(user.token);

  const dup = await server.api('POST', '/auth/register', { body: { phone: demoUsers.seeker.phone, password: 'password123', display_name: 'مكرر', blood_group: 'O-', city: 'الرياض' } });
  assert.equal(dup.status, 409);

  const wrong = await server.api('POST', '/auth/login', { body: { phone: demoUsers.seeker.phone, password: 'wrong-password' } });
  assert.equal(wrong.status, 401);

  const login = await server.api('POST', '/auth/login', { body: { phone: demoUsers.seeker.phone, password: 'password123' } });
  assert.equal(login.status, 200);
  assert.ok(login.json.refresh_token);

  const refreshed = await server.api('POST', '/auth/refresh', { body: { refresh_token: login.json.refresh_token } });
  assert.equal(refreshed.status, 200);
  assert.ok(refreshed.json.access_token);

  // Rotation: the old refresh token no longer works.
  const reuse = await server.api('POST', '/auth/refresh', { body: { refresh_token: login.json.refresh_token } });
  assert.equal(reuse.status, 401);

  const logout = await server.api('POST', '/auth/logout', { body: { refresh_token: refreshed.json.refresh_token } });
  assert.equal(logout.status, 204);
});

test('auth: login rate limit kicks in', async () => {
  const limited = await createTestServer({ AUTH_RATE_MAX: '3' });
  let last;
  for (let i = 0; i < 4; i++) {
    last = await limited.api('POST', '/auth/login', { body: { phone: '+966500000099', password: 'password123' } });
  }
  assert.equal(last.status, 429);
  limited.close();
});

test('donors: profile, consent, search privacy and compatibility', async () => {
  const seeker = await server.register({ phone: '+966500000011', name: 'مريم طالبة', group: 'A+', city: 'الرياض' });
  const donor = await server.register({ phone: '+966500000012', name: 'سالم متبرع', group: 'O-', city: 'الرياض' });
  const donorOtherCity = await server.register({ phone: '+966500000013', name: 'خالد متبرع', group: 'O-', city: 'جدة' });
  const donorIncompatible = await server.register({ phone: '+966500000014', name: 'نورة متبرعة', group: 'AB+', city: 'الرياض' });

  const me = await server.api('GET', '/donors/me', { token: donor.token });
  assert.equal(me.status, 200);
  assert.equal(me.json.is_available, true);

  const consent = await server.api('PUT', '/donors/me/consent', { token: donor.token, body: { availability_note: 'مسافر حتى الشهر القادم', last_donation_on: '2026-08-01' } });
  assert.equal(consent.status, 200);

  // Compatibility on: searching for A+ recipient should find O- donors, not AB+.
  const search = await server.api('GET', '/donors/search?blood_group=A%2B&city=الرياض', { token: seeker.token });
  assert.equal(search.status, 200);
  const ids = search.json.results.map((r) => r.donor_id);
  assert.ok(ids.includes(donor.id));
  assert.ok(!ids.includes(donorIncompatible.id));
  assert.ok(!ids.includes(donorOtherCity.id)); // different city
  const found = search.json.results.find((r) => r.donor_id === donor.id);
  assert.equal(found.first_name, 'سالم');
  assert.equal(found.phone, undefined); // phone is never exposed in search
  assert.equal(found.availability_note, 'مسافر حتى الشهر القادم');

  // City normalization: رياض matches الرياض.
  const normalized = await server.api('GET', '/donors/search?blood_group=A%2B&city=رياض', { token: seeker.token });
  assert.ok(normalized.json.results.some((r) => r.donor_id === donor.id));

  // Exact group only when compatible=false.
  const exact = await server.api('GET', '/donors/search?blood_group=A%2B&compatible=false', { token: seeker.token });
  assert.ok(!exact.json.results.some((r) => r.donor_id === donor.id));

  // Unavailable donors disappear from search.
  await server.api('PUT', '/donors/me/consent', { token: donor.token, body: { is_available: false } });
  const afterOff = await server.api('GET', '/donors/search?blood_group=A%2B&city=الرياض', { token: seeker.token });
  assert.ok(!afterOff.json.results.some((r) => r.donor_id === donor.id));
});

test('cases and requests: create, notify matching donors only, accept, chat, close', async () => {
  const seeker = await server.register({ phone: '+966500000021', name: 'هند طالبة', group: 'A+', city: 'الرياض' });
  const match = await server.register({ phone: '+966500000022', name: 'عمر متبرع', group: 'O-', city: 'الرياض' });
  const wrongGroup = await server.register({ phone: '+966500000023', name: 'ليلى متبرعة', group: 'AB+', city: 'الرياض' });
  const wrongCity = await server.register({ phone: '+966500000024', name: 'فهد متبرع', group: 'O-', city: 'جدة' });
  for (const user of [match, wrongGroup, wrongCity]) {
    await server.api('POST', '/devices', { token: user.token, body: { fcm_token: `token-${user.id}` } });
  }

  const created = await server.api('POST', '/cases', { token: seeker.token, body: { blood_group: 'A+', city: 'الرياض', urgency: 'critical', note: 'حالة تجريبية' } });
  assert.equal(created.status, 201);

  // Only the compatible donor in the same city is notified, with generic content.
  await new Promise((resolve) => setTimeout(resolve, 100));
  const sentTo = server.notifier.sent.map((n) => n.token);
  assert.deepEqual(sentTo, [`token-${match.id}`]);
  assert.ok(!JSON.stringify(server.notifier.sent).includes('حالة تجريبية'));

  const list = await server.api('GET', '/cases?city=الرياض', { token: seeker.token });
  assert.equal(list.json.results.length, 1);

  // Donor cannot be requested by self; requester flow works.
  const selfReq = await server.api('POST', '/requests', { token: match.token, body: { donor_id: match.id, message: 'مرحبا' } });
  assert.equal(selfReq.status, 400);

  const req1 = await server.api('POST', '/requests', { token: seeker.token, body: { donor_id: match.id, case_id: created.json.id, message: 'أحتاج تبرعاً اليوم' } });
  assert.equal(req1.status, 201);
  const dup = await server.api('POST', '/requests', { token: seeker.token, body: { donor_id: match.id, message: 'تكرار' } });
  assert.equal(dup.status, 409);

  const incoming = await server.api('GET', '/requests/incoming', { token: match.token });
  assert.equal(incoming.json.results.length, 1);
  assert.equal(incoming.json.results[0].requester_first_name, 'هند');

  const accepted = await server.api('POST', `/requests/${req1.json.id}/accept`, { token: match.token });
  assert.equal(accepted.status, 200);
  const conversationId = accepted.json.conversation_id;
  assert.ok(conversationId);

  // Chat: text messages, phone sharing is explicit and one-way.
  const msg = await server.api('POST', `/chat/conversations/${conversationId}/messages`, { token: seeker.token, body: { body: 'أهلاً، متى يناسبك؟' } });
  assert.equal(msg.status, 201);

  const before_ = await server.api('GET', '/chat/conversations', { token: seeker.token });
  assert.equal(before_.json.results[0].other_phone, null);
  await server.api('POST', `/chat/conversations/${conversationId}/share-phone`, { token: match.token });
  const afterShare = await server.api('GET', '/chat/conversations', { token: seeker.token });
  assert.equal(afterShare.json.results[0].other_phone, demoUsers ? '+966500000022' : null);

  // Closing the case closes its conversations.
  const closed = await server.api('POST', `/cases/${created.json.id}/close`, { token: seeker.token, body: { reason: 'fulfilled' } });
  assert.equal(closed.status, 200);
  const msgAfterClose = await server.api('POST', `/chat/conversations/${conversationId}/messages`, { token: seeker.token, body: { body: '؟' } });
  assert.equal(msgAfterClose.status, 409);
});

test('requests: decline, block and daily cap', async () => {
  const seeker = await server.register({ phone: '+966500000031', name: 'سارة طالبة', group: 'O-', city: 'الرياض' });
  const donor = await server.register({ phone: '+966500000032', name: 'ريم متبرعة', group: 'O-', city: 'الرياض' });

  const req1 = await server.api('POST', '/requests', { token: seeker.token, body: { donor_id: donor.id, message: 'أول طلب' } });
  const declined = await server.api('POST', `/requests/${req1.json.id}/decline`, { token: donor.token });
  assert.equal(declined.status, 200);

  // New request then block: blocked requester cannot request again.
  const req2 = await server.api('POST', '/requests', { token: seeker.token, body: { donor_id: donor.id, message: 'طلب ثانٍ' } });
  await server.api('POST', `/requests/${req2.json.id}/block`, { token: donor.token });
  const blockedReq = await server.api('POST', '/requests', { token: seeker.token, body: { donor_id: donor.id, message: 'طلب ثالث' } });
  assert.equal(blockedReq.status, 404); // donor_unavailable for a blocked pair

  // Daily cap (10): two were used above (declined + blocked count as requests made).
  for (let i = 0; i < 9; i++) {
    await server.api('POST', '/requests', { token: seeker.token, body: { donor_id: (await server.register({ phone: `+9665000001${30 + i}`, name: 'متبرع إضافي', group: 'O-', city: 'الرياض' })).id, message: 'طلب' } });
  }
  const extra = await server.register({ phone: '+966500000140', name: 'متبرع أخير', group: 'O-', city: 'الرياض' });
  const capped = await server.api('POST', '/requests', { token: seeker.token, body: { donor_id: extra.id, message: 'طلب' } });
  assert.equal(capped.status, 429);
});

test('cases: auto-expire closes case and its conversations', async () => {
  const server2 = await createTestServer({ CASE_TTL_HOURS: '0' });
  const seeker = await server2.register({ phone: '+966500000041', name: 'طالب', group: 'O-', city: 'الرياض' });
  const donor = await server2.register({ phone: '+966500000042', name: 'متبرع', group: 'O-', city: 'الرياض' });
  const created = await server2.api('POST', '/cases', { token: seeker.token, body: { blood_group: 'O-', city: 'الرياض', urgency: 'normal' } });
  assert.equal(created.status, 201);
  // TTL of 0 hours means the case is already expired on the next read and sweep.
  const list = await server2.api('GET', '/cases?city=الرياض', { token: seeker.token });
  assert.equal(list.json.results.length, 0);
  // Re-open it for the conversation-close check, then run the sweep.
  await server2.db.query(`UPDATE cases SET status = 'open', expires_at = now() - interval '1 hour' WHERE id = $1`, [created.json.id]);
  const req1 = await server2.api('POST', '/requests', { token: seeker.token, body: { donor_id: donor.id, message: 'مرحبا' } });
  assert.equal(req1.status, 201);
  const accepted = await server2.api('POST', `/requests/${req1.json.id}/accept`, { token: donor.token });
  assert.equal(accepted.status, 200);
  await server2.db.query(`UPDATE contact_requests SET case_id = $1 WHERE id = $2`, [created.json.id, req1.json.id]);
  await server2.db.query(`UPDATE conversations SET case_id = $1 WHERE id = $2`, [created.json.id, accepted.json.conversation_id]);
  await expireOpenCases(server2.db);
  const convs = await server2.api('GET', '/chat/conversations', { token: donor.token });
  assert.equal(convs.json.results[0].status, 'closed');
  server2.close();
});

test('cases: daily creation cap returns 429', async () => {
  const server3 = await createTestServer();
  const seeker = await server3.register({ phone: '+966500000051', name: 'طالب', group: 'O-', city: 'الرياض' });
  for (let i = 0; i < 5; i++) {
    const r = await server3.api('POST', '/cases', { token: seeker.token, body: { blood_group: 'O-', city: 'الرياض', urgency: 'normal' } });
    assert.equal(r.status, 201);
  }
  const capped = await server3.api('POST', '/cases', { token: seeker.token, body: { blood_group: 'O-', city: 'الرياض', urgency: 'normal' } });
  assert.equal(capped.status, 429);
  assert.equal(capped.json.error, 'daily_case_cap');
  server3.close();
});

test('chat: message rate limit returns 429', async () => {
  const server4 = await createTestServer({ CHAT_RATE_MAX: '2', CHAT_RATE_WINDOW_SEC: '60' });
  const seeker = await server4.register({ phone: '+966500000061', name: 'طالب', group: 'O-', city: 'الرياض' });
  const donor = await server4.register({ phone: '+966500000062', name: 'متبرع', group: 'O-', city: 'الرياض' });
  const req1 = await server4.api('POST', '/requests', { token: seeker.token, body: { donor_id: donor.id, message: 'مرحبا' } });
  const accepted = await server4.api('POST', `/requests/${req1.json.id}/accept`, { token: donor.token });
  const conv = accepted.json.conversation_id;
  for (let i = 0; i < 2; i++) {
    const ok = await server4.api('POST', `/chat/conversations/${conv}/messages`, { token: seeker.token, body: { body: `رسالة ${i}` } });
    assert.equal(ok.status, 201);
  }
  const limited = await server4.api('POST', `/chat/conversations/${conv}/messages`, { token: seeker.token, body: { body: 'رسالة ثالثة' } });
  assert.equal(limited.status, 429);
  assert.equal(limited.json.error, 'rate_limited');
  // The other party has a separate allowance.
  const donorOk = await server4.api('POST', `/chat/conversations/${conv}/messages`, { token: donor.token, body: { body: 'رد' } });
  assert.equal(donorOk.status, 201);
  server4.close();
});
