import { compatibleDonorGroups } from './blood.js';
import { withinContactHours } from './notify.js';
import { newId } from './tokens.js';

// Targeted emergency notifications. A case alerts only donors who:
// - can donate to the needed blood group (search aid, not medical clearance),
// - are in the same city (normalized match),
// - are currently available and have not blocked / been blocked by the creator,
// - are within their contact hours, unless the case is critical and they
//   opted into "critical alerts anytime",
// - have not exceeded the weekly notification cap.
// Push content stays generic: no patient name, no medical details.
export async function notifyCaseDonors({ db, config, notifier, caseRow }) {
  const groups = compatibleDonorGroups(caseRow.blood_group);
  const { rows: donors } = await db.query(
    `SELECT u.id, c.urgent_anytime, c.contact_from, c.contact_to
     FROM users u
     JOIN consent_settings c ON c.user_id = u.id
     LEFT JOIN blocks b ON (b.blocker_id = u.id AND b.blocked_id = $3) OR (b.blocker_id = $3 AND b.blocked_id = u.id)
     WHERE u.blood_group = ANY($1) AND u.city_norm = $2 AND c.is_available AND u.id <> $3 AND b.blocker_id IS NULL`,
    [groups, caseRow.city_norm, caseRow.creator_id]
  );
  const { rows: recentCounts } = donors.length
    ? await db.query(
        `SELECT n.donor_id, COUNT(*)::int AS count FROM notification_log n
         WHERE n.donor_id = ANY($1) AND n.sent_at > now() - interval '7 days' GROUP BY n.donor_id`,
        [donors.map((d) => d.id)]
      )
    : { rows: [] };
  const countById = new Map(recentCounts.map((r) => [r.donor_id, r.count]));
  let notified = 0;
  for (const donor of donors) {
    if ((countById.get(donor.id) || 0) >= config.notifyWeeklyCap) continue;
    const withinHours = withinContactHours(donor, config.localOffsetHours);
    const allowed = withinHours || (caseRow.urgency === 'critical' && donor.urgent_anytime);
    if (!allowed) continue;
    const { rows: devices } = await db.query('SELECT fcm_token FROM devices WHERE user_id = $1', [donor.id]);
    for (const device of devices) {
      await notifier.send({
        token: device.fcm_token,
        title: 'حالة تحتاج فصيلتك في منطقتك',
        body: 'افتح التطبيق لعرض التفاصيل',
        data: { case_id: caseRow.id, kind: 'urgent_case' },
      });
    }
    await db.query('INSERT INTO notification_log (id, donor_id, case_id) VALUES ($1, $2, $3)', [newId(), donor.id, caseRow.id]);
    notified += 1;
  }
  return notified;
}
