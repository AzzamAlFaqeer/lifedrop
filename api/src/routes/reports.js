import { Router } from 'express';
import { wrapAsync } from '../lib/async-handler.js';
import { z } from 'zod';
import { newId } from '../lib/tokens.js';
import { requireAuth } from '../middleware/auth.js';

const createSchema = z
  .object({
    reported_id: z.string().uuid().optional(),
    case_id: z.string().uuid().optional(),
    conversation_id: z.string().uuid().optional(),
    reason: z.string().trim().min(3).max(500),
  })
  .refine((data) => data.reported_id || data.case_id || data.conversation_id, { message: 'target_required' });

function firstName(displayName) {
  return displayName.trim().split(/\s+/)[0];
}

async function requireModerator(db, req, res, next) {
  const { rows } = await db.query('SELECT is_moderator FROM users WHERE id = $1', [req.userId]);
  if (!rows[0]?.is_moderator) return res.status(403).json({ error: 'forbidden' });
  next();
}

export function reportRoutes({ db, config }) {
  const router = wrapAsync(Router());
  router.use(requireAuth(config));
  const moderator = (req, res, next) => requireModerator(db, req, res, next);

  // Report a user or a case, optionally tied to a conversation.
  router.post('/', async (req, res) => {
    const parsed = createSchema.safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input', details: parsed.error.issues });
    const { reported_id, case_id, conversation_id, reason } = parsed.data;
    if (reported_id === req.userId) return res.status(400).json({ error: 'cannot_report_self' });

    let reportedUser = reported_id ?? null;
    if (!reportedUser && case_id) {
      const { rows } = await db.query('SELECT creator_id FROM cases WHERE id = $1', [case_id]);
      if (!rows[0]) return res.status(404).json({ error: 'case_not_found' });
      reportedUser = rows[0].creator_id;
    } else if (!reportedUser && conversation_id) {
      const { rows } = await db.query(
        'SELECT requester_id, donor_id FROM conversations WHERE id = $1 AND (requester_id = $2 OR donor_id = $2)',
        [conversation_id, req.userId]
      );
      if (!rows[0]) return res.status(404).json({ error: 'conversation_not_found' });
      reportedUser = rows[0].requester_id === req.userId ? rows[0].donor_id : rows[0].requester_id;
    }
    if (reportedUser === req.userId) return res.status(400).json({ error: 'cannot_report_self' });
    if (reported_id) {
      const { rows } = await db.query('SELECT id FROM users WHERE id = $1', [reportedUser]);
      if (!rows[0]) return res.status(404).json({ error: 'user_not_found' });
    }

    const id = newId();
    await db.query(
      'INSERT INTO reports (id, reporter_id, reported_id, conversation_id, case_id, reason) VALUES ($1, $2, $3, $4, $5, $6)',
      [id, req.userId, reportedUser, conversation_id ?? null, case_id ?? null, reason]
    );
    res.status(201).json({ id });
  });

  // Moderator inbox.
  router.get('/', moderator, async (req, res) => {
    {
      const status = ['open', 'resolved', 'dismissed'].includes(req.query.status) ? req.query.status : 'open';
      const { rows } = await db.query(
        `SELECT r.id, r.reason, r.status, r.created_at, r.case_id, r.conversation_id,
                reporter.display_name AS reporter_name,
                reported.display_name AS reported_name, reported.city AS reported_city
         FROM reports r
         JOIN users reporter ON reporter.id = r.reporter_id
         JOIN users reported ON reported.id = r.reported_id
         WHERE r.status = $1
         ORDER BY r.created_at DESC LIMIT 100`,
        [status]
      );
      res.json({
        results: rows.map((row) => ({
          id: row.id,
          reason: row.reason,
          status: row.status,
          created_at: row.created_at,
          case_id: row.case_id,
          conversation_id: row.conversation_id,
          reporter_first_name: firstName(row.reporter_name),
          reported_first_name: firstName(row.reported_name),
          reported_city: row.reported_city,
        })),
      });
    }
  });

  router.patch('/:id', moderator, async (req, res) => {
    {
      const parsed = z.object({ status: z.enum(['resolved', 'dismissed']) }).safeParse(req.body);
      if (!parsed.success) return res.status(400).json({ error: 'invalid_input' });
      const { rowCount } = await db.query(
        `UPDATE reports SET status = $2, resolved_at = now(), resolved_by = $3 WHERE id = $1 AND status = 'open'`,
        [req.params.id, parsed.data.status, req.userId]
      );
      if (!rowCount) return res.status(404).json({ error: 'not_found' });
      res.json({ ok: true });
    }
  });

  return router;
}
