import { getPrisma } from '../config/database.js';
import { ApiError, databaseUnavailable } from '../utils/api-error.js';

export const technicianSelect = {
  id: true, name: true, email: true, phoneNumber: true, employeeId: true,
  role: true, isActive: true, onboardingStatus: true, lockedUntil: true,
  createdAt: true, updatedAt: true,
};
export const deviceSelect = { id: true, userId: true, deviceName: true, platform: true, isActive: true, registeredAt: true, lastUsedAt: true, revokedAt: true, lockedUntil: true };
export async function lockUser(tx, id) {
  await tx.$queryRaw`SELECT id FROM users WHERE id = ${id}::uuid FOR UPDATE`;
}
export async function revokeAccess(tx, userId) {
  const now = new Date();
  await tx.session.updateMany({ where: { userId, revokedAt: null }, data: { revokedAt: now } });
  await tx.registeredDevice.updateMany({ where: { userId, isActive: true }, data: { isActive: false, revokedAt: now } });
  await tx.activationChallenge.updateMany({ where: { userId, revokedAt: null, consumedAt: null }, data: { revokedAt: now } });
  await tx.deviceToken.updateMany({ where: { userId, isActive: true }, data: { isActive: false } });
}
export const audit = (tx, actorId, targetId, action) => tx.securityAudit.create({ data: { actorId, targetId, action } });
export async function safeOperation(fn) {
  try { return await fn(); } catch (error) {
    if (error instanceof ApiError) throw error;
    if (error.code === 'P2002') throw new ApiError(409, 'Phone number, employee ID or email already exists.');
    throw databaseUnavailable();
  }
}
export async function findTechnician(tx, id) {
  const user = await tx.user.findUnique({ where: { id }, select: technicianSelect });
  if (!user || user.role !== 'TECHNICIAN') throw new ApiError(404, 'Technician not found.');
  return user;
}
export function createTechnicianService(db) {
  const mutate = (actor, id, action, fn) => safeOperation(() => db.$transaction(async (tx) => {
    await lockUser(tx, id);
    const user = await findTechnician(tx, id);
    const result = await fn(tx, user);
    await audit(tx, actor.id, id, action);
    return result;
  }));
  return {
    list(query) { return safeOperation(async () => {
      const where = { role: 'TECHNICIAN' };
      if (['active', 'inactive'].includes(query.status)) where.isActive = query.status === 'active';
      else if (query.status !== 'all') where.onboardingStatus = query.status;
      if (query.search) where.OR = ['name', 'phoneNumber', 'employeeId'].map((field) => ({ [field]: { contains: query.search, mode: 'insensitive' } }));
      const [data, total, active, pending, totalTechnicians] = await Promise.all([
        db.user.findMany({ where, select: technicianSelect, orderBy: [{ createdAt: 'desc' }, { id: 'asc' }], skip: (query.page - 1) * query.pageSize, take: query.pageSize }),
        db.user.count({ where }), db.user.count({ where: { role: 'TECHNICIAN', isActive: true } }),
        db.user.count({ where: { role: 'TECHNICIAN', isActive: true, onboardingStatus: 'PENDING_ACTIVATION' } }),
        db.user.count({ where: { role: 'TECHNICIAN' } }),
      ]);
      return { data, pagination: { page: query.page, pageSize: query.pageSize, total, hasNextPage: query.page * query.pageSize < total }, summary: { totalTechnicians, activeTechnicians: active, pendingActivation: pending } };
    }); },
    get: (id) => safeOperation(() => findTechnician(db, id)),
    create: (actor, data) => safeOperation(() => db.$transaction(async (tx) => {
      const user = await tx.user.create({ data: { ...data, role: 'TECHNICIAN' }, select: technicianSelect });
      await audit(tx, actor.id, user.id, 'TECHNICIAN_CREATED'); return user;
    })),
    update: (actor, id, data) => mutate(actor, id, 'TECHNICIAN_UPDATED', async (tx, user) => {
      if (data.phoneNumber && data.phoneNumber !== user.phoneNumber) {
        await revokeAccess(tx, id); data = { ...data, onboardingStatus: 'RESET_REQUIRED' };
      }
      return tx.user.update({ where: { id }, data, select: technicianSelect });
    }),
    deactivate: (actor, id) => mutate(actor, id, 'TECHNICIAN_DEACTIVATED', async (tx) => {
      await revokeAccess(tx, id);
      return tx.user.update({ where: { id }, data: { isActive: false, onboardingStatus: 'RESET_REQUIRED' }, select: technicianSelect });
    }),
    reactivate: (actor, id) => mutate(actor, id, 'TECHNICIAN_REACTIVATED', (tx) => tx.user.update({ where: { id }, data: { isActive: true }, select: technicianSelect })),
    unlock: (actor, id) => mutate(actor, id, 'TECHNICIAN_UNLOCKED', async (tx) => {
      await tx.registeredDevice.updateMany({ where: { userId: id }, data: { failedPinAttempts: 0, lockedUntil: null } });
      return tx.user.update({ where: { id }, data: { failedLoginAttempts: 0, lockedUntil: null }, select: technicianSelect });
    }),
    devices: (id) => safeOperation(async () => { await findTechnician(db, id); return db.registeredDevice.findMany({ where: { userId: id }, select: deviceSelect, orderBy: { registeredAt: 'desc' } }); }),
    revokeDevice: (actor, id, deviceId) => mutate(actor, id, 'DEVICE_REVOKED', async (tx) => {
      const device = await tx.registeredDevice.findFirst({ where: { id: deviceId, userId: id } });
      if (!device) throw new ApiError(404, 'Device not found.');
      const now = new Date();
      await tx.session.updateMany({ where: { deviceId, revokedAt: null }, data: { revokedAt: now } });
      await tx.registeredDevice.update({ where: { id: deviceId }, data: { isActive: false, revokedAt: now } });
      await tx.deviceToken.updateMany({ where: { deviceId }, data: { isActive: false } });
      await tx.activationChallenge.updateMany({ where: { userId: id, consumedAt: null, revokedAt: null }, data: { revokedAt: now } });
      await tx.user.update({ where: { id }, data: { onboardingStatus: 'RESET_REQUIRED' } });
      return { revoked: true };
    }),
  };
}
let service;
export function getTechnicianService() { return service ??= createTechnicianService(getPrisma()); }
