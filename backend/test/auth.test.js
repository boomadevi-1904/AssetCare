import test from 'node:test';
import assert from 'node:assert/strict';
import bcrypt from 'bcrypt';
import jwt from 'jsonwebtoken';
import { randomBytes, randomUUID } from 'node:crypto';
import { createApp } from '../src/app.js';
import { createAuthService } from '../src/services/auth.service.js';
import { loginBody } from '../src/utils/validation.js';

async function fixture(role = 'ADMIN') {
  const password = randomBytes(20).toString('base64url');
  const user = { id: randomUUID(), name: 'Test user', email: 'test@example.invalid', role, isActive: true, onboardingStatus: 'ACTIVE', passwordHash: await bcrypt.hash(password, 4) };
  const config = { secret: randomBytes(32), rounds: 4, ttl: 3600, issuer: 'assetcare-test', audience: 'test-client' };
  const sessions = new Map();
  const db = {
    $queryRaw: async () => [],
    user: { findUnique: async ({ where }) => where.email === user.email || where.id === user.id ? user : null },
    session: { create: async ({ data }) => { sessions.set(data.id, data); return data; }, findUnique: async ({ where }) => { const data = sessions.get(where.id); return data ? { ...data, user, device: null } : null; } },
  };
  db.$transaction = (fn) => fn(db);
  return { password, user, config, db, service: createAuthService({ db, config }) };
}

async function serve(service, action, loginLimit = 100) {
  const server = createApp(undefined, { authService: service, loginLimit }).listen(0, '127.0.0.1');
  await new Promise((resolve) => server.once('listening', resolve));
  const base = `http://127.0.0.1:${server.address().port}`;
  try { await action(base); } finally { await new Promise((resolve) => server.close(resolve)); }
}

test('HTTP login normalizes email, excludes hash, and authenticates own profile', async () => {
  const f = await fixture();
  await serve(f.service, async (base) => {
    const response = await fetch(`${base}/api/auth/login`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ email: ' TEST@EXAMPLE.INVALID ', password: f.password }) });
    assert.equal(response.status, 200);
    assert.equal(response.headers.get('cache-control'), 'no-store');
    const data = await response.json();
    assert.equal(typeof data.accessToken, 'string');
    assert.equal('passwordHash' in data.user, false);
    const profile = await fetch(`${base}/api/auth/me`, { headers: { Authorization: `Bearer ${data.accessToken}` } });
    assert.equal(profile.status, 200);
    assert.equal((await profile.json()).user.id, f.user.id);
  });
});

test('unknown email and wrong password have identical generic 401 errors', async () => {
  const f = await fixture();
  for (const credentials of [{ email: f.user.email, password: randomUUID() }, { email: 'unknown@example.invalid', password: f.password }]) {
    await assert.rejects(() => f.service.login(credentials), (error) => error.status === 401 && error.message === 'Invalid email or password.');
  }
});

test('rejects invalid login bodies, privilege fields, and passwords exceeding bcrypt UTF-8 limit', () => {
  for (const body of [null, [], {}, { email: 'invalid', password: 'x' }, { email: 'a@example.invalid', password: '😀'.repeat(19) }, { email: 'a@example.invalid', password: 'x', role: 'ADMIN' }]) {
    assert.throws(() => loginBody(body), (error) => error.status === 400);
  }
});

test('rejects invalid/expired tokens, missing claims, wrong algorithm, audience, and deleted users', async () => {
  const f = await fixture();
  const now = Math.floor(Date.now() / 1000);
  const sign = (payload = {}, options = {}) => jwt.sign({ role: f.user.role, type: 'access', ...payload }, f.config.secret, {
    algorithm: 'HS256', issuer: f.config.issuer, audience: f.config.audience,
    subject: f.user.id, jwtid: randomUUID(), expiresIn: 3600, ...options,
  });
  const invalid = [
    'invalid.token.value', sign({ iat: now - 100 }, { expiresIn: 1 }),
    sign({}, { algorithm: 'HS384' }), sign({}, { audience: 'wrong-client' }),
    sign({}, { subject: randomUUID() }), sign({ type: 'refresh' }),
  ];
  for (const token of invalid) await assert.rejects(() => f.service.authenticate(token), (error) => error.status === 401);
  const noExpiry = jwt.sign({ sub: f.user.id, role: f.user.role, type: 'access', jti: randomUUID(), iss: f.config.issuer, aud: f.config.audience }, f.config.secret);
  await assert.rejects(() => f.service.authenticate(noExpiry), (error) => error.status === 401);
  await serve(f.service, async (base) => {
    assert.equal((await fetch(`${base}/api/auth/me`)).status, 401);
    assert.equal((await fetch(`${base}/api/auth/me`, { headers: { Authorization: 'Bearer invalid' } })).status, 401);
  });
});

test('authorization uses current database role and database failures remain 503', async () => {
  const f = await fixture('ADMIN');
  const { accessToken } = await f.service.login({ email: f.user.email, password: f.password });
  f.user.role = 'TECHNICIAN';
  await assert.rejects(() => f.service.authenticate(accessToken), (e) => e.status === 401);
  const failed = createAuthService({ db: { user: { findUnique: async () => { throw new Error('private detail'); } } }, config: f.config });
  await assert.rejects(() => failed.authenticate(accessToken), (error) => error.status === 503 && !error.message.includes('private'));
});

test('login is rate limited and CORS does not allow arbitrary origins', async () => {
  const f = await fixture();
  await serve(f.service, async (base) => {
    for (let n = 0; n < 2; n++) assert.equal((await fetch(`${base}/api/auth/login`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' })).status, 400);
    assert.equal((await fetch(`${base}/api/auth/login`, { method: 'POST' })).status, 429);
    const forbiddenOrigin = await fetch(`${base}/api/health`, { headers: { Origin: 'https://untrusted.example' } });
    assert.equal(forbiddenOrigin.headers.get('access-control-allow-origin'), null);
    const localOrigin = await fetch(`${base}/api/health`, { headers: { Origin: 'http://localhost:5173' } });
    assert.equal(localOrigin.headers.get('access-control-allow-origin'), 'http://localhost:5173');
  }, 2);
});
