import jwt from 'jsonwebtoken';

// Notification delivery. Two providers:
// - 'memory': records sends in-process (tests and local dev without Firebase).
// - 'fcm': Firebase Cloud Messaging HTTP v1, enabled only when
//   FCM_SERVICE_ACCOUNT_JSON is set. Push payloads stay generic: no patient
//   names and no medical details.
export function createNotifier(config, { db, fetchImpl } = {}) {
  if (config.fcmServiceAccountJson) return createFcmNotifier(config, { db, fetchImpl });
  const sent = [];
  return {
    kind: 'memory',
    sent,
    async send({ token, title, body, data }) {
      sent.push({ token, title, body, data });
      return { ok: true };
    },
  };
}

function createFcmNotifier(config, { db, fetchImpl } = {}) {
  const serviceAccount = JSON.parse(config.fcmServiceAccountJson);
  const doFetch = fetchImpl || fetch;
  let cached = null;
  async function accessToken() {
    if (cached && cached.exp > Date.now() + 60000) return cached.token;
    const now = Math.floor(Date.now() / 1000);
    const assertion = jwt.sign(
      { iss: serviceAccount.client_email, scope: 'https://www.googleapis.com/auth/firebase.messaging', aud: serviceAccount.token_uri, iat: now, exp: now + 3600 },
      serviceAccount.private_key,
      { algorithm: 'RS256' }
    );
    const res = await doFetch(serviceAccount.token_uri, {
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion }),
    });
    if (!res.ok) throw new Error(`fcm token exchange failed: ${res.status}`);
    const json = await res.json();
    cached = { token: json.access_token, exp: Date.now() + json.expires_in * 1000 };
    return cached.token;
  }
  return {
    kind: 'fcm',
    async send({ token, title, body, data }) {
      const oauth = await accessToken();
      const res = await doFetch(`https://fcm.googleapis.com/v1/projects/${serviceAccount.project_id}/messages:send`, {
        method: 'POST',
        headers: { authorization: `Bearer ${oauth}`, 'content-type': 'application/json' },
        body: JSON.stringify({
          message: {
            token,
            notification: { title, body },
            data: data || {},
            android: { priority: 'HIGH' },
          },
        }),
      });
      if (!res.ok) {
        const text = await res.text().catch(() => '');
        // Dead token (app uninstalled / token rotated): stop writing to it.
        if (db && (text.includes('UNREGISTERED') || text.includes('registration-token-not-registered'))) {
          await db.query('DELETE FROM devices WHERE fcm_token = $1', [token]).catch(() => {});
        }
      }
      return { ok: res.ok, status: res.status };
    },
  };
}

// Donor contact-hours check. Hours come from consent settings as "HH:MM"
// strings; null means any time. Compared in the configured local offset.
export function withinContactHours(consent, localOffsetHours, when = new Date()) {
  if (!consent.contact_from || !consent.contact_to) return true;
  const local = new Date(when.getTime() + localOffsetHours * 3600 * 1000);
  const minutes = local.getUTCHours() * 60 + local.getUTCMinutes();
  const [fh, fm] = consent.contact_from.split(':').map(Number);
  const [th, tm] = consent.contact_to.split(':').map(Number);
  const from = fh * 60 + fm;
  const to = th * 60 + tm;
  if (from <= to) return minutes >= from && minutes < to;
  return minutes >= from || minutes < to; // overnight window, e.g. 20:00-08:00
}
