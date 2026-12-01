import { Router } from 'express';
import { wrapAsync } from '../lib/async-handler.js';
import { z } from 'zod';
import { BLOOD_GROUPS } from '../lib/blood.js';
import { isValidCity, normalizeCity } from '../lib/city.js';
import { newId } from '../lib/tokens.js';
import { notifyCaseDonors } from '../lib/targeting.js';
import { requireAuth } from '../middleware/auth.js';

const URGENCIES = ['normal', 'urgent', 'critical'];

const createSchema = z.object({
  blood_group: z.enum(BLOOD_GROUPS),
  city: z.string().refine(isValidCity, 'invalid city'),
  urgency: z.enum(URGENCIES),
  note: z.string().trim().max(280).optional(),
});

export function caseRoutes({ db, config, notifier }) {
  const router = wrapAsync(Router());
  router.use(requireAuth(config));

  router.post('/', async (req, res) => {
    const parsed = createSchema.safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input', details: parsed.error.issues });
    const { rows: capRows } = await db.query(
      "SELECT COUNT(*)::int AS count FROM cases WHERE creator_id = $1 AND created_at > now() - interval '1 day'",
      [req.userId]
    );
    if (capRows[0].count >= config.caseDailyCap) return res.status(429).json({ error: 'daily_case_cap' });
    const id = newId();
    const expiresAt = new Date(Date.now() + config.caseTtlHours * 3600 * 1000);
    const { blood_group, city, urgency, note } = parsed.data;
    await db.query(
      'INSERT INTO cases (id, creator_id, blood_group, city, city_norm, urgency, note, expires_at) VALUES ($1, $2, $3, $4, $5, $6, $7, $8)',
      [id, req.userId, blood_group, city.trim(), normalizeCity(city), urgency, note || null, expiresAt]
    );
    res.status(201).json({ id, expires_at: expiresAt.toISOString() });
    // Fan-out happens after the response; failures must not break case creation.
    if (urgency !== 'normal') {
      const caseRow = { id, creator_id: req.userId, blood_group, city_norm: normalizeCity(city), urgency };
      notifyCaseDonors({ db, config, notifier, caseRow }).catch(() => {});
    }
  });

  router.get('/', async (req, res) => {
    const parsed = z.object({
      city: z.string().refine(isValidCity, 'invalid city').optional(),
      blood_group: z.enum(BLOOD_GROUPS).optional(),
    }).safeParse(req.query);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input', details: parsed.error.issues });
    const values = [];
    let where = `c.status = 'open' AND c.expires_at > now()`;
    if (parsed.data.city) {
      values.push(normalizeCity(parsed.data.city));
      where += ` AND c.city_norm = $${values.length}`;
    }
    if (parsed.data.blood_group) {
      values.push(parsed.data.blood_group);
      where += ` AND c.blood_group = $${values.length}`;
    }
    const { rows } = await db.query(
      `SELECT c.id, c.blood_group, c.city, c.urgency, c.note, c.created_at, c.expires_at,
              COUNT(r.id)::int AS response_count
       FROM cases c LEFT JOIN contact_requests r ON r.case_id = c.id
       WHERE ${where} GROUP BY c.id, c.blood_group, c.city, c.urgency, c.note, c.created_at, c.expires_at ORDER BY c.created_at DESC LIMIT 50`,
      values
    );
    res.json({ results: rows });
  });

  router.get('/mine', async (req, res) => {
    const { rows } = await db.query(
      'SELECT id, blood_group, city, urgency, note, status, created_at, expires_at, close_reason FROM cases WHERE creator_id = $1 ORDER BY created_at DESC LIMIT 50',
      [req.userId]
    );
    res.json({ results: rows });
  });

  router.post('/:id/close', async (req, res) => {
    const parsed = z.object({ reason: z.enum(['fulfilled', 'closed']) }).safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input' });
    const { rowCount } = await db.query(
      `UPDATE cases SET status = $1, closed_at = now(), close_reason = $1 WHERE id = $2 AND creator_id = $3 AND status = 'open'`,
      [parsed.data.reason, req.params.id, req.userId]
    );
    if (!rowCount) return res.status(404).json({ error: 'not_found' });
    // Conversations tied to this case end with it.
    await db.query(`UPDATE conversations SET status = 'closed', closed_at = now() WHERE case_id = $1 AND status = 'open'`, [req.params.id]);
    res.json({ ok: true });
  });

  return router;
}
