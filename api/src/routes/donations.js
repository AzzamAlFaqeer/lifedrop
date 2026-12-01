import { Router } from 'express';
import { wrapAsync } from '../lib/async-handler.js';
import { z } from 'zod';
import { newId } from '../lib/tokens.js';
import { BADGES, awardDonationBadges } from '../lib/badges.js';
import { requireAuth } from '../middleware/auth.js';

const donationSchema = z.object({
  donated_on: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
  kind: z.enum(['whole_blood', 'plasma', 'platelets']).default('whole_blood'),
  note: z.string().trim().max(140).nullable().optional(),
});

function toDateOnly(value) {
  if (value instanceof Date) return value.toISOString().slice(0, 10);
  return String(value).slice(0, 10);
}

function addDays(dateOnly, days) {
  const date = new Date(`${dateOnly}T00:00:00Z`);
  date.setUTCDate(date.getUTCDate() + days);
  return date.toISOString().slice(0, 10);
}

export function donationRoutes({ db, config }) {
  const router = wrapAsync(Router());
  router.use(requireAuth(config));

  // Self-reported donation record. A personal log only; it never feeds a
  // medical eligibility judgement.
  router.post('/', async (req, res) => {
    const parsed = donationSchema.safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input', details: parsed.error.issues });
    const { donated_on, kind, note } = parsed.data;
    const today = new Date().toISOString().slice(0, 10);
    if (donated_on > today) return res.status(400).json({ error: 'future_date' });

    const id = newId();
    await db.query(
      'INSERT INTO donations (id, user_id, donated_on, kind, note) VALUES ($1, $2, $3, $4, $5)',
      [id, req.userId, donated_on, kind, note ?? null]
    );
    await db.query(
      `UPDATE consent_settings SET last_donation_on = $2, updated_at = now()
       WHERE user_id = $1 AND (last_donation_on IS NULL OR last_donation_on < $2)`,
      [req.userId, donated_on]
    );
    const awarded = await awardDonationBadges(db, req.userId);
    res.status(201).json({ id, badges_awarded: awarded });
  });

  router.get('/', async (req, res) => {
    const { rows } = await db.query(
      'SELECT id, donated_on, kind, note, created_at FROM donations WHERE user_id = $1 ORDER BY donated_on DESC LIMIT 100',
      [req.userId]
    );
    res.json({ results: rows.map((row) => ({ ...row, donated_on: toDateOnly(row.donated_on) })) });
  });

  router.delete('/:id', async (req, res) => {
    const { rowCount } = await db.query('DELETE FROM donations WHERE id = $1 AND user_id = $2', [req.params.id, req.userId]);
    if (!rowCount) return res.status(404).json({ error: 'not_found' });
    res.status(204).end();
  });

  // Earned badges plus progress toward the next donation-count milestone.
  router.get('/badges', async (req, res) => {
    const [{ rows: earnedRows }, { rows: countRows }] = await Promise.all([
      db.query('SELECT badge_key, awarded_at FROM user_badges WHERE user_id = $1 ORDER BY awarded_at', [req.userId]),
      db.query('SELECT COUNT(*)::int AS count FROM donations WHERE user_id = $1', [req.userId]),
    ]);
    const count = countRows[0].count;
    const next = BADGES.find((badge) => badge.threshold != null && count < badge.threshold);
    res.json({
      donation_count: count,
      earned: earnedRows.map((row) => ({ key: row.badge_key, awarded_at: row.awarded_at })),
      next_milestone: next ? { key: next.key, threshold: next.threshold, remaining: next.threshold - count } : null,
      catalog: BADGES,
    });
  });

  // Personal reminder derived from the user's own interval and last logged
  // donation. A personal reminder only, not medical clearance.
  router.get('/reminder', async (req, res) => {
    const { rows } = await db.query(
      `SELECT last_donation_on, reminder_interval_days
       FROM consent_settings WHERE user_id = $1`,
      [req.userId]
    );
    const settings = rows[0];
    if (!settings || !settings.reminder_interval_days || !settings.last_donation_on) {
      return res.json({ enabled: false });
    }
    const lastOn = toDateOnly(settings.last_donation_on);
    const nextOn = addDays(lastOn, settings.reminder_interval_days);
    const today = new Date().toISOString().slice(0, 10);
    const daysLeft = Math.round((new Date(`${nextOn}T00:00:00Z`) - new Date(`${today}T00:00:00Z`)) / 86400000);
    res.json({
      enabled: true,
      interval_days: settings.reminder_interval_days,
      last_donation_on: lastOn,
      next_on: nextOn,
      days_left: daysLeft,
      due: daysLeft <= 0,
    });
  });

  return router;
}
