import { createHash, randomBytes, randomUUID } from 'node:crypto';
import jwt from 'jsonwebtoken';

export function newId() {
  return randomUUID();
}

export function signAccessToken(config, userId) {
  return jwt.sign({ sub: userId }, config.jwtSecret, { expiresIn: config.accessTtlSec });
}

export function verifyAccessToken(config, token) {
  try {
    const payload = jwt.verify(token, config.jwtSecret);
    return payload.sub || null;
  } catch {
    return null;
  }
}

export function generateRefreshToken() {
  return randomBytes(48).toString('base64url');
}

export function refreshExpiry(config) {
  return new Date(Date.now() + config.refreshTtlDays * 24 * 3600 * 1000);
}

export function hashRefreshToken(token) {
  return createHash('sha256').update(token).digest('hex');
}
