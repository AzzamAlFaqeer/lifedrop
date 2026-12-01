import { Router } from 'express';
import { wrapAsync } from '../lib/async-handler.js';
import { z } from 'zod';
import { BLOOD_GROUPS, compatibleDonorGroups } from '../lib/blood.js';
import { isValidCity, normalizeCity } from '../lib/city.js';
import { newId } from '../lib/tokens.js';
import { requireAuth } from '../middleware/auth.js';

const timeSchema = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/).nullable().optional();
const consentSchema = z.object({
  channel_call: z.boolean().optional(),
  channel_whatsapp: z.boolean().optional(),
  channel_sms: z.boolean().optional(),
  contact_from: timeSchema,
  contact_to: timeSchema,
  urgent_anytime: z.boolean().optional(),
  is_available: z.boolean().optional(),
  availability_note: z.string().trim().max(140).nullable().optional(),
  last_donation_on: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).nullable().optional(),
  reminder_interval_days: z.number().int().min(1).max(365).nullable().optional(),
});

const profileSchema = z.object({
  display_name: z.string().trim().min(1).max(60).optional(),
  blood_group: z.enum(BLOOD_GROUPS).optional(),
  city: z.string().refine(isValidCity, 'invalid city').optional(),
  lat: z.number().min(-90).max(90).nullable().optional(),
  lng: z.number().min(-180).max(180).nullable().optional(),
});

function firstName(displayName) {
  return displayName.trim().split(/\s+/)[0];
}

export function donorRoutes({ db, config }) {
  const router = wrapAsync(Router());
  router.use(requireAuth(config));

  router.get('/me', async (req, res) => {
    const { rows } = await db.query(
      `SELECT u.id, u.phone, u.display_name, u.blood_group, u.city, u.lat, u.lng, u.is_moderator,
              c.channel_call, c.channel_whatsapp, c.channel_sms, c.contact_from, c.contact_to,
              c.urgent_anytime, c.is_available, c.availability_note, c.last_donation_on,
              c.reminder_interval_days
       FROM users u JOIN consent_settings c ON c.user_id = u.id WHERE u.id = $1`,
      [req.userId]
    );
    if (!rows[0]) return res.status(404).json({ error: 'not_found' });
    res.json(rows[0]);
  });

  router.put('/me', async (req, res) => {
    const parsed = profileSchema.safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input', details: parsed.error.issues });
    const updates = parsed.data;
    const sets = [];
    const values = [];
    for (const [key, value] of Object.entries(updates)) {
      values.push(key === 'city' ? String(value).trim() : value);
      sets.push(`${key} = $${values.length}`);
      if (key === 'city') {
        values.push(normalizeCity(value));
        sets.push(`city_norm = $${values.length}`);
      }
    }
    if (!sets.length) return res.status(400).json({ error: 'invalid_input' });
    values.push(req.userId);
    await db.query(`UPDATE users SET ${sets.join(', ')} WHERE id = $${values.length}`, values);
    res.json({ ok: true });
  });

  router.put('/me/consent', async (req, res) => {
    const parsed = consentSchema.safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input', details: parsed.error.issues });
    const updates = parsed.data;
    const sets = [];
    const values = [];
    for (const [key, value] of Object.entries(updates)) {
      values.push(value);
      sets.push(`${key} = $${values.length}`);
    }
    if (!sets.length) return res.status(400).json({ error: 'invalid_input' });
    values.push(req.userId);
    await db.query(`UPDATE consent_settings SET ${sets.join(', ')}, updated_at = now() WHERE user_id = $${values.length}`, values);
    res.json({ ok: true });
  });

  // Donor search. Returns only first name, blood group, city and approximate
  // distance: never a phone number or an exact address. Blood-group matching
  // is a search aid, not medical clearance.
  router.get('/search', async (req, res) => {
    const query = z.object({
      blood_group: z.enum(BLOOD_GROUPS),
      city: z.string().refine(isValidCity, 'invalid city').optional(),
      compatible: z.enum(['true', 'false']).optional(),
    }).safeParse(req.query);
    if (!query.success) return res.status(400).json({ error: 'invalid_input', details: query.error.issues });
    const groups = query.data.compatible === 'false' ? [query.data.blood_group] : compatibleDonorGroups(query.data.blood_group);
    const values = [groups, req.userId];
    let cityClause = '';
    if (query.data.city) {
      values.push(normalizeCity(query.data.city));
      cityClause = `AND u.city_norm = $${values.length}`;
    }
    const [{ rows }, { rows: blockRows }] = await Promise.all([
      db.query(
        `SELECT u.id, u.display_name, u.blood_group, u.city, u.lat, u.lng, c.availability_note, c.last_donation_on
         FROM users u
         JOIN consent_settings c ON c.user_id = u.id
         WHERE u.blood_group = ANY($1) AND c.is_available AND u.id <> $2 ${cityClause}
         ORDER BY u.created_at ASC
         LIMIT 50`,
        values
      ),
      db.query('SELECT blocker_id, blocked_id FROM blocks WHERE blocker_id = $1 OR blocked_id = $1', [req.userId]),
    ]);
    const blocked = new Set(blockRows.map((b) => (b.blocker_id === req.userId ? b.blocked_id : b.blocker_id)));
    res.json({
      results: rows.filter((r) => !blocked.has(r.id)).slice(0, 20).map((r) => ({
        donor_id: r.id,
        first_name: firstName(r.display_name),
        blood_group: r.blood_group,
        city: r.city,
        availability_note: r.availability_note,
        last_donation_on: r.last_donation_on,
        has_approx_location: r.lat != null && r.lng != null,
      })),
    });
  });

  router.post('/devices', async (req, res) => {
    const parsed = z.object({ fcm_token: z.string().min(10).max(512), platform: z.enum(['android', 'ios']).optional() }).safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input' });
    await db.query(
      'INSERT INTO devices (id, user_id, fcm_token, platform, updated_at) VALUES ($1, $2, $3, $4, now()) ON CONFLICT (fcm_token) DO UPDATE SET user_id = $2, updated_at = now()',
      [newId(), req.userId, parsed.data.fcm_token, parsed.data.platform || 'android']
    );
    res.status(201).json({ ok: true });
  });

  return router;
}
