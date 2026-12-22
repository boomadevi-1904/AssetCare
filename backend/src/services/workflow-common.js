import { ApiError, databaseUnavailable } from '../utils/api-error.js';
import { safeUserSelect } from './session.service.js';

export const personSelect = { id: true, name: true, employeeId: true };
export const assetSelect = { id: true, name: true, assetCode: true, category: true, location: true, description: true, isActive: true };
export const attachmentSelect = { id: true, originalFileName: true, mimeType: true, size: true, checksum: true, createdAt: true };
export const inspectionInclude = { asset: { select: assetSelect }, technician: { select: personSelect }, reviewer: { select: personSelect }, attachments: { select: attachmentSelect } };
export const maintenanceInclude = { asset: { select: assetSelect }, assignedTechnician: { select: personSelect }, createdBy: { select: personSelect } };
export async function safeWorkflow(fn) {
  try { return await fn(); } catch (error) {
    if (error instanceof ApiError) throw error;
    if (error.name === 'StorageError') throw new ApiError(503, 'Photo storage is temporarily unavailable. Retry this submission.');
    if (error.code === 'P2002') throw new ApiError(409, 'The record already exists. Refresh to reconcile.');
    if (error.code === 'P2025') throw new ApiError(404, 'Record not found.');
    throw databaseUnavailable();
  }
}
// Revocation and account mutation use this same row lock. Recheck after acquiring it.
export async function assertPrincipal(tx, actor) {
  // Conflicts with reset/revocation's FOR UPDATE, while allowing notification
  // foreign-key checks to take KEY SHARE without cross-user deadlocks.
  await tx.$queryRaw`SELECT id FROM users WHERE id = ${actor.id}::uuid FOR NO KEY UPDATE`;
  const session = await tx.session.findUnique({ where: { id: actor.sessionId }, include: { user: { select: safeUserSelect }, device: { select: { id: true, isActive: true, revokedAt: true, userId: true } } } });
  if (!session || session.userId !== actor.id || session.user.role !== actor.role || session.revokedAt || session.expiresAt <= new Date()) throw new ApiError(401, 'Session expired.');
  if (!session.user.isActive) throw new ApiError(401, 'Account disabled.', 'ACCOUNT_DISABLED');
  if (actor.role === 'TECHNICIAN' && (!session.device?.isActive || session.device.revokedAt || session.device.userId !== actor.id || session.deviceId !== actor.deviceId || session.user.onboardingStatus !== 'ACTIVE')) throw new ApiError(401, 'Device revoked.', 'DEVICE_REVOKED');
}
export async function notify(tx, { userId, eventKey, type, inspectionId, maintenanceId, title, message }) {
  return tx.notification.create({ data: { userId, eventKey, type, inspectionId, maintenanceId, title, message, outbox: { create: {} } } });
}
export async function notifyAdmins(tx, event) {
  const admins = await tx.user.findMany({ where: { role: 'ADMIN', isActive: true }, select: { id: true } });
  for (const admin of admins) await notify(tx, { ...event, userId: admin.id, eventKey: `${event.eventKey}:${admin.id}` });
}
export function pagination(query, total) { return { ...query, total, hasNextPage: query.page * query.pageSize < total }; }
export function owned(actor, field = 'technicianId') { return actor.role === 'ADMIN' ? {} : { [field]: actor.id }; }
