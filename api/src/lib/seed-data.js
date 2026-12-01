// Demo seed with clearly synthetic data only (never real donor data).
import bcrypt from 'bcryptjs';
import { normalizeCity } from './city.js';
import { newId } from './tokens.js';
import { awardDonationBadges } from './badges.js';

export const SEED_MODERATOR_PHONE = '+966500000099';

export async function seedDemo(db) {
  const passwordHash = await bcrypt.hash('password123', 10);
  const donors = [
    ['متبرع تجريبي ١', 'O-', 'الرياض'],
    ['متبرع تجريبي ٢', 'A+', 'الرياض'],
    ['متبرع تجريبي ٣', 'B+', 'جدة'],
    ['متبرع تجريبي ٤', 'O+', 'الدمام'],
    ['متبرع تجريبي ٥', 'AB-', 'الرياض'],
  ];
  let index = 0;
  let firstDonorId = null;
  for (const [name, group, city] of donors) {
    index += 1;
    const id = newId();
    if (index === 1) firstDonorId = id;
    await db.query(
      'INSERT INTO users (id, phone, password_hash, display_name, blood_group, city, city_norm) VALUES ($1, $2, $3, $4, $5, $6, $7) ON CONFLICT (phone) DO NOTHING',
      [id, `+96650000000${index}`, passwordHash, name, group, city, normalizeCity(city)]
    );
    await db.query('INSERT INTO consent_settings (user_id) VALUES ($1) ON CONFLICT (user_id) DO NOTHING', [id]);
  }

  // Demo donation history and reminder for the first donor.
  const donations = [
    ['2025-06-01', 'whole_blood', 'تبرع في مستشفى الملك فهد'],
    ['2025-09-01', 'whole_blood', null],
    ['2025-11-20', 'platelets', null],
  ];
  for (const [donatedOn, kind, note] of donations) {
    await db.query('INSERT INTO donations (id, user_id, donated_on, kind, note) VALUES ($1, $2, $3, $4, $5)', [
      newId(), firstDonorId, donatedOn, kind, note,
    ]);
  }
  await db.query(
    'UPDATE consent_settings SET last_donation_on = $2, reminder_interval_days = 90 WHERE user_id = $1',
    [firstDonorId, '2025-11-20']
  );
  await awardDonationBadges(db, firstDonorId);

  // Synthetic moderator account for the reports inbox.
  const moderatorId = newId();
  await db.query(
    'INSERT INTO users (id, phone, password_hash, display_name, blood_group, city, city_norm, is_moderator) VALUES ($1, $2, $3, $4, $5, $6, $7, true) ON CONFLICT (phone) DO NOTHING',
    [moderatorId, SEED_MODERATOR_PHONE, passwordHash, 'مشرف تجريبي', 'O+', 'الرياض', normalizeCity('الرياض')]
  );
  await db.query('INSERT INTO consent_settings (user_id) VALUES ($1) ON CONFLICT (user_id) DO NOTHING', [moderatorId]);

  return donors.length;
}
