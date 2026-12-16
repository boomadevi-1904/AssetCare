import test from 'node:test';
import assert from 'node:assert/strict';
import bcrypt from 'bcrypt';
import { randomBytes, randomUUID } from 'node:crypto';
import { createApp } from '../../src/app.js';
import { getPrisma, disconnectDatabase } from '../../src/config/database.js';
import { createAuthService } from '../../src/services/auth.service.js';
import { issueSession } from '../../src/services/session.service.js';
import { createAssetService } from '../../src/services/asset.service.js';

test('live isolated auth/asset APIs enforce permissions, filtering, pagination and soft deletion', async (t) => {
  const db = getPrisma();
  const rollback = new Error('Intentional rollback of Day 2 test records');
  try {
    await assert.rejects(db.$transaction(async (tx) => {
      const secret = randomBytes(32);
      const password = randomBytes(20).toString('base64url');
      const passwordHash = await bcrypt.hash(password, 4);
      const emails = {};
      for (const role of ['ADMIN', 'TECHNICIAN']) {
        emails[role] = `${randomUUID()}@example.invalid`;
        await tx.user.create({ data: { email: emails[role], name: 'Isolated API test', role, passwordHash, onboardingStatus: 'ACTIVE' } });
      }
      const app = createApp(undefined, {
        authService: createAuthService({ db: tx, config: { secret, rounds: 4, ttl: 3600, issuer: 'test', audience: 'test' } }),
        assetService: createAssetService(tx), loginLimit: 100,
      });
      const server = app.listen(0, '127.0.0.1');
      await new Promise((resolve) => server.once('listening', resolve));
      const base = `http://127.0.0.1:${server.address().port}`;
      async function call(path, { token, method = 'GET', body } = {}) {
        const response = await fetch(base + path, { method, headers: { ...(body ? { 'Content-Type': 'application/json' } : {}), ...(token ? { Authorization: `Bearer ${token}` } : {}) }, body: body ? JSON.stringify(body) : undefined });
        return { status: response.status, data: await response.json() };
      }
      try {
        const tokens = {};
        await t.test('admin login and device-scoped technician session receive safe profiles', async () => {
          for (const role of ['ADMIN', 'TECHNICIAN']) {
            let login;
            if (role === 'ADMIN') login = await call('/api/auth/login', { method: 'POST', body: { email: emails[role], password } });
            else {
              const user = await tx.user.findUnique({ where: { email: emails[role] } });
              const device = await tx.registeredDevice.create({ data: { userId: user.id, deviceIdentifier: randomUUID(), deviceName: 'Isolated test', platform: 'android', deviceCredentialHash: randomBytes(32).toString('hex'), pinHash: passwordHash } });
              login = { status: 200, data: await issueSession(tx, { secret, ttl: 3600, issuer: 'test', audience: 'test' }, user, device.id) };
              assert.equal((await call('/api/auth/login', { method: 'POST', body: { email: emails[role], password } })).status, 401);
            }
            assert.equal(login.status, 200); tokens[role] = login.data.accessToken;
            assert.equal(login.data.user.role, role); assert.equal('passwordHash' in login.data.user, false);
            const profile = await call('/api/auth/me', { token: tokens[role] });
            assert.equal(profile.status, 200); assert.equal('passwordHash' in profile.data.user, false);
          }
        });
        const prefix = `TEST-${randomUUID().slice(0, 12).toUpperCase()}`;
        let first;
        const createBody = { assetCode: `${prefix}-A`, name: 'Isolated Printer', category: prefix, location: 'Test Room' };
        await t.test('ADMIN creates assets and duplicate codes return 409', async () => {
          const created = await call('/api/assets', { token: tokens.ADMIN, method: 'POST', body: createBody });
          assert.equal(created.status, 201); first = created.data.asset;
          await tx.$executeRawUnsafe('SAVEPOINT duplicate_code_probe');
          assert.equal((await call('/api/assets', { token: tokens.ADMIN, method: 'POST', body: createBody })).status, 409);
          await tx.$executeRawUnsafe('ROLLBACK TO SAVEPOINT duplicate_code_probe');
          assert.equal((await call('/api/assets', { token: tokens.ADMIN, method: 'POST', body: { ...createBody, assetCode: `${prefix}-B` } })).status, 201);
        });
        await t.test('TECHNICIAN lists/looks up active assets; search, category and pagination are real SQL', async () => {
          const list = await call(`/api/assets?search=isolated&category=${prefix}&pageSize=1`, { token: tokens.TECHNICIAN });
          assert.equal(list.status, 200); assert.equal(list.data.pagination.total, 2);
          assert.equal(list.data.data.length, 1); assert.equal(list.data.pagination.hasNextPage, true);
          const page2 = await call(`/api/assets?category=${prefix}&pageSize=1&page=2`, { token: tokens.TECHNICIAN });
          assert.notEqual(page2.data.data[0].id, list.data.data[0].id);
          assert.equal((await call(`/api/assets/${first.id}`, { token: tokens.TECHNICIAN })).status, 200);
          assert.equal((await call(`/api/assets/code/${first.assetCode}`, { token: tokens.TECHNICIAN })).status, 200);
        });
        await t.test('TECHNICIAN cannot modify assets and unauthenticated requests return 401', async () => {
          for (const [method, path, body] of [['POST', '/api/assets', createBody], ['PATCH', `/api/assets/${first.id}`, { name: 'Forbidden' }], ['DELETE', `/api/assets/${first.id}`, undefined]]) {
            assert.equal((await call(path, { token: tokens.TECHNICIAN, method, body })).status, 403);
          }
          assert.equal((await call('/api/assets')).status, 401);
        });
        await t.test('ADMIN updates, deactivates, sees inactive rows and reactivates without changing code', async () => {
          assert.equal((await call(`/api/assets/${first.id}`, { token: tokens.ADMIN, method: 'PATCH', body: { name: 'Updated Printer' } })).status, 200);
          assert.equal((await call(`/api/assets/${first.id}`, { token: tokens.ADMIN, method: 'PATCH', body: { assetCode: 'CHANGED' } })).status, 400);
          const removed = await call(`/api/assets/${first.id}`, { token: tokens.ADMIN, method: 'DELETE' });
          assert.equal(removed.status, 200); assert.equal(removed.data.asset.isActive, false);
          assert.equal(await tx.asset.count({ where: { id: first.id } }), 1);
          assert.equal((await call(`/api/assets/${first.id}`, { token: tokens.TECHNICIAN })).status, 404);
          assert.equal((await call(`/api/assets/code/${first.assetCode}`, { token: tokens.TECHNICIAN })).status, 404);
          assert.equal((await call('/api/assets?status=inactive', { token: tokens.TECHNICIAN })).status, 403);
          assert.equal((await call(`/api/assets/${first.id}`, { token: tokens.ADMIN })).status, 200);
          const restored = await call(`/api/assets/${first.id}`, { token: tokens.ADMIN, method: 'PATCH', body: { isActive: true } });
          assert.equal(restored.data.asset.isActive, true); assert.equal(restored.data.asset.assetCode, first.assetCode);
          assert.equal((await call(`/api/assets/${first.id}`, { token: tokens.TECHNICIAN })).status, 200);
        });
        await t.test('invalid UUID/body/pagination and missing asset have safe statuses', async () => {
          assert.equal((await call('/api/assets/not-a-uuid', { token: tokens.ADMIN })).status, 400);
          assert.equal((await call(`/api/assets/${randomUUID()}`, { token: tokens.ADMIN })).status, 404);
          assert.equal((await call('/api/assets', { token: tokens.ADMIN, method: 'POST', body: {} })).status, 400);
          assert.equal((await call('/api/assets?pageSize=1000', { token: tokens.ADMIN })).status, 400);
        });
      } finally { await new Promise((resolve) => server.close(resolve)); }
      throw rollback;
    }, { timeout: 20000 }), (error) => error === rollback);
  } finally { await disconnectDatabase(); }
});
