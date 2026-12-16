import test from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import bcrypt from 'bcrypt';
import { getPrisma, disconnectDatabase } from '../../src/config/database.js';
import { createTechnicianService } from '../../src/services/technician.service.js';
import { createTechnicianAuthService } from '../../src/services/technician-auth.service.js';
import { createAuthService } from '../../src/services/auth.service.js';

// Separate service transactions must see committed fixture rows to contend on
// the same locks. Unlike rollback integration tests, this dedicated suite commits
// only uniquely identified test accounts and removes only those exact rows.
test('independent PostgreSQL transactions serialize Day 3 security state', async (t) => {
  assert.equal(process.env.NODE_ENV, 'development', 'Concurrency fixtures require local development mode.');
  const db = getPrisma(), marker = randomUUID();
  const config = { secret: randomBytes(32), pepper: randomBytes(32), rounds: 4, ttl: 3600, issuer: 'concurrency-test', audience: 'test', activationTtl: 300, maxAttempts: 5, lockSeconds: 900 };
  const manage = createTechnicianService(db), tech = createTechnicianAuthService({ db, config }), auth = createAuthService({ db, config });
  let admin, user, device;
  const pin = [0,4,9,2,7,3].join('');
  const setup = (grant) => ({ onboardingCredential: grant.onboardingCredential, pin, confirmation: pin, deviceIdentifier: randomUUID(), deviceName: 'Isolated concurrency fixture', platform: 'android' });
  const race = async (work) => {
    const results = await Promise.allSettled([work(), work()]);
    assert.equal(results.filter((r) => r.status === 'fulfilled').length, 1);
    const failure = results.find((r) => r.status === 'rejected'); assert.equal(failure?.reason.status, 401);
    return results.find((r) => r.status === 'fulfilled').value;
  };
  try {
    admin = await db.user.create({ data: { name: 'Isolated concurrency ADMIN', email: `${marker}@example.invalid`, role: 'ADMIN', onboardingStatus: 'ACTIVE', passwordHash: await bcrypt.hash(randomBytes(24).toString('hex'), 4) } });
    user = await manage.create(admin, { name: 'Isolated concurrency technician', phoneNumber: '+999' + String(BigInt('0x' + randomBytes(6).toString('hex'))).padStart(12,'0').slice(-12), employeeId: `RACE-${marker.slice(0, 16)}` });
    let grant;
    await t.test('concurrent challenge verification yields exactly one grant; code replay rejected', async () => {
      const code = await tech.issue(admin, user.id);
      grant = await race(() => tech.verify({ phoneNumber: user.phoneNumber, code: code.code }));
      await assert.rejects(() => tech.verify({ phoneNumber: user.phoneNumber, code: code.code }), (e) => e.status === 401);
      assert.equal(await db.activationChallenge.count({ where: { userId: user.id, verifiedAt: { not: null } } }), 1);
    });
    await t.test('concurrent PIN setup consumes grant exactly once', async () => {
      device = await race(() => tech.setPin(setup(grant)));
      assert.equal(await db.registeredDevice.count({ where: { userId: user.id, isActive: true } }), 1);
      assert.equal(await db.session.count({ where: { userId: user.id, revokedAt: null } }), 1);
      await assert.rejects(() => tech.setPin(setup(grant)), (e) => e.status === 401);
    });
    await t.test('concurrent replacement revokes old device and session atomically', async () => {
      const old = device;
      const issued = await tech.issue(admin, user.id);
      grant = await tech.verify({ phoneNumber: user.phoneNumber, code: issued.code });
      device = await race(() => tech.setPin(setup(grant)));
      assert.notEqual(device.device.id, old.device.id);
      assert.equal(await db.registeredDevice.count({ where: { userId: user.id, isActive: true } }), 1);
      await assert.rejects(() => auth.authenticate(old.accessToken), (e) => e.status === 401 && e.code === 'DEVICE_REVOKED');
      assert.equal((await auth.authenticate(device.accessToken)).id, user.id);
    });
    const credentials = () => ({ phoneNumber: user.phoneNumber, deviceId: device.device.id, deviceCredential: device.deviceCredential, pin });
    await t.test('concurrent failed PINs persist all attempts without lost increments', async () => {
      const failures = await Promise.allSettled(Array.from({ length: 7 }, () => tech.pinLogin({ ...credentials(), pin: [4,8,3,9,2,7].join('') })));
      assert.equal(failures.filter((r) => r.status === 'fulfilled').length, 0);
      assert.equal(failures.filter((r) => r.status === 'rejected' && r.reason.status === 401).length, 4);
      assert.equal(failures.filter((r) => r.status === 'rejected' && r.reason.status === 423).length, 3);
      const row = await db.registeredDevice.findUnique({ where: { id: device.device.id } });
      assert.equal(row.failedPinAttempts, 5); assert.ok(row.lockedUntil > new Date());
      assert.equal((await db.user.findUnique({ where: { id: user.id } })).failedLoginAttempts, 5);
    });
    await t.test('logout and device revocation reject every old session; incorrect secret never discloses revocation', async () => {
      await manage.unlock(admin, user.id);
      const login = await tech.pinLogin(credentials());
      await auth.logout(await auth.authenticate(login.accessToken));
      await assert.rejects(() => auth.authenticate(login.accessToken), (e) => e.status === 401 && !e.code);
      const next = await tech.pinLogin(credentials());
      await manage.revokeDevice(admin, user.id, device.device.id);
      await assert.rejects(() => auth.authenticate(next.accessToken), (e) => e.code === 'DEVICE_REVOKED');
      await assert.rejects(() => tech.pinLogin(credentials()), (e) => e.code === 'DEVICE_REVOKED');
      await assert.rejects(() => tech.pinLogin({ ...credentials(), deviceCredential: randomBytes(32).toString('base64url') }), (e) => e.status === 401 && !e.code);
    });
  } finally {
    try {
      await db.$transaction(async (tx) => {
        if (user && await tx.user.findFirst({ where: { id: user.id, employeeId: `RACE-${marker.slice(0, 16)}` } })) {
          await tx.session.deleteMany({ where: { userId: user.id } });
          await tx.registeredDevice.deleteMany({ where: { userId: user.id } });
          await tx.activationChallenge.deleteMany({ where: { userId: user.id } });
          await tx.securityAudit.deleteMany({ where: { targetId: user.id } });
          await tx.user.delete({ where: { id: user.id } });
        }
        if (admin) await tx.user.deleteMany({ where: { id: admin.id, email: `${marker}@example.invalid` } });
      });
    } finally { await disconnectDatabase(); }
  }
});
