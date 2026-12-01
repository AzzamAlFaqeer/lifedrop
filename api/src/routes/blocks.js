import { Router } from 'express';
import { wrapAsync } from '../lib/async-handler.js';
import { requireAuth } from '../middleware/auth.js';

// The people the signed-in user has blocked, and a way to undo it. Only the
// blocker's own list is exposed: nobody can see who blocked them. Only the
// first name is returned, like in search results.
export function blockRoutes({ db, config }) {
  const router = wrapAsync(Router());
  router.use(requireAuth(config));

  router.get('/', async (req, res) => {
    const { rows } = await db.query(
      'SELECT b.blocked_id, u.display_name, b.created_at FROM blocks b JOIN users u ON u.id = b.blocked_id ' +
      'WHERE b.blocker_id = $1 ORDER BY b.created_at DESC',
      [req.userId]
    );
    res.json({
      results: rows.map((r) => ({
        user_id: r.blocked_id,
        first_name: String(r.display_name).trim().split(/\s+/)[0],
        blocked_at: r.created_at,
      })),
    });
  });

  // Unblocking lets the other person send a new contact request again. It
  // does not reopen a conversation that was closed by the block.
  router.delete('/:userId', async (req, res) => {
    const { rowCount } = await db.query('DELETE FROM blocks WHERE blocker_id = $1 AND blocked_id = $2', [req.userId, req.params.userId]);
    if (!rowCount) return res.status(404).json({ error: 'not_blocked' });
    res.status(204).end();
  });

  return router;
}
