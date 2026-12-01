import { Router } from 'express';
import { wrapAsync } from '../lib/async-handler.js';
import bcrypt from 'bcryptjs';
import { z } from 'zod';
import { BLOOD_GROUPS } from '../lib/blood.js';
import { isValidCity, normalizeCity } from '../lib/city.js';
import { requireAuth } from '../middleware/auth.js';
import { generateRefreshToken, hashRefreshToken, newId, refreshExpiry, signAccessToken } from '../lib/tokens.js';

const phoneSchema = z.string().regex(/^\+?[0-9]{8,15}$/, 'invalid phone');
const registerSchema = z.object({
  phone: phoneSchema,
  password: z.string().min(8).max(128),
  display_name: z.string().trim().min(1).max(60),
  blood_group: z.enum(BLOOD_GROUPS),
  city: z.string().refine(isValidCity, 'invalid city'),
});

function normalizePhone(phone) {
  return phone.replace(/[\s-]/g, '').replace(/^00/, '+');
}

async function issueTokens(db, config, userId) {
  const access = signAccessToken(config, userId);
  const refresh = generateRefreshToken();
  await db.query(
    'INSERT INTO refresh_tokens (id, user_id, token_hash, expires_at) VALUES ($1, $2, $3, $4)',
    [newId(), userId, hashRefreshToken(refresh), refreshExpiry(config)]
  );
  return { access_token: access, refresh_token: refresh, token_type: 'Bearer', expires_in: config.accessTtlSec };
}

export function authRoutes({ db, config, limiter }) {
  const router = wrapAsync(Router());

  router.post('/register', async (req, res) => {
    const key = `register:${req.ip}`;
    if (!limiter.allow(key, config.authRateMax, config.authRateWindowSec)) {
      return res.status(429).json({ error: 'rate_limited' });
    }
    const parsed = registerSchema.safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input', details: parsed.error.issues });
    const { phone, password, display_name, blood_group, city } = parsed.data;
    const id = newId();
    const hash = await bcrypt.hash(password, 10);
    try {
      await db.query(
        'INSERT INTO users (id, phone, password_hash, display_name, blood_group, city, city_norm) VALUES ($1, $2, $3, $4, $5, $6, $7)',
        [id, normalizePhone(phone), hash, display_name, blood_group, city.trim(), normalizeCity(city)]
      );
      await db.query('INSERT INTO consent_settings (user_id) VALUES ($1)', [id]);
    } catch (error) {
      if (String(error.message).includes('unique')) return res.status(409).json({ error: 'phone_taken' });
      throw error;
    }
    res.status(201).json(await issueTokens(db, config, id));
  });

  router.post('/login', async (req, res) => {
    const parsed = z.object({ phone: phoneSchema, password: z.string().min(1).max(128) }).safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input' });
    const phone = normalizePhone(parsed.data.phone);
    const key = `login:${req.ip}:${phone}`;
    if (!limiter.allow(key, config.authRateMax, config.authRateWindowSec)) {
      return res.status(429).json({ error: 'rate_limited' });
    }
    const { rows } = await db.query('SELECT id, password_hash FROM users WHERE phone = $1', [phone]);
    const user = rows[0];
    const ok = user && (await bcrypt.compare(parsed.data.password, user.password_hash));
    if (!ok) return res.status(401).json({ error: 'invalid_credentials' });
    res.json(await issueTokens(db, config, user.id));
  });

  router.post('/refresh', async (req, res) => {
    const parsed = z.object({ refresh_token: z.string().min(10) }).safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input' });
    const hash = hashRefreshToken(parsed.data.refresh_token);
    const { rows } = await db.query(
      'SELECT id, user_id FROM refresh_tokens WHERE token_hash = $1 AND revoked_at IS NULL AND expires_at > now()',
      [hash]
    );
    const existing = rows[0];
    if (!existing) return res.status(401).json({ error: 'invalid_refresh_token' });
    await db.query('UPDATE refresh_tokens SET revoked_at = now() WHERE id = $1', [existing.id]);
    res.json(await issueTokens(db, config, existing.user_id));
  });

  router.post('/logout', async (req, res) => {
    const parsed = z.object({ refresh_token: z.string().min(10) }).safeParse(req.body);
    if (parsed.success) {
      await db.query('UPDATE refresh_tokens SET revoked_at = now() WHERE token_hash = $1', [hashRefreshToken(parsed.data.refresh_token)]);
    }
    res.status(204).end();
  });

  // Self-service account management. Both need the current password, so a
  // stolen access token alone cannot lock the owner out or erase the account.
  const auth = requireAuth(config);
  const passwordCheck = async (req, res, password) => {
    const key = `pwcheck:${req.userId}`;
    if (!limiter.allow(key, config.authRateMax, config.authRateWindowSec)) {
      res.status(429).json({ error: 'rate_limited' });
      return false;
    }
    const { rows } = await db.query('SELECT password_hash FROM users WHERE id = $1', [req.userId]);
    if (!rows[0] || !(await bcrypt.compare(password, rows[0].password_hash))) {
      res.status(403).json({ error: 'wrong_password' });
      return false;
    }
    return true;
  };

  router.post('/change-password', auth, async (req, res) => {
    const parsed = z.object({
      current_password: z.string().min(1).max(128),
      new_password: z.string().min(8).max(128),
    }).safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input' });
    if (parsed.data.current_password === parsed.data.new_password) {
      return res.status(400).json({ error: 'same_password' });
    }
    if (!(await passwordCheck(req, res, parsed.data.current_password))) return;
    const hash = await bcrypt.hash(parsed.data.new_password, 10);
    await db.query('UPDATE users SET password_hash = $1 WHERE id = $2', [hash, req.userId]);
    // Every other session must sign in again with the new password.
    await db.query('UPDATE refresh_tokens SET revoked_at = now() WHERE user_id = $1 AND revoked_at IS NULL', [req.userId]);
    res.json(await issueTokens(db, config, req.userId));
  });

  // Permanent deletion. Every table references users with ON DELETE CASCADE,
  // so profile, consent, devices, cases, requests, chats, donations and
  // reports filed by or about the user are removed with the row.
  router.delete('/account', auth, async (req, res) => {
    const parsed = z.object({ password: z.string().min(1).max(128) }).safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input' });
    if (!(await passwordCheck(req, res, parsed.data.password))) return;
    await db.query('DELETE FROM users WHERE id = $1', [req.userId]);
    res.status(204).end();
  });

  return router;
}
