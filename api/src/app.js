import express from 'express';
import cors from 'cors';
import { authRoutes } from './routes/auth.js';
import { donorRoutes } from './routes/donors.js';
import { caseRoutes } from './routes/cases.js';
import { requestRoutes } from './routes/requests.js';
import { chatRoutes } from './routes/chat.js';
import { donationRoutes } from './routes/donations.js';
import { reportRoutes } from './routes/reports.js';
import { deviceRoutes } from './routes/devices.js';
import { blockRoutes } from './routes/blocks.js';
import { createRateLimiter } from './lib/ratelimit.js';

export function createApp({ db, config, notifier, sockets }) {
  const app = express();
  app.disable('x-powered-by');
  app.use(express.json({ limit: '64kb' }));
  if (config.corsOrigins.length) {
    app.use(cors({ origin: config.corsOrigins }));
  } else if (config.nodeEnv !== 'production') {
    app.use(cors());
  }
  const limiter = createRateLimiter();

  app.get('/health', async (req, res) => {
    await db.query('SELECT 1');
    res.json({ ok: true });
  });

  app.use('/auth', authRoutes({ db, config, limiter }));
  app.use('/donors', donorRoutes({ db, config }));
  app.use('/cases', caseRoutes({ db, config, notifier }));
  app.use('/requests', requestRoutes({ db, config, notifier }));
  app.use('/chat', chatRoutes({ db, config, limiter, sockets, notifier }));
  app.use('/donations', donationRoutes({ db, config }));
  app.use('/reports', reportRoutes({ db, config }));
  app.use('/devices', deviceRoutes({ db, config }));
  app.use('/blocks', blockRoutes({ db, config }));

  // Consistent error shape; nothing internal leaks.
  // eslint-disable-next-line no-unused-vars
  app.use((error, req, res, next) => {
    if (error?.type === 'entity.parse.failed') return res.status(400).json({ error: 'invalid_json' });
    res.status(500).json({ error: 'internal_error' });
  });
  return app;
}
