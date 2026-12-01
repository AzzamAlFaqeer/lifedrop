// Development server on pg-mem (no PostgreSQL install needed) with seed data.
// For local UI work only; production runs src/server.js against PostgreSQL.
import http from 'node:http';
import { newDb } from 'pg-mem';
import { loadConfig } from './config.js';
import { runMigrations } from './migrate.js';
import { createApp } from './app.js';
import { attachWebSocket } from './ws.js';
import { createNotifier } from './lib/notify.js';
import { seedDemo } from './lib/seed-data.js';

const config = loadConfig({ NODE_ENV: 'development', ...process.env });
const mem = newDb();
const pool = new (mem.adapters.createPg().Pool)();
const db = { query: (text, params) => pool.query(text, params), end: () => pool.end() };
await runMigrations(db);
await seedDemo(db);

const notifier = createNotifier(config, { db });
const sockets = new Map();
const app = createApp({ db, config, notifier, sockets });
const server = http.createServer(app);
attachWebSocket(server, { db, config, sockets });
server.listen(config.port, () => console.log(`lifedrop dev api (in-memory) on :${config.port}`));
