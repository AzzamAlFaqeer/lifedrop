import { Router } from 'express';
import { wrapAsync } from '../lib/async-handler.js';
import { z } from 'zod';
import { newId } from '../lib/tokens.js';
import { requireAuth } from '../middleware/auth.js';

function firstName(displayName) {
  return displayName.trim().split(/\s+/)[0];
}

// Sockets: Map<userId, Set<ws>> managed by ws.js, used here to push new messages.
export function chatRoutes({ db, config, limiter, sockets, notifier }) {
  const router = wrapAsync(Router());
  router.use(requireAuth(config));

  async function memberConversation(req, res) {
    const { rows } = await db.query(
      `SELECT * FROM conversations WHERE id = $1 AND (requester_id = $2 OR donor_id = $2)`,
      [req.params.id, req.userId]
    );
    const conversation = rows[0];
    if (!conversation) res.status(404).json({ error: 'not_found' });
    return conversation;
  }

  router.get('/conversations', async (req, res) => {
    const { rows } = await db.query(
      `SELECT cv.id, cv.status, cv.case_id, cv.requester_id, cv.donor_id, cv.created_at,
              cv.share_phone_requester, cv.share_phone_donor,
              ru.display_name AS requester_name, du.display_name AS donor_name,
              ru.phone AS requester_phone, du.phone AS donor_phone
       FROM conversations cv
       JOIN users ru ON ru.id = cv.requester_id
       JOIN users du ON du.id = cv.donor_id
       WHERE cv.requester_id = $1 OR cv.donor_id = $1
       ORDER BY cv.created_at DESC LIMIT 50`,
      [req.userId]
    );
    const { rows: lastRows } = rows.length
      ? await db.query(
          `SELECT m.conversation_id, m.body, m.created_at FROM messages m
           JOIN (SELECT conversation_id, max(created_at) AS mx FROM messages GROUP BY conversation_id) t
             ON t.conversation_id = m.conversation_id AND t.mx = m.created_at
           WHERE m.conversation_id = ANY($1)`,
          [rows.map((r) => r.id)]
        )
      : { rows: [] };
    const lastById = new Map(lastRows.map((m) => [m.conversation_id, m]));
    res.json({
      results: rows.map((r) => {
        const isRequester = r.requester_id === req.userId;
        const otherShared = isRequester ? r.share_phone_donor : r.share_phone_requester;
        const last = lastById.get(r.id);
        return {
          id: r.id,
          status: r.status,
          case_id: r.case_id,
          role: isRequester ? 'requester' : 'donor',
          other_first_name: firstName(isRequester ? r.donor_name : r.requester_name),
          other_phone: otherShared ? (isRequester ? r.donor_phone : r.requester_phone) : null,
          i_shared_phone: isRequester ? r.share_phone_requester : r.share_phone_donor,
          last_message: last ? last.body : null,
          last_message_at: last ? last.created_at : null,
          created_at: r.created_at,
        };
      }),
    });
  });

  // Per-conversation, per-side explicit phone sharing. Sharing is one-way and
  // cannot be undone; the client warns before confirming.
  router.post('/conversations/:id/share-phone', async (req, res) => {
    const conversation = await memberConversation(req, res);
    if (!conversation) return;
    if (conversation.status !== 'open') return res.status(409).json({ error: 'conversation_closed' });
    const column = conversation.requester_id === req.userId ? 'share_phone_requester' : 'share_phone_donor';
    await db.query(`UPDATE conversations SET ${column} = true WHERE id = $1`, [conversation.id]);
    res.json({ ok: true });
  });

  router.get('/conversations/:id/messages', async (req, res) => {
    const conversation = await memberConversation(req, res);
    if (!conversation) return;
    const parsed = z.object({ before: z.string().datetime({ offset: true }).optional(), limit: z.coerce.number().int().min(1).max(100).optional() }).safeParse(req.query);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input' });
    const values = [conversation.id];
    let where = 'conversation_id = $1';
    if (parsed.data.before) {
      values.push(parsed.data.before);
      where += ` AND created_at < $${values.length}`;
    }
    values.push(parsed.data.limit || 50);
    const { rows } = await db.query(
      `SELECT id, sender_id, body, created_at FROM messages WHERE ${where} ORDER BY created_at DESC LIMIT $${values.length}`,
      values
    );
    res.json({ results: rows.reverse() });
  });

  router.post('/conversations/:id/messages', async (req, res) => {
    const conversation = await memberConversation(req, res);
    if (!conversation) return;
    if (conversation.status !== 'open') return res.status(409).json({ error: 'conversation_closed' });
    const parsed = z.object({ body: z.string().trim().min(1).max(1000) }).safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input' });
    if (!limiter.allow(`chat:${conversation.id}:${req.userId}`, config.chatRateMax, config.chatRateWindowSec)) {
      return res.status(429).json({ error: 'rate_limited' });
    }
    const { rows: blockRows } = await db.query(
      'SELECT 1 FROM blocks WHERE (blocker_id = $1 AND blocked_id = $2) OR (blocker_id = $2 AND blocked_id = $1)',
      [conversation.requester_id, conversation.donor_id]
    );
    if (blockRows[0]) return res.status(403).json({ error: 'blocked' });

    const id = newId();
    const { rows } = await db.query(
      'INSERT INTO messages (id, conversation_id, sender_id, body) VALUES ($1, $2, $3, $4) RETURNING id, created_at',
      [id, conversation.id, req.userId, parsed.data.body]
    );
    const message = { id: rows[0].id, conversation_id: conversation.id, sender_id: req.userId, body: parsed.data.body, created_at: rows[0].created_at };
    for (const recipient of [conversation.requester_id, conversation.donor_id]) {
      for (const ws of sockets.get(recipient) || []) {
        try { ws.send(JSON.stringify({ type: 'message', message })); } catch { /* dropped socket */ }
      }
    }
    // Push to the other party only. Payload stays generic: no sender name,
    // no message content.
    if (notifier) {
      const other = conversation.requester_id === req.userId ? conversation.donor_id : conversation.requester_id;
      db.query('SELECT fcm_token FROM devices WHERE user_id = $1', [other])
        .then(({ rows: devices }) => Promise.all(devices.map((device) =>
          notifier.send({ token: device.fcm_token, title: 'رسالة جديدة', body: 'افتح التطبيق لعرض المحادثة', data: { kind: 'chat_message', conversation_id: conversation.id } })
        )))
        .catch(() => {});
    }
    res.status(201).json(message);
  });

  router.post('/conversations/:id/close', async (req, res) => {
    const conversation = await memberConversation(req, res);
    if (!conversation) return;
    await db.query(`UPDATE conversations SET status = 'closed', closed_at = now() WHERE id = $1`, [conversation.id]);
    res.json({ ok: true });
  });

  router.post('/conversations/:id/report', async (req, res) => {
    const conversation = await memberConversation(req, res);
    if (!conversation) return;
    const parsed = z.object({ reason: z.string().trim().min(1).max(280) }).safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: 'invalid_input' });
    const reportedId = conversation.requester_id === req.userId ? conversation.donor_id : conversation.requester_id;
    await db.query('INSERT INTO reports (id, reporter_id, reported_id, conversation_id, reason) VALUES ($1, $2, $3, $4, $5)',
      [newId(), req.userId, reportedId, conversation.id, parsed.data.reason]);
    res.status(201).json({ ok: true });
  });

  router.post('/conversations/:id/block', async (req, res) => {
    const conversation = await memberConversation(req, res);
    if (!conversation) return;
    const otherId = conversation.requester_id === req.userId ? conversation.donor_id : conversation.requester_id;
    await db.query('INSERT INTO blocks (blocker_id, blocked_id) VALUES ($1, $2) ON CONFLICT DO NOTHING', [req.userId, otherId]);
    await db.query(`UPDATE conversations SET status = 'closed', closed_at = now() WHERE id = $1`, [conversation.id]);
    res.json({ ok: true });
  });

  return router;
}
