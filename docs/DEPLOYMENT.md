# Deployment guide (documentation only)

How to deploy LifeDrop on free or low-cost tiers. Nothing in this guide is
activated or paid for; it exists so the path is clear when the owner decides
to deploy. Free-tier terms change, so verify each provider's current limits
before relying on them.

## Components

| Component | What it needs | Free-tier options |
| --- | --- | --- |
| API (Node 22 + Express) | one small process, always on | Render / Railway / Fly.io free tiers, or any small VPS |
| PostgreSQL | managed or self-hosted | Neon / Supabase free tiers, or Postgres in the same VPS |
| Flutter web app | static file hosting | Firebase Hosting or Cloudflare Pages free tiers |
| Android app | store listing optional | direct APK distribution costs nothing; Google Play is a one-time fee |
| Push notifications (FCM) | Firebase project | FCM is free; enable when a Firebase project exists |

## Steps

1. **Database.** Create a free Postgres instance (Neon or Supabase) and note
   the connection string. Run `npm run migrate` against it once
   (`DATABASE_URL=... npm run migrate`).
2. **API.** Deploy `api/` with environment: `DATABASE_URL`, `JWT_SECRET`
   (a long random string), `NODE_ENV=production`, `CORS_ORIGINS` set to the
   web app's exact origin, `PORT` per the provider. Do not set
   `ALLOW_SEED` in production; seed data is for local demos only.
3. **Web app.** `flutter build web --dart-define=API_BASE=https://<api-host>`
   and deploy `app/build/web` to static hosting.
4. **Android.** `flutter build apk --dart-define=API_BASE=https://<api-host>`
   and distribute the APK, or list on Google Play later.
5. **Notifications (optional).** Create a Firebase project, set
   `FCM_SERVICE_ACCOUNT_JSON` on the API, and register device tokens via the
   app. Without it everything works; notifications are simply logged.

## Operational notes

- **Security headers and TLS.** Put the API behind the provider's TLS
  termination and set standard headers (`X-Content-Type-Options`,
  `X-Frame-Options`) at the proxy. The API sends no cookies; the bearer
  token lives in the app's secure storage.
- **Migrations.** Run `npm run migrate` on each deploy; migrations are
  numbered and idempotent.
- **Rate limits.** `AUTH_RATE_MAX`, `REQUEST_DAILY_CAP`, `CASE_DAILY_CAP`,
  `NOTIFY_WEEKLY_CAP` and `CHAT_RATE_MAX` are environment-configurable.
- **Backups.** Enable the provider's Postgres backups before real users.

## Security review summary (current state)

- Passwords: bcrypt (cost 10). Sessions: 15-minute JWT + hashed, rotated
  refresh tokens; logout revokes.
- Login errors are generic (no account enumeration). Auth endpoints are
  rate-limited per IP; chat per user per conversation.
- Privacy enforced server-side: search never returns a phone number, phone
  sharing is explicit per side per conversation, reports and moderation are
  role-gated on the server.
- Notification payloads stay generic (no patient names or medical details).
- Push (FCM HTTP v1): enabled only when credentials exist — either
  `FIREBASE_SERVICE_ACCOUNT_JSON` / `FCM_SERVICE_ACCOUNT_JSON` (JSON string)
  or `GOOGLE_APPLICATION_CREDENTIALS` (path to the service-account file,
  kept outside the repo, e.g. `api/secrets/firebase-sa.json` which is
  gitignored). Without credentials the notifier runs in memory mode and
  nothing crashes. Dead device tokens (`UNREGISTERED`) are deleted
  automatically. Devices register via `POST /devices` and unregister via
  `DELETE /devices/:token`.
- Async route handlers are wrapped so unexpected errors return 500 and never
  crash the process.
