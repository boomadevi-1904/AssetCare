import bcrypt from 'bcrypt';
import { randomBytes } from 'node:crypto';
import { readAuthConfig } from '../config/auth.js';
import { getPrisma } from '../config/database.js';
import { ApiError } from '../utils/api-error.js';
import { lockUser, safeOperation } from './technician.service.js';
import { issueSession, safeUserSelect, verifyAccess } from './session.service.js';
export { safeUserSelect } from './session.service.js';
export function createAuthService({ db, config }) {
  let dummyHash;
  return {
    login: ({ email, password }) => safeOperation(async () => {
      const user = await db.user.findUnique({ where: { email } });
      const fallback = await (dummyHash ??= bcrypt.hash(randomBytes(32).toString('hex'), config.rounds));
      const valid = await bcrypt.compare(password, user?.passwordHash ?? fallback);
      if (!user || !valid || user.role !== 'ADMIN' || !user.isActive) throw new ApiError(401, 'Invalid email or password.');
      return (db.$transaction ? (fn) => db.$transaction(fn) : (fn) => fn(db))(async (tx) => {
        await lockUser(tx, user.id);
        const current = await tx.user.findUnique({ where: { id: user.id }, select: { ...safeUserSelect, passwordHash: true } });
        if (!current?.isActive || current.role !== 'ADMIN' || current.passwordHash !== user.passwordHash) throw new ApiError(401, 'Invalid email or password.');
        return issueSession(tx, config, current);
      });
    }),
    authenticate: (token) => safeOperation(async () => {
      const c = verifyAccess(token, config);
      const session = await db.session.findUnique({ where: { id: c.sid }, include: { user: { select: safeUserSelect }, device: true } });
      if (!session || session.userId !== c.sub || session.user.role !== c.role) throw new ApiError(401, 'Invalid or expired session.');
      // Only a valid signed JWT bound to its DB session may learn revocation state.
      if (!session.user.isActive) throw new ApiError(401, 'Account disabled. Contact ADMIN.', 'ACCOUNT_DISABLED');
      if (c.role === 'TECHNICIAN') {
        if (!session.device || session.deviceId !== c.did || session.device.userId !== c.sub) throw new ApiError(401, 'Invalid or expired session.');
        if (!session.device.isActive || session.device.revokedAt) throw new ApiError(401, 'Device access revoked. Ask ADMIN for a new activation code.', 'DEVICE_REVOKED');
        if (session.user.onboardingStatus !== 'ACTIVE') throw new ApiError(401, 'New activation is required. Contact ADMIN.', 'REACTIVATION_REQUIRED');
      }
      if (session.revokedAt || session.expiresAt <= new Date()) throw new ApiError(401, 'Invalid or expired session.');
      return { ...session.user, sessionId: session.id, deviceId: session.deviceId };
    }),
    logout: (user) => safeOperation(() => db.$transaction(async (tx) => {
      await lockUser(tx, user.id);
      const result = await tx.session.updateMany({ where: { id: user.sessionId, userId: user.id, revokedAt: null }, data: { revokedAt: new Date() } });
      if (result.count) await tx.deviceToken.updateMany({ where: { userId: user.id, deviceId: user.deviceId ?? null }, data: { isActive: false } });
      return result;
    })),
    reauthenticate: (user, password) => safeOperation(async () => {
      const current = await db.user.findUnique({ where: { id: user.id } });
      if (current?.role !== 'ADMIN' || !current.isActive || !await bcrypt.compare(password, current.passwordHash)) throw new ApiError(401, 'Reauthentication failed.');
      await db.session.updateMany({ where: { id: user.sessionId, userId: user.id, revokedAt: null }, data: { reauthenticatedAt: new Date() } });
      return { reauthenticated: true };
    }),
    requireRecent: (user) => safeOperation(async () => {
      const session = await db.session.findUnique({ where: { id: user.sessionId } });
      if (!session || session.revokedAt || !session.reauthenticatedAt || Date.now() - session.reauthenticatedAt.getTime() > 300000) throw new ApiError(403, 'Confirm your administrator password before this action.');
    }),
  };
}
let service;
export function getAuthService() { return service ??= createAuthService({ db: getPrisma(), config: readAuthConfig() }); }
