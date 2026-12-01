import { Router } from 'express';
import { wrapAsync } from '../lib/async-handler.js';
import { z } from 'zod';
import { newId } from '../lib/tokens.js';
import { requireAuth } from '../middleware/auth.js';

// Device push-token registration. One row per device token; the token is
// global-unique, so a token that moves accounts (app reinstall, sign-out on a
// shared phone) follows the latest registration. Push sends stay generic.
export function deviceRoutes({ db, config }) {
  const router = Router();
  router.use(requireAuth(config));

  router.post('/', async (req, res) => {
    const parsed = z.object({
      token: z.string().min(10).max(512).optional(),
      fcm_token: z.string().min(10).max(512).optional(),
      platform: z.enum(['android', 'ios', 'web']).optional(),
    }).refine((v) => v.token || v.fcm_token, { message: 'token_required' }).safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input' });
    const token = parsed.data.token || parsed.data.fcm_token;
    await db.query(
      'INSERT INTO devices (id, user_id, fcm_token, platform, updated_at) VALUES ($1, $2, $3, $4, now()) ' +
      'ON CONFLICT (fcm_token) DO UPDATE SET user_id = $2, platform = $4, updated_at = now()',
      [newId(), req.userId, token, parsed.data.platform || 'android']
    );
    res.status(201).json({ ok: true });
  });

  router.delete('/:token', async (req, res) => {
    await db.query('DELETE FROM devices WHERE user_id = $1 AND fcm_token = $2', [req.userId, req.params.token]);
    res.json({ ok: true });
  });

  return wrapAsync(router);
}
