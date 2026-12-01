import { Router } from 'express';
import { wrapAsync } from '../lib/async-handler.js';
import { z } from 'zod';
import { newId } from '../lib/tokens.js';
import { awardFirstAcceptBadge } from '../lib/badges.js';
import { requireAuth } from '../middleware/auth.js';

const createSchema = z.object({
  donor_id: z.string().uuid(),
  case_id: z.string().uuid().optional(),
  message: z.string().trim().min(1).max(280),
});

function firstName(displayName) {
  return displayName.trim().split(/\s+/)[0];
}

export function requestRoutes({ db, config, notifier }) {
  const router = wrapAsync(Router());
  router.use(requireAuth(config));

  router.post('/', async (req, res) => {
    const parsed = createSchema.safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input', details: parsed.error.issues });
    const { donor_id, case_id, message } = parsed.data;
    if (donor_id === req.userId) return res.status(400).json({ error: 'cannot_request_self' });

    const { rows: capRows } = await db.query(
      'SELECT COUNT(*)::int AS count FROM contact_requests WHERE requester_id = $1 AND created_at > now() - interval \'1 day\'',
      [req.userId]
    );
    if (capRows[0].count >= config.requestDailyCap) return res.status(429).json({ error: 'daily_request_cap' });

    const [{ rows: donorRows }, { rows: blockRows }] = await Promise.all([
      db.query(
        `SELECT u.id FROM users u JOIN consent_settings c ON c.user_id = u.id
         WHERE u.id = $1 AND c.is_available`,
        [donor_id]
      ),
      db.query(
        'SELECT 1 FROM blocks WHERE (blocker_id = $1 AND blocked_id = $2) OR (blocker_id = $2 AND blocked_id = $1)',
        [donor_id, req.userId]
      ),
    ]);
    if (blockRows[0]) donorRows.length = 0;
    if (!donorRows[0]) return res.status(404).json({ error: 'donor_unavailable' });

    if (case_id) {
      const { rows: caseRows } = await db.query(`SELECT id FROM cases WHERE id = $1 AND status = 'open' AND expires_at > now()`, [case_id]);
      if (!caseRows[0]) return res.status(404).json({ error: 'case_not_found' });
    }

    const { rows: dupRows } = await db.query(
      `SELECT id FROM contact_requests WHERE requester_id = $1 AND donor_id = $2 AND status = 'pending'`,
      [req.userId, donor_id]
    );
    if (dupRows[0]) return res.status(409).json({ error: 'request_exists' });

    const id = newId();
    await db.query(
      'INSERT INTO contact_requests (id, case_id, requester_id, donor_id, message) VALUES ($1, $2, $3, $4, $5)',
      [id, case_id || null, req.userId, donor_id, message]
    );
    res.status(201).json({ id });

    // Generic notification to the donor; message content stays inside the app.
    const { rows: devices } = await db.query('SELECT fcm_token FROM devices WHERE user_id = $1', [donor_id]);
    for (const device of devices) {
      notifier.send({ token: device.fcm_token, title: 'لديك طلب تواصل جديد', body: 'افتح التطبيق لعرض الطلب', data: { kind: 'contact_request', request_id: id } }).catch(() => {});
    }
  });

  router.get('/incoming', async (req, res) => {
    const { rows } = await db.query(
      `SELECT r.id, r.message, r.status, r.created_at, r.case_id,
              u.display_name, u.blood_group AS requester_blood_group, u.city AS requester_city,
              c.blood_group AS case_blood_group, c.urgency AS case_urgency, c.city AS case_city
       FROM contact_requests r
       JOIN users u ON u.id = r.requester_id
       LEFT JOIN cases c ON c.id = r.case_id
       WHERE r.donor_id = $1 AND r.status = 'pending'
       ORDER BY r.created_at DESC LIMIT 50`,
      [req.userId]
    );
    res.json({
      results: rows.map((r) => ({
        id: r.id,
        message: r.message,
        created_at: r.created_at,
        case_id: r.case_id,
        requester_first_name: firstName(r.display_name),
        requester_city: r.requester_city,
        case_blood_group: r.case_blood_group,
        case_urgency: r.case_urgency,
        case_city: r.case_city,
      })),
    });
  });

  router.get('/outgoing', async (req, res) => {
    const { rows } = await db.query(
      `SELECT r.id, r.message, r.status, r.created_at, r.case_id, u.display_name
       FROM contact_requests r JOIN users u ON u.id = r.donor_id
       WHERE r.requester_id = $1 ORDER BY r.created_at DESC LIMIT 50`,
      [req.userId]
    );
    res.json({ results: rows.map((r) => ({ ...r, donor_first_name: firstName(r.display_name), display_name: undefined })) });
  });

  async function respond(req, res, action) {
    const { rows } = await db.query(`SELECT * FROM contact_requests WHERE id = $1 AND donor_id = $2 AND status = 'pending'`, [req.params.id, req.userId]);
    const request = rows[0];
    if (!request) return res.status(404).json({ error: 'not_found' });

    if (action === 'accept') {
      await db.query(`UPDATE contact_requests SET status = 'accepted', responded_at = now() WHERE id = $1`, [request.id]);
      const conversationId = newId();
      await db.query(
        'INSERT INTO conversations (id, request_id, case_id, requester_id, donor_id) VALUES ($1, $2, $3, $4, $5)',
        [conversationId, request.id, request.case_id, request.requester_id, request.donor_id]
      );
      await awardFirstAcceptBadge(db, request.donor_id);
      return res.json({ ok: true, conversation_id: conversationId });
    }
    if (action === 'decline') {
      await db.query(`UPDATE contact_requests SET status = 'declined', responded_at = now() WHERE id = $1`, [request.id]);
      return res.json({ ok: true });
    }
    if (action === 'block') {
      await db.query(`UPDATE contact_requests SET status = 'blocked', responded_at = now() WHERE id = $1`, [request.id]);
      await db.query('INSERT INTO blocks (blocker_id, blocked_id) VALUES ($1, $2) ON CONFLICT DO NOTHING', [req.userId, request.requester_id]);
      return res.json({ ok: true });
    }
    res.status(400).json({ error: 'invalid_action' });
  }

  router.post('/:id/accept', (req, res) => respond(req, res, 'accept'));
  router.post('/:id/decline', (req, res) => respond(req, res, 'decline'));
  router.post('/:id/block', (req, res) => respond(req, res, 'block'));

  return router;
}
