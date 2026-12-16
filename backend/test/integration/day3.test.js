import test from 'node:test';
import assert from 'node:assert/strict';
import bcrypt from 'bcrypt';
import { randomBytes, randomUUID } from 'node:crypto';
import { getPrisma, disconnectDatabase } from '../../src/config/database.js';
import { createTechnicianService } from '../../src/services/technician.service.js';
import { createTechnicianAuthService } from '../../src/services/technician-auth.service.js';
import { createAuthService } from '../../src/services/auth.service.js';

test('Day 3 real PostgreSQL onboarding, device PIN and session lifecycle (intentional rollback)', async (t) => {
  const db = getPrisma(), rollback = new Error('Day 3 intentional rollback');
  try {
    await assert.rejects(db.$transaction(async (tx) => {
      // Service transactions join this outer rollback; production uses real transactions.
      const scoped = new Proxy(tx, { get(target, key) { return key === '$transaction' ? (fn) => fn(tx) : Reflect.get(target, key); } });
      const config = { secret: randomBytes(32), pepper: randomBytes(32), rounds: 4, ttl: 3600, issuer: 'test', audience: 'test', activationTtl: 300, maxAttempts: 5, lockSeconds: 900 };
      const adminPassword = randomBytes(24).toString('base64url');
      const admin = await tx.user.create({ data: { name: 'Isolated admin', email: `${randomUUID()}@example.invalid`, role: 'ADMIN', onboardingStatus: 'ACTIVE', passwordHash: await bcrypt.hash(adminPassword, 4) } });
      const management = createTechnicianService(scoped), technician = createTechnicianAuthService({ db: scoped, config }), auth = createAuthService({ db: scoped, config });
      const phone = '+999' + String(Date.now()).slice(-10);
      let user, issued, grant, registered, login;
      const pin = [0, 4, 9, 2, 7, 3].join('');
      const device = { deviceIdentifier: randomUUID(), deviceName: 'Rollback device', platform: 'android' };
      await t.test('admin authentication, technician creation without email and safe list/search', async () => {
        const result = await auth.login({ email: admin.email, password: adminPassword });
        assert.equal((await auth.authenticate(result.accessToken)).role, 'ADMIN');
        user = await management.create(admin, { name: 'Isolated technician', phoneNumber: phone, employeeId: `T-${randomUUID().slice(0, 12)}` });
        assert.equal(user.email, null); assert.equal(user.onboardingStatus, 'PENDING_ACTIVATION');
        assert.equal('passwordHash' in user, false);
        assert.equal((await management.list({ search: phone, status: 'all', page: 1, pageSize: 20 })).pagination.total, 1);
      });
      await t.test('duplicate phone and employee rejected with safe conflict', async () => {
        for (const data of [{ phoneNumber: phone }, { employeeId: user.employeeId, phoneNumber: '+999' + String(Date.now() + 1).slice(-10) }]) {
          await tx.$executeRawUnsafe('SAVEPOINT duplicate_identity');
          await assert.rejects(() => management.create(admin, { name: 'Duplicate', ...data }), (e) => e.status === 409);
          await tx.$executeRawUnsafe('ROLLBACK TO SAVEPOINT duplicate_identity');
        }
      });
      await t.test('regeneration, invalid attempts, expiry and one-time verification', async () => {
        const previous = await technician.issue(admin, user.id);
        issued = await technician.issue(admin, user.id);
        assert.equal(await tx.activationChallenge.count({ where: { userId: user.id, revokedAt: { not: null } } }), 1);
        const wrong = String((Number(issued.code) + 1) % 1000000).padStart(6, '0');
        await assert.rejects(() => technician.verify({ phoneNumber: phone, code: wrong }), (e) => e.status === 401);
        assert.equal((await tx.activationChallenge.findFirst({ where: { userId: user.id, revokedAt: null } })).failedAttempts, 1);
        assert.equal(typeof previous.code, 'string');
        await tx.activationChallenge.updateMany({ where: { userId: user.id, revokedAt: null }, data: { expiresAt: new Date(Date.now() - 1000) } });
        await assert.rejects(() => technician.verify({ phoneNumber: phone, code: issued.code }), (e) => e.status === 401);
        issued = await technician.issue(admin, user.id);
        grant = await technician.verify({ phoneNumber: phone, code: issued.code });
        await assert.rejects(() => technician.verify({ phoneNumber: phone, code: issued.code }), (e) => e.status === 401);
        await assert.rejects(() => auth.authenticate(grant.onboardingCredential), (e) => e.status === 401);
      });
      await t.test('transactional PIN setup/device registration; no replay or plain credentials in database', async () => {
        registered = await technician.setPin({ ...device, ...grant, pin, confirmation: pin });
        assert.equal((await auth.authenticate(registered.accessToken)).id, user.id);
        await assert.rejects(() => technician.setPin({ ...device, ...grant, pin, confirmation: pin }), (e) => e.status === 401);
        const row = await tx.registeredDevice.findUnique({ where: { id: registered.device.id } });
        assert.notEqual(row.deviceCredentialHash, registered.deviceCredential);
        assert.notEqual(row.pinHash, pin);
        assert.equal('pinHash' in (await management.devices(user.id))[0], false);
      });
      const credentials = () => ({ phoneNumber: phone, deviceId: registered.device.id, deviceCredential: registered.deviceCredential, pin });
      await t.test('wrong device secret cannot lock another account; PIN attempts persist and ADMIN unlocks', async () => {
        for (let i = 0; i < 6; i++) await assert.rejects(() => technician.pinLogin({ ...credentials(), deviceCredential: randomBytes(32).toString('base64url') }), (e) => e.status === 401);
        assert.equal((await tx.user.findUnique({ where: { id: user.id } })).failedLoginAttempts, 0);
        for (let i = 0; i < 5; i++) await assert.rejects(() => technician.pinLogin({ ...credentials(), pin: '483927' }), (e) => e.status === (i === 4 ? 423 : 401));
        await assert.rejects(() => technician.pinLogin(credentials()), (e) => e.status === 423);
        await management.unlock(admin, user.id);
        login = await technician.pinLogin(credentials());
        assert.equal((await auth.authenticate(login.accessToken)).id, user.id);
      });
      await t.test('logout revokes session but preserves device and allows PIN login', async () => {
        await auth.logout(await auth.authenticate(login.accessToken));
        await assert.rejects(() => auth.authenticate(login.accessToken), (e) => e.status === 401);
        login = await technician.pinLogin(credentials());
      });
      await t.test('PIN reset immediately revokes old session/device; new activation replaces registration', async () => {
        issued = await technician.issue(admin, user.id, true);
        await assert.rejects(() => auth.authenticate(login.accessToken), (e) => e.status === 401);
        await assert.rejects(() => technician.pinLogin(credentials()), (e) => e.status === 401);
        grant = await technician.verify({ phoneNumber: phone, code: issued.code });
        registered = await technician.setPin({ ...device, ...grant, pin, confirmation: pin });
        assert.equal(await tx.registeredDevice.count({ where: { userId: user.id, isActive: true } }), 1);
      });
      await t.test('phone change, revocation, deactivation and reactivation never restore revoked access', async () => {
        await management.update(admin, user.id, { phoneNumber: '+999' + String(Date.now() + 2).slice(-10) });
        await assert.rejects(() => auth.authenticate(registered.accessToken), (e) => e.status === 401);
        await management.revokeDevice(admin, user.id, registered.device.id);
        await management.deactivate(admin, user.id); await management.reactivate(admin, user.id);
        await assert.rejects(() => technician.pinLogin(credentials()), (e) => e.status === 401);
        assert.ok(await tx.securityAudit.count({ where: { targetId: user.id } }) > 0);
      });
      throw rollback;
    }, { timeout: 60000 }), (e) => e === rollback);
  } finally { await disconnectDatabase(); }
});
