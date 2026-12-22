import { createHash, randomUUID } from 'node:crypto';
import { getPrisma } from '../config/database.js';
import { getStorageService } from './storage.service.js';
import { ApiError } from '../utils/api-error.js';
import { assertPrincipal, inspectionInclude, notify, notifyAdmins, owned, pagination, safeWorkflow } from './workflow-common.js';

export function submissionFingerprint(data, photos) {
  return createHash('sha256').update(JSON.stringify({ ...data, photos: photos.map(({ checksum }) => checksum) })).digest('hex');
}
export function createInspectionService(db, storage) {
  const get = async (actor, identity) => {
    const row = await db.inspection.findFirst({ where: { ...identity, ...owned(actor) }, include: inspectionInclude });
    if (!row) throw new ApiError(404, 'Inspection not found.');
    return row;
  };
  return {
    get: (actor, id) => safeWorkflow(() => get(actor, { id })),
    byClient: (actor, clientSubmissionId) => safeWorkflow(() => get(actor, { clientSubmissionId })),
    list: (actor, query) => safeWorkflow(async () => {
      const where = { ...owned(actor) };
      for (const key of ['assetId', 'technicianId', 'condition', 'status', 'maintenanceRequired']) if (query[key] !== undefined) where[key] = query[key];
      if (query.from || query.to) where.inspectedAt = { ...(query.from && { gte: query.from }), ...(query.to && { lte: query.to }) };
      if (query.search) where.OR = [{ asset: { name: { contains: query.search, mode: 'insensitive' } } }, { asset: { assetCode: { contains: query.search, mode: 'insensitive' } } }, { technician: { name: { contains: query.search, mode: 'insensitive' } } }];
      const [data, total] = await Promise.all([db.inspection.findMany({ where, include: inspectionInclude, orderBy: [{ inspectedAt: 'desc' }, { id: 'desc' }], skip: (query.page - 1) * query.pageSize, take: query.pageSize }), db.inspection.count({ where })]);
      return { data, pagination: pagination({ page: query.page, pageSize: query.pageSize }, total) };
    }),
    submit: (actor, data, photos) => safeWorkflow(async () => {
      if (actor.role !== 'TECHNICIAN') throw new ApiError(403, 'Technician permission required.');
      const fingerprint = submissionFingerprint(data, photos);
      const id = randomUUID();
      const attachments = photos.map((photo) => ({ ...photo, id: randomUUID() })).map((photo) => ({ ...photo, objectKey: `inspections/${id}/${photo.id}.jpg` }));
      // Separate committed reservations survive process death and transaction rollback.
      await db.objectCleanup.createMany({ data: attachments.map(({ objectKey }) => ({ objectKey, eligibleAt: new Date(Date.now() + 3600000) })) });
      // Never delete objects after an uncertain COMMIT. The durable sweeper
      // checks committed attachment references after its one-hour grace period.
      return await db.$transaction(async (tx) => {
          await assertPrincipal(tx, actor);
          // Global UUID scope: a second user cannot claim the same submission ID.
          const [lock] = await tx.$queryRaw`SELECT pg_try_advisory_xact_lock(hashtextextended(${data.clientSubmissionId}, 0)) AS acquired`;
          if (!lock.acquired) throw new ApiError(409, 'This submission is being processed. Reconcile before retrying.');
          const existing = await tx.inspection.findUnique({ where: { clientSubmissionId: data.clientSubmissionId }, include: inspectionInclude });
          if (existing) {
            if (existing.technicianId !== actor.id || existing.requestFingerprint !== fingerprint) throw new ApiError(409, 'Submission ID conflicts with existing evidence.');
            return { inspection: existing, replayed: true };
          }
          // Serialize asset deactivation against validation without changing the asset.
          await tx.$queryRaw`SELECT id FROM assets WHERE id = ${data.assetId}::uuid FOR SHARE`;
          const asset = await tx.asset.findUnique({ where: { id: data.assetId }, select: { isActive: true } });
          if (!asset?.isActive) throw new ApiError(409, 'Asset is inactive or unavailable. Preserve the inspection for ADMIN assistance.', 'ASSET_INACTIVE');
          for (const photo of attachments) await storage.uploadObject(photo.objectKey, photo.buffer, photo.mimeType);
          const inspection = await tx.inspection.create({ data: { id, ...data, technicianId: actor.id, requestFingerprint: fingerprint, attachments: { create: attachments.map(({ buffer, ...metadata }) => metadata) } }, include: inspectionInclude });
          await notify(tx, { userId: actor.id, eventKey: `submitted:${id}:${actor.id}`, type: 'INSPECTION_SUBMITTED', inspectionId: id, title: 'Inspection submitted', message: 'Your inspection is waiting for administrator review.' });
          await notifyAdmins(tx, { eventKey: `submitted:${id}`, type: 'INSPECTION_SUBMITTED', inspectionId: id, title: 'Inspection awaiting review', message: 'A new inspection is available for review.' });
          await tx.objectCleanup.deleteMany({ where: { objectKey: { in: attachments.map((a) => a.objectKey) } } });
          return { inspection, replayed: false };
        }, { timeout: 45000, maxWait: 3000 });
    }),
    review: (actor, id, status, reviewRemarks) => safeWorkflow(() => db.$transaction(async (tx) => {
      if (actor.role !== 'ADMIN') throw new ApiError(403, 'ADMIN permission required.');
      await assertPrincipal(tx, actor);
      const changed = await tx.inspection.updateMany({ where: { id, status: 'PENDING' }, data: { status, reviewerId: actor.id, reviewRemarks: reviewRemarks || null, reviewedAt: new Date() } });
      if (changed.count !== 1) throw new ApiError(409, 'Inspection is unavailable or already reviewed. Refresh its status.');
      const inspection = await tx.inspection.findUnique({ where: { id }, include: inspectionInclude });
      await notify(tx, { userId: inspection.technicianId, eventKey: `review:${id}`, type: `INSPECTION_${status}`, inspectionId: id, title: `Inspection ${status.toLowerCase()}`, message: 'Open your inspection history to read the review.' });
      return inspection;
    })),
    attachment: (actor, id, attachmentId) => safeWorkflow(async () => {
      const row = await db.attachment.findFirst({ where: { id: attachmentId, inspectionId: id, inspection: owned(actor) }, select: { objectKey: true, mimeType: true } });
      if (!row) throw new ApiError(404, 'Attachment not found.');
      return { bytes: await storage.retrieveObject(row.objectKey), mimeType: row.mimeType };
    }),
    reconcileObjects: () => safeWorkflow(async () => {
      const rows = await db.objectCleanup.findMany({ where: { eligibleAt: { lte: new Date() } }, take: 30, orderBy: { eligibleAt: 'asc' } });
      let removed = 0;
      for (const row of rows) {
        // Reservations older than the maximum transaction lifetime cannot still be uploading.
        const referenced = await db.attachment.findUnique({ where: { objectKey: row.objectKey }, select: { id: true } });
        if (!referenced) { await storage.deleteObject(row.objectKey); removed++; }
        await db.objectCleanup.deleteMany({ where: { objectKey: row.objectKey } });
      }
      return { examined: rows.length, removed };
    }),
  };
}
let service;
export function getInspectionService() { return service ??= createInspectionService(getPrisma(), getStorageService()); }
