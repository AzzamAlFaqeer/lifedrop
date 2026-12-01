// Auto-expire open cases past their expiry, and close their conversations.
// Used by the server interval and by tests.
export async function expireOpenCases(db) {
  await db.query(
    `UPDATE conversations SET status = 'closed', closed_at = now()
     WHERE status = 'open' AND case_id IN (SELECT id FROM cases WHERE status = 'open' AND expires_at <= now())`
  );
  await db.query(
    `UPDATE cases SET status = 'closed', closed_at = now(), close_reason = 'expired' WHERE status = 'open' AND expires_at <= now()`
  );
}
