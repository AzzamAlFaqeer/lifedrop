// Fixed-window in-memory rate limiter. Suitable for a single-process deploy;
// swap for a shared store (e.g. Redis) before multi-instance scaling.
export function createRateLimiter() {
  const hits = new Map();
  const sweep = (now) => {
    for (const [key, entry] of hits) if (entry.reset <= now) hits.delete(key);
  };
  return {
    // Returns true if the action is allowed, false when the cap is exceeded.
    allow(key, max, windowSec) {
      const now = Date.now();
      if (hits.size > 10000) sweep(now);
      const entry = hits.get(key);
      if (!entry || entry.reset <= now) {
        hits.set(key, { count: 1, reset: now + windowSec * 1000 });
        return true;
      }
      if (entry.count >= max) return false;
      entry.count += 1;
      return true;
    },
  };
}
