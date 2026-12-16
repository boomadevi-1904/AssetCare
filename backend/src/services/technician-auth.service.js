import bcrypt from 'bcrypt';
import { createHmac, randomBytes, randomInt, randomUUID, timingSafeEqual } from 'node:crypto';
import { getPrisma } from '../config/database.js';
import { readAuthConfig } from '../config/auth.js';
import { ApiError } from '../utils/api-error.js';
import { invalid, uuidPattern } from '../utils/validation.js';
import { audit, findTechnician, lockUser, revokeAccess, safeOperation } from './technician.service.js';
import { issueSession, safeUserSelect } from './session.service.js';
import { phoneNumber } from '../utils/technician-validation.js';

export function validatePin(pin, confirmation = pin) {
  if (typeof pin !== 'string' || !/^\d{6}$/.test(pin)) invalid('PIN must contain exactly six digits.');
  if (pin !== confirmation) invalid('PIN confirmation must match.');
  if (/^(\d)\1{5}$/.test(pin) || ['0123456789012345', '9876543210987654'].some((s) => s.includes(pin))
      || ['121212', '112233', '123123', '123321', '654654', '159753', '147258', '258369', '085200', '696969', '101010'].includes(pin)) invalid('Choose a less predictable PIN.');
  return pin;
}
export function createTechnicianAuthService({ db, config }) {
  const digest = (domain, value) => createHmac('sha256', config.pepper).update(`${domain}:${value}`).digest('hex');
  const same = (a, b) => typeof a === 'string' && typeof b === 'string' && a.length === b.length && timingSafeEqual(Buffer.from(a), Buffer.from(b));
  const invalidActivation = () => new ApiError(401, 'Activation code is invalid, expired or unavailable. Contact ADMIN.');
  const invalidLogin = () => new ApiError(401, 'PIN or registered device is invalid. Contact ADMIN if access was revoked.');
  const transaction = (fn) => safeOperation(() => db.$transaction(fn, { timeout: 10000 }));
  // Persist counters before throwing: throwing inside a transaction rolls them back.
  const outcome = async (fn) => { const result = await transaction(fn); if (result.error) throw result.error; return result; };
  const service = {
    issue: (actor, id, reset = false) => transaction(async (tx) => {
      await lockUser(tx, id);
      const user = await findTechnician(tx, id);
      if (!user.isActive || !user.phoneNumber) throw new ApiError(409, 'An active technician with a phone number is required.');
      let purpose = reset ? 'PIN_RESET' : user.onboardingStatus === 'PENDING_ACTIVATION' ? 'ACTIVATION' : 'NEW_DEVICE';
      const now = new Date();
      if (reset) {
        await revokeAccess(tx, id);
        await tx.user.update({ where: { id }, data: { onboardingStatus: 'RESET_REQUIRED' } });
      } else await tx.activationChallenge.updateMany({ where: { userId: id, consumedAt: null, revokedAt: null }, data: { revokedAt: now } });
      const challengeId = randomUUID(), code = String(randomInt(0, 1000000)).padStart(6, '0');
      const expiresAt = new Date(Date.now() + config.activationTtl * 1000);
      await tx.activationChallenge.create({ data: { id: challengeId, userId: id, codeHash: digest('activation', `${challengeId}:${purpose}:${code}`), purpose, expiresAt, createdById: actor.id } });
      await audit(tx, actor.id, id, reset ? 'PIN_RESET_ISSUED' : 'ACTIVATION_ISSUED');
      // Local admin handoff only. A future SMS adapter must never masquerade as delivery today.
      return { technicianName: user.name, phoneNumber: user.phoneNumber, code, purpose, expiresAt, delivery: 'ADMIN_HANDOFF' };
    }),
    verify: ({ phoneNumber: phone, code }) => {
      phone = phoneNumber(phone);
      if (typeof code !== 'string' || !/^\d{6}$/.test(code)) invalid('Enter the six-digit admin-issued code.');
      return outcome(async (tx) => {
        const user = await tx.user.findUnique({ where: { phoneNumber: phone } });
        if (!user) return { error: invalidActivation() };
        await lockUser(tx, user.id);
        const current = await tx.user.findUnique({ where: { id: user.id } });
        if (current.phoneNumber !== phone || current.role !== 'TECHNICIAN' || !current.isActive) return { error: invalidActivation() };
        const challenge = await tx.activationChallenge.findFirst({ where: { userId: user.id, consumedAt: null, revokedAt: null }, orderBy: { createdAt: 'desc' } });
        if (!challenge || challenge.expiresAt <= new Date() || challenge.verifiedAt || challenge.failedAttempts >= config.maxAttempts) return { error: invalidActivation() };
        if (!same(challenge.codeHash, digest('activation', `${challenge.id}:${challenge.purpose}:${code}`))) {
          await tx.activationChallenge.update({ where: { id: challenge.id }, data: { failedAttempts: { increment: 1 } } });
          return { error: invalidActivation() };
        }
        const secret = randomBytes(32).toString('base64url');
        const expiresAt = new Date(Math.min(challenge.expiresAt.getTime(), Date.now() + 180000));
        await tx.activationChallenge.update({ where: { id: challenge.id }, data: { verifiedAt: new Date(), grantHash: digest('onboarding', secret), grantExpiresAt: expiresAt } });
        return { onboardingCredential: `${challenge.id}.${secret}`, purpose: challenge.purpose, expiresAt };
      });
    },
    setPin: ({ onboardingCredential, pin, confirmation, deviceIdentifier, deviceName, platform }) => {
      if (typeof confirmation !== 'string') invalid('PIN confirmation is required.');
      validatePin(pin, confirmation);
      if (typeof onboardingCredential !== 'string' || !/^[0-9a-f-]{36}\.[A-Za-z0-9_-]{43}$/.test(onboardingCredential)) invalid();
      if (!uuidPattern.test(deviceIdentifier) || typeof deviceName !== 'string' || !deviceName.trim() || deviceName.length > 120 || /[\x00-\x1f]/.test(deviceName) || platform !== 'android') invalid('An Android installation is required.');
      const [challengeId, grant] = onboardingCredential.split('.');
      if (!uuidPattern.test(challengeId)) invalid();
      return transaction(async (tx) => {
        const first = await tx.activationChallenge.findUnique({ where: { id: challengeId } });
        if (!first) throw invalidActivation();
        await lockUser(tx, first.userId);
        const c = await tx.activationChallenge.findUnique({ where: { id: challengeId } });
        const user = await tx.user.findUnique({ where: { id: c.userId }, select: safeUserSelect });
        if (!user?.isActive || user.role !== 'TECHNICIAN' || !c.verifiedAt || c.consumedAt || c.revokedAt || !c.grantExpiresAt || c.grantExpiresAt <= new Date() || c.expiresAt <= new Date() || !same(c.grantHash, digest('onboarding', grant))) throw invalidActivation();
        await revokeAccess(tx, user.id);
        const credential = randomBytes(32).toString('base64url');
        const device = await tx.registeredDevice.create({ data: { userId: user.id, deviceIdentifier, deviceName: deviceName.trim(), platform, deviceCredentialHash: digest('device', credential), pinHash: await bcrypt.hash(digest('pin', pin), config.rounds), lastUsedAt: new Date() } });
        await tx.activationChallenge.update({ where: { id: c.id }, data: { consumedAt: new Date(), grantHash: null } });
        const updated = await tx.user.update({ where: { id: user.id }, data: { onboardingStatus: 'ACTIVE', failedLoginAttempts: 0, lockedUntil: null }, select: safeUserSelect });
        await audit(tx, user.id, user.id, 'DEVICE_REGISTERED');
        return { ...await issueSession(tx, config, updated, device.id), device: { id: device.id, deviceName: device.deviceName, platform }, deviceCredential: credential };
      });
    },
    pinLogin: ({ phoneNumber: phone, deviceId, deviceCredential, pin }) => {
      phone = phoneNumber(phone);
      if (!uuidPattern.test(deviceId) || typeof deviceCredential !== 'string' || !/^[A-Za-z0-9_-]{43}$/.test(deviceCredential) || typeof pin !== 'string' || !/^\d{6}$/.test(pin)) invalid();
      return outcome(async (tx) => {
        const first = await tx.registeredDevice.findUnique({ where: { id: deviceId } });
        if (!first || !same(first.deviceCredentialHash, digest('device', deviceCredential))) return { error: invalidLogin() };
        await lockUser(tx, first.userId);
        const device = await tx.registeredDevice.findUnique({ where: { id: deviceId } });
        const user = await tx.user.findUnique({ where: { id: device.userId }, select: { ...safeUserSelect, lockedUntil: true, failedLoginAttempts: true } });
        if (!user || user.role !== 'TECHNICIAN') return { error: invalidLogin() };
        // The random device secret was validated before disclosing terminal state.
        if (!user.isActive) return { error: new ApiError(401, 'Account disabled. Contact ADMIN.', 'ACCOUNT_DISABLED') };
        if (!device.isActive || device.revokedAt) return { error: new ApiError(401, 'Device access revoked. Ask ADMIN for a new activation code.', 'DEVICE_REVOKED') };
        if (user.onboardingStatus !== 'ACTIVE') return { error: new ApiError(401, 'New activation is required. Contact ADMIN.', 'REACTIVATION_REQUIRED') };
        if (user.phoneNumber !== phone) return { error: invalidLogin() };
        if (device.lockedUntil > new Date() || user.lockedUntil > new Date()) return { error: new ApiError(423, 'Account temporarily locked. Try later or contact ADMIN.') };
        if (!await bcrypt.compare(digest('pin', pin), device.pinHash)) {
          const attempts = device.lockedUntil && device.lockedUntil <= new Date() ? 1 : device.failedPinAttempts + 1;
          const lockedUntil = attempts >= config.maxAttempts ? new Date(Date.now() + config.lockSeconds * 1000) : null;
          await tx.registeredDevice.update({ where: { id: deviceId }, data: { failedPinAttempts: attempts, lockedUntil } });
          await tx.user.update({ where: { id: user.id }, data: { failedLoginAttempts: attempts, lockedUntil } });
          return { error: lockedUntil ? new ApiError(423, 'Account temporarily locked. Try later or contact ADMIN.') : invalidLogin() };
        }
        await tx.registeredDevice.update({ where: { id: deviceId }, data: { failedPinAttempts: 0, lockedUntil: null, lastUsedAt: new Date() } });
        await tx.user.update({ where: { id: user.id }, data: { failedLoginAttempts: 0, lockedUntil: null } });
        // At most one live session per device.
        await tx.session.updateMany({ where: { deviceId, revokedAt: null }, data: { revokedAt: new Date() } });
        return issueSession(tx, config, user, deviceId);
      });
    },
    deregister: (user) => transaction(async (tx) => {
      await lockUser(tx, user.id); await revokeAccess(tx, user.id);
      await tx.user.update({ where: { id: user.id }, data: { onboardingStatus: 'RESET_REQUIRED' } });
      await audit(tx, user.id, user.id, 'DEVICE_DEREGISTERED');
      return { deregistered: true };
    }),
  };
  return service;
}
let service;
export function getTechnicianAuthService() { return service ??= createTechnicianAuthService({ db: getPrisma(), config: readAuthConfig() }); }
