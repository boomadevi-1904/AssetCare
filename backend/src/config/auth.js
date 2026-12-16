import './env.js';

export function readAuthConfig(source = process.env) {
  const secret = source.JWT_SECRET;
  if (typeof secret !== 'string' || !/^[a-f0-9]{64,128}$/i.test(secret) || secret.length % 2) throw new Error('Configure JWT_SECRET as at least 32 random bytes encoded in hex.');
  const ttl = Number(source.JWT_ACCESS_TTL_SECONDS ?? 3600);
  const rounds = Number(source.BCRYPT_ROUNDS ?? 12);
  if (!Number.isInteger(ttl) || ttl < 60 || ttl > 86400) throw new Error('Invalid JWT_ACCESS_TTL_SECONDS.');
  if (!Number.isInteger(rounds) || rounds < 10 || rounds > 14) throw new Error('Invalid BCRYPT_ROUNDS.');
  const issuer = source.JWT_ISSUER || 'assetcare-api';
  const audience = source.JWT_AUDIENCE || 'assetcare-mobile';
  if (issuer.length > 128 || audience.length > 128) throw new Error('Invalid JWT identity settings.');
  const pepper = source.AUTH_PEPPER;
  if (typeof pepper !== 'string' || !/^[a-f0-9]{64}$/.test(pepper) || pepper === secret) throw new Error('Configure an independent AUTH_PEPPER (32 random bytes, hex).');
  const bounded = (key, fallback, min, max) => {
    const value = Number(source[key] ?? fallback);
    if (!Number.isInteger(value) || value < min || value > max) throw new Error(`Invalid ${key}.`);
    return value;
  };
  return { secret: Buffer.from(secret, 'hex'), pepper: Buffer.from(pepper, 'hex'), ttl, rounds, issuer, audience,
    maxAttempts: bounded('AUTH_MAX_ATTEMPTS', 5, 3, 10),
    lockSeconds: bounded('AUTH_LOCK_SECONDS', 900, 60, 86400),
    activationTtl: bounded('AUTH_ACTIVATION_TTL_SECONDS', 300, 60, 600) };
}

export function allowedOrigins(source = process.env) {
  const raw = source.CORS_ALLOWED_ORIGINS ?? (source.NODE_ENV === 'production' ? '' : 'http://localhost:5173,http://127.0.0.1:5173');
  const origins = raw.split(',').map((v) => v.trim()).filter(Boolean);
  for (const origin of origins) {
    let url;
    try { url = new URL(origin); } catch { throw new Error('Invalid CORS_ALLOWED_ORIGINS.'); }
    if (!['http:', 'https:'].includes(url.protocol) || url.origin !== origin || url.username || url.password) throw new Error('Invalid CORS_ALLOWED_ORIGINS.');
    if (source.NODE_ENV === 'production' && url.protocol !== 'https:') throw new Error('Production CORS origins must use HTTPS.');
  }
  return new Set(origins);
}
