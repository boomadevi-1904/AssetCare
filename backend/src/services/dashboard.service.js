import { getPrisma } from '../config/database.js';
import { inspectionInclude, owned, safeWorkflow } from './workflow-common.js';

export function createDashboardService(db) {
  return { get: (actor) => safeWorkflow(async () => {
    const inspectionWhere = owned(actor);
    const maintenanceWhere = owned(actor, 'assignedTechnicianId');
    const [assets, technicians, conditions, reviews, maintenance, recentInspections, unreadNotifications] = await Promise.all([
      actor.role === 'ADMIN' ? db.asset.groupBy({ by: ['isActive'], _count: { _all: true } }) : [],
      actor.role === 'ADMIN' ? db.user.groupBy({ by: ['isActive', 'onboardingStatus'], where: { role: 'TECHNICIAN' }, _count: { _all: true } }) : [],
      db.inspection.groupBy({ by: ['condition'], where: inspectionWhere, _count: { _all: true } }),
      db.inspection.groupBy({ by: ['status'], where: inspectionWhere, _count: { _all: true } }),
      db.maintenanceRequest.groupBy({ by: ['status'], where: maintenanceWhere, _count: { _all: true } }),
      db.inspection.findMany({ where: inspectionWhere, include: inspectionInclude, take: 5, orderBy: [{ inspectedAt: 'desc' }, { id: 'desc' }] }),
      db.notification.count({ where: { userId: actor.id, isRead: false } }),
    ]);
    const sum = (rows, filter = () => true) => rows.filter(filter).reduce((n, r) => n + r._count._all, 0);
    const groups = (rows, key) => Object.fromEntries(rows.map((r) => [r[key], r._count._all]));
    return { generatedAt: new Date(), summary: { ...(actor.role === 'ADMIN' && { totalAssets: sum(assets), activeAssets: sum(assets, (r) => r.isActive), inactiveAssets: sum(assets, (r) => !r.isActive), totalTechnicians: sum(technicians), activeTechnicians: sum(technicians, (r) => r.isActive), pendingActivations: sum(technicians, (r) => r.isActive && r.onboardingStatus === 'PENDING_ACTIVATION') }), totalInspections: sum(reviews), pendingInspections: sum(reviews, (r) => r.status === 'PENDING'), approvedInspections: sum(reviews, (r) => r.status === 'APPROVED'), rejectedInspections: sum(reviews, (r) => r.status === 'REJECTED'), openMaintenanceRequests: sum(maintenance, (r) => r.status === 'OPEN'), completedMaintenanceRequests: sum(maintenance, (r) => r.status === 'COMPLETED'), assignedMaintenance: sum(maintenance, (r) => ['OPEN', 'IN_PROGRESS'].includes(r.status)), unreadNotifications }, conditions: groups(conditions, 'condition'), reviews: groups(reviews, 'status'), maintenance: groups(maintenance, 'status'), recentInspections };
  }) };
}
let service;
export function getDashboardService() { return service ??= createDashboardService(getPrisma()); }
