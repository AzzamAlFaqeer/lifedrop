// Demo seed with clearly synthetic data only (never real donor data).
import bcrypt from 'bcryptjs';
import { normalizeCity } from './city.js';
import { newId } from './tokens.js';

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
  for (const [name, group, city] of donors) {
    index += 1;
    const id = newId();
    await db.query(
      'INSERT INTO users (id, phone, password_hash, display_name, blood_group, city, city_norm) VALUES ($1, $2, $3, $4, $5, $6, $7) ON CONFLICT (phone) DO NOTHING',
      [id, `+96650000000${index}`, passwordHash, name, group, city, normalizeCity(city)]
    );
    await db.query('INSERT INTO consent_settings (user_id) VALUES ($1) ON CONFLICT (user_id) DO NOTHING', [id]);
  }
  return donors.length;
}
