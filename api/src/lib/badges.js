// Badge rules: milestones over self-reported donation counts and first
// accepted contact request. Purely motivational; no medical meaning.

export const BADGES = [
  { key: 'first_drop', name_ar: 'القطرة الأولى', description_ar: 'سجّل أول تبرع لك', threshold: 1 },
  { key: 'regular', name_ar: 'متبرع منتظم', description_ar: 'سجّل ٥ تبرعات', threshold: 5 },
  { key: 'committed', name_ar: 'متبرع ملتزم', description_ar: 'سجّل ١٠ تبرعات', threshold: 10 },
  { key: 'hero', name_ar: 'بطل الحياة', description_ar: 'سجّل ٢٥ تبرعًا', threshold: 25 },
  { key: 'legend', name_ar: 'أسطورة العطاء', description_ar: 'سجّل ٥٠ تبرعًا', threshold: 50 },
  { key: 'first_accept', name_ar: 'أول استجابة', description_ar: 'اقبل أول طلب تواصل', threshold: null },
];

export const BADGE_BY_KEY = new Map(BADGES.map((badge) => [badge.key, badge]));

// Badges earned at a given donation count.
export function donationBadgesFor(count) {
  return BADGES.filter((badge) => badge.threshold != null && count >= badge.threshold).map((badge) => badge.key);
}

// Inserts any newly earned donation-count badges. Returns the awarded keys.
export async function awardDonationBadges(db, userId) {
  const { rows } = await db.query('SELECT COUNT(*)::int AS count FROM donations WHERE user_id = $1', [userId]);
  const earned = donationBadgesFor(rows[0].count);
  const awarded = [];
  for (const key of earned) {
    const { rowCount } = await db.query(
      'INSERT INTO user_badges (user_id, badge_key) VALUES ($1, $2) ON CONFLICT DO NOTHING',
      [userId, key]
    );
    if (rowCount === 1) awarded.push(key);
  }
  return awarded;
}

// Awards the one-time first-accept badge. Returns true when newly awarded.
export async function awardFirstAcceptBadge(db, userId) {
  const { rowCount } = await db.query(
    'INSERT INTO user_badges (user_id, badge_key) VALUES ($1, $2) ON CONFLICT DO NOTHING',
    [userId, 'first_accept']
  );
  return rowCount === 1;
}
