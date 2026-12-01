// Seeds synthetic demo donors. Enable explicitly: ALLOW_SEED=1 npm run seed
import { loadConfig } from './config.js';
import { createDb } from './db.js';
import { runMigrations } from './migrate.js';
import { seedDemo } from './lib/seed-data.js';

const config = loadConfig();
if (!config.allowSeed) {
  console.error('refusing to seed without ALLOW_SEED=1');
  process.exit(1);
}

const db = createDb(config);
await runMigrations(db);
const count = await seedDemo(db);
console.log(`seeded ${count} synthetic donors (password: password123)`);
await db.end();
