import { readFileSync } from 'node:fs';

// Central configuration. Everything env-driven so the same code runs
// locally (docker-compose), in tests (pg-mem), and in production.
function loadServiceAccountJson(env) {
  if (env.FCM_SERVICE_ACCOUNT_JSON) return env.FCM_SERVICE_ACCOUNT_JSON;
  if (env.FIREBASE_SERVICE_ACCOUNT_JSON) return env.FIREBASE_SERVICE_ACCOUNT_JSON;
  if (env.GOOGLE_APPLICATION_CREDENTIALS) {
    try {
      return readFileSync(env.GOOGLE_APPLICATION_CREDENTIALS, 'utf8');
    } catch {
      return ''; // unreadable credentials file: push stays disabled
    }
  }
  return '';
}

export function loadConfig(env = process.env) {
  const config = {
    nodeEnv: env.NODE_ENV || 'development',
    port: Number(env.PORT || 8080),
    databaseUrl: env.DATABASE_URL || 'postgres://postgres:postgres@localhost:5432/lifedrop',
    jwtSecret: env.JWT_SECRET || '',
    accessTtlSec: Number(env.ACCESS_TTL_SEC || 900),
    refreshTtlDays: Number(env.REFRESH_TTL_DAYS || 30),
    caseTtlHours: Number(env.CASE_TTL_HOURS || 48),
    requestDailyCap: Number(env.REQUEST_DAILY_CAP || 10),
    caseDailyCap: Number(env.CASE_DAILY_CAP || 5),
    notifyWeeklyCap: Number(env.NOTIFY_WEEKLY_CAP || 20),
    authRateMax: Number(env.AUTH_RATE_MAX || 10),
    authRateWindowSec: Number(env.AUTH_RATE_WINDOW_SEC || 900),
    chatRateMax: Number(env.CHAT_RATE_MAX || 60),
    chatRateWindowSec: Number(env.CHAT_RATE_WINDOW_SEC || 60),
    // Saudi Arabia has a single timezone (UTC+3, no DST). Used for donor contact hours.
    localOffsetHours: Number(env.LOCAL_OFFSET_HOURS ?? 3),
    // FCM HTTP v1 credentials: JSON string in FCM_SERVICE_ACCOUNT_JSON /
    // FIREBASE_SERVICE_ACCOUNT_JSON, or a file path in GOOGLE_APPLICATION_CREDENTIALS.
    // Empty = notifications disabled (in-memory log only).
    fcmServiceAccountJson: loadServiceAccountJson(env),
    // Comma-separated allowed origins for CORS. Empty = same-origin/dev permissive.
    corsOrigins: (env.CORS_ORIGINS || '').split(',').map((s) => s.trim()).filter(Boolean),
    // Demo seed only. Never enable outside local development.
    allowSeed: env.ALLOW_SEED === '1',
  };
  if (!config.jwtSecret) {
    if (env.NODE_ENV === 'production') throw new Error('JWT_SECRET is required in production');
    config.jwtSecret = 'dev-only-secret-change-me';
  }
  return config;
}
