import { getPrisma } from '../config/database.js';
import { ApiError } from '../utils/api-error.js';
import { assertPrincipal, pagination, safeWorkflow } from './workflow-common.js';

export function createNotificationService(db) {
  return {
    list: (actor, query) => safeWorkflow(async () => {
      const where = { userId: actor.id };
      const [data, total] = await Promise.all([db.notification.findMany({ where, orderBy: [{ createdAt: 'desc' }, { id: 'desc' }], skip: (query.page - 1) * query.pageSize, take: query.pageSize, select: { id: true, title: true, message: true, type: true, inspectionId: true, maintenanceId: true, isRead: true, readAt: true, createdAt: true } }), db.notification.count({ where })]);
      return { data, pagination: pagination(query, total) };
    }),
    unread: (actor) => safeWorkflow(async () => ({ count: await db.notification.count({ where: { userId: actor.id, isRead: false } }) })),
    read: (actor, id) => safeWorkflow(async () => {
      if (!await db.notification.findFirst({ where: { id, userId: actor.id }, select: { id: true } })) throw new ApiError(404, 'Notification not found.');
      await db.notification.updateMany({ where: { id, userId: actor.id, isRead: false }, data: { isRead: true, readAt: new Date() } });
      return { read: true };
    }),
    readAll: (actor) => safeWorkflow(async () => ({ updated: (await db.notification.updateMany({ where: { userId: actor.id, isRead: false }, data: { isRead: true, readAt: new Date() } })).count })),
    register: (actor, token, platform) => safeWorkflow(() => db.$transaction(async (tx) => {
      await assertPrincipal(tx, actor);
      await tx.$queryRaw`SELECT pg_advisory_xact_lock(hashtextextended(${token}, 1))::text AS locked`;
      const previous = await tx.deviceToken.findUnique({ where: { token }, select: { userId: true, deviceId: true, isActive: true } });
      if (previous?.isActive && (previous.userId !== actor.id || previous.deviceId !== (actor.deviceId ?? null))) throw new ApiError(409, 'Push token belongs to a different session owner.');
      await tx.deviceToken.updateMany({ where: { userId: actor.id, deviceId: actor.deviceId ?? null, token: { not: token } }, data: { isActive: false } });
      // Browser push is deliberately disabled; ADMIN Android tokens are account-scoped.
      await tx.deviceToken.upsert({ where: { token }, create: { token, platform, userId: actor.id, deviceId: actor.deviceId ?? null }, update: { userId: actor.id, deviceId: actor.deviceId ?? null, isActive: true, updatedAt: new Date() } });
      return { registered: true };
    })),
    unregister: (actor, token) => safeWorkflow(async () => {
      await db.deviceToken.updateMany({ where: { userId: actor.id, token, deviceId: actor.deviceId ?? null }, data: { isActive: false } });
      return { removed: true };
    }),
  };
}
let service;
export function getNotificationService() { return service ??= createNotificationService(getPrisma()); }
