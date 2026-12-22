import { getPrisma } from '../config/database.js';
import { ApiError } from '../utils/api-error.js';
import { assertPrincipal, maintenanceInclude, notify, notifyAdmins, owned, pagination, safeWorkflow } from './workflow-common.js';

export function createMaintenanceService(db) {
  const get = async (tx, actor, id) => {
    const row = await tx.maintenanceRequest.findFirst({ where: { id, ...owned(actor, 'assignedTechnicianId') }, include: maintenanceInclude });
    if (!row) throw new ApiError(404, 'Maintenance request not found.');
    return row;
  };
  const eligible = async (tx, id) => {
    await tx.$queryRaw`SELECT id FROM users WHERE id = ${id}::uuid FOR SHARE`;
    const user = await tx.user.findFirst({ where: { id, role: 'TECHNICIAN', isActive: true, onboardingStatus: 'ACTIVE' }, select: { id: true } });
    if (!user) throw new ApiError(400, 'Assign an active, activated technician.');
  };
  const event = (tx, row, type, suffix = '') => notify(tx, { userId: row.assignedTechnicianId, maintenanceId: row.id, type, eventKey: `${type}:${row.id}:${suffix}`, title: 'Maintenance update', message: 'Open assigned maintenance to view your work update.' });
  return {
    get: (actor, id) => safeWorkflow(() => get(db, actor, id)),
    list: (actor, query) => safeWorkflow(async () => {
      const where = { ...owned(actor, 'assignedTechnicianId'), ...(query.status && { status: query.status }), ...(query.assetId && { assetId: query.assetId }) };
      const [data, total] = await Promise.all([db.maintenanceRequest.findMany({ where, include: maintenanceInclude, orderBy: [{ createdAt: 'desc' }, { id: 'desc' }], skip: (query.page - 1) * query.pageSize, take: query.pageSize }), db.maintenanceRequest.count({ where })]);
      return { data, pagination: pagination({ page: query.page, pageSize: query.pageSize }, total) };
    }),
    create: (actor, data) => safeWorkflow(() => db.$transaction(async (tx) => {
      if (actor.role !== 'ADMIN') throw new ApiError(403, 'ADMIN permission required.');
      await assertPrincipal(tx, actor); await eligible(tx, data.assignedTechnicianId);
      const asset = await tx.asset.findUnique({ where: { id: data.assetId }, select: { isActive: true } });
      if (!asset?.isActive) throw new ApiError(400, 'An active asset is required.');
      if (data.inspectionId) {
        const inspection = await tx.inspection.findUnique({ where: { id: data.inspectionId }, select: { assetId: true, maintenanceRequired: true } });
        if (!inspection || inspection.assetId !== data.assetId || !inspection.maintenanceRequired) throw new ApiError(400, 'Inspection must match the asset and request maintenance.');
      }
      const row = await tx.maintenanceRequest.create({ data: { ...data, createdById: actor.id }, include: maintenanceInclude });
      await event(tx, row, 'MAINTENANCE_ASSIGNED'); return row;
    })),
    update: (actor, id, data) => safeWorkflow(() => db.$transaction(async (tx) => {
      if (actor.role !== 'ADMIN') throw new ApiError(403, 'ADMIN permission required.');
      await assertPrincipal(tx, actor);
      if (data.assignedTechnicianId) await eligible(tx, data.assignedTechnicianId);
      const prior = await get(tx, actor, id);
      const result = await tx.maintenanceRequest.updateMany({ where: { id, status: 'OPEN', updatedAt: prior.updatedAt }, data });
      if (result.count !== 1) throw new ApiError(409, 'Only unchanged open work can be edited or reassigned.');
      const row = await get(tx, actor, id);
      if (data.assignedTechnicianId && data.assignedTechnicianId !== prior.assignedTechnicianId) {
        await event(tx, row, 'MAINTENANCE_REASSIGNED', row.updatedAt.toISOString());
        await event(tx, prior, 'MAINTENANCE_UNASSIGNED', row.updatedAt.toISOString());
      }
      return row;
    })),
    transition: (actor, id, action, remarks) => safeWorkflow(() => db.$transaction(async (tx) => {
      await assertPrincipal(tx, actor);
      if ((action === 'cancel' && actor.role !== 'ADMIN') || (action !== 'cancel' && actor.role !== 'TECHNICIAN')) throw new ApiError(403, 'Insufficient permissions.');
      const row = await get(tx, actor, id);
      const status = { start: 'IN_PROGRESS', complete: 'COMPLETED', cancel: 'CANCELLED' }[action];
      const allowed = action === 'start' ? ['OPEN'] : action === 'complete' ? ['IN_PROGRESS'] : ['OPEN', 'IN_PROGRESS'];
      const changed = await tx.maintenanceRequest.updateMany({ where: { id, status: { in: allowed }, ...(actor.role === 'TECHNICIAN' && { assignedTechnicianId: actor.id }) }, data: { status, ...(action === 'complete' && { resolutionRemarks: remarks, completedAt: new Date() }), ...(action === 'cancel' && { cancellationReason: remarks }) } });
      if (changed.count !== 1) throw new ApiError(409, 'Maintenance status changed. Refresh before retrying.');
      await event(tx, row, `MAINTENANCE_${status}`);
      if (action !== 'cancel') await notifyAdmins(tx, { eventKey: `maintenance:${id}:${status}`, maintenanceId: id, type: `MAINTENANCE_${status}`, title: 'Maintenance progress', message: 'A maintenance request has changed status.' });
      return get(tx, actor, id);
    })),
  };
}
let service;
export function getMaintenanceService() { return service ??= createMaintenanceService(getPrisma()); }
