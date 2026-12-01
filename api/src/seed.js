// Demo seed with clearly synthetic data only (never real donor data).
// Enable explicitly: ALLOW_SEED=1 node src/seed.js
import bcrypt from 'bcryptjs';
import { loadConfig } from './config.js';
import { createDb } from './db.js';
import { runMigrations } from './migrate.js';
import { normalizeCity } from './lib/city.js';
import { newId } from './lib/tokens.js';

const config = loadConfig();
if (!config.allowSeed) {
  console.error('refusing to seed without ALLOW_SEED=1');
  process.exit(1);
}

const db = createDb(config);
await runMigrations(db);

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
console.log(`seeded ${donors.length} synthetic donors (password: password123)`);
await db.end();
