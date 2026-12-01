import http from 'node:http';
import { loadConfig } from './config.js';
import { createDb } from './db.js';
import { runMigrations } from './migrate.js';
import { createApp } from './app.js';
import { createNotifier } from './lib/notify.js';
import { attachWebSocket } from './ws.js';

const config = loadConfig();
const db = createDb(config);
const notifier = createNotifier(config, { db });
const sockets = new Map();

await runMigrations(db);

import { expireOpenCases } from './lib/cases-lifecycle.js';
const expireCases = () => expireOpenCases(db);
await expireCases();
setInterval(() => expireCases().catch(() => {}), 10 * 60 * 1000).unref();

const app = createApp({ db, config, notifier, sockets });
const server = http.createServer(app);
attachWebSocket(server, { db, config, sockets });

server.listen(config.port, () => {
  console.log(`lifedrop api listening on :${config.port} (notifier: ${notifier.kind})`);
});
