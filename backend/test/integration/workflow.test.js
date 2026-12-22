import test from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID, randomBytes } from 'node:crypto';
import { getPrisma, disconnectDatabase } from '../../src/config/database.js';
import { createInspectionService } from '../../src/services/inspection.service.js';
import { createMaintenanceService } from '../../src/services/maintenance.service.js';
import { createNotificationService } from '../../src/services/notification.service.js';

test('inspection/review/maintenance/notifications persist atomically; fixture transaction rolls back', async (t) => {
  const db = getPrisma(), rollback = new Error('Intentional workflow verification rollback');
  try {
    await assert.rejects(db.$transaction(async (tx) => {
      const admin = await tx.user.create({ data: { name: 'Workflow test ADMIN', email: `${randomUUID()}@example.invalid`, role: 'ADMIN', passwordHash: randomBytes(32).toString('hex') } });
      const tech = await tx.user.create({ data: { name: 'Workflow test technician', onboardingStatus: 'ACTIVE' } });
      const stranger = await tx.user.create({ data: { name: 'Workflow test other owner' } });
      const device = await tx.registeredDevice.create({ data: { userId: tech.id, deviceIdentifier: randomUUID(), deviceName: 'Workflow fixture', platform: 'android', deviceCredentialHash: '0'.repeat(64), pinHash: 'fixture-only' } });
      const session = await tx.session.create({ data: { userId: tech.id, deviceId: device.id, expiresAt: new Date(Date.now() + 60000) } });
      const adminSession = await tx.session.create({ data: { userId: admin.id, expiresAt: new Date(Date.now() + 60000) } });
      const actor = { ...tech, sessionId: session.id, deviceId: device.id }, reviewer = { ...admin, sessionId: adminSession.id };
      const asset = await tx.asset.create({ data: { assetCode: `WORKFLOW-${randomUUID()}`, name: 'Workflow test asset', category: 'Test', location: 'Synthetic test site' } });
      const objects = new Map(), storage = { uploadObject: async (key, bytes) => objects.set(key, bytes), retrieveObject: async (key) => objects.get(key) };
      const scoped = new Proxy(tx, { get(target, key) { return key === '$transaction' ? (fn) => fn(tx) : target[key]; } });
      const inspections = createInspectionService(scoped, storage), maintenance = createMaintenanceService(scoped), notifications = createNotificationService(scoped);
      const data = { clientSubmissionId: randomUUID(), assetId: asset.id, condition: 'DAMAGED', remarks: 'Synthetic damaged fixture for verification', maintenanceRequired: true, latitude: 0, longitude: 0, locationAccuracy: 1, locationCapturedAt: new Date(), inspectedAt: new Date() };
      const photos = [{ buffer: Buffer.from('test bytes'), checksum: 'a'.repeat(64), size: 10, mimeType: 'image/jpeg', originalFileName: 'evidence.jpg' }];
      let submitted, work;
      await t.test('submission, replay and notification outbox are transactionally related', async () => {
        submitted = (await inspections.submit(actor, data, photos)).inspection;
        assert.equal((await inspections.submit(actor, data, photos)).inspection.id, submitted.id);
        assert.equal(await tx.inspection.count({ where: { clientSubmissionId: data.clientSubmissionId } }), 1);
        assert.equal(await tx.attachment.count({ where: { inspectionId: submitted.id } }), 1);
        assert.equal(await tx.notification.count({ where: { inspectionId: submitted.id, userId: tech.id } }), 1);
        assert.equal(await tx.notificationOutbox.count({ where: { notification: { inspectionId: submitted.id } } }), await tx.notification.count({ where: { inspectionId: submitted.id } }));
        assert.equal(objects.size, 1);
      });
      await t.test('own history, filters and attachments exclude another technician', async () => {
        const page = { page: 1, pageSize: 20, assetId: asset.id };
        assert.equal((await inspections.list(actor, page)).pagination.total, 1);
        assert.equal((await inspections.list(stranger, page)).pagination.total, 0);
        await assert.rejects(() => inspections.get(stranger, submitted.id), (e) => e.status === 404);
        assert.equal((await inspections.attachment(actor, submitted.id, submitted.attachments[0].id)).bytes.toString(), 'test bytes');
        await assert.rejects(() => inspections.attachment(stranger, submitted.id, submitted.attachments[0].id), (e) => e.status === 404);
      });
      await t.test('review preserves evidence and records reviewer, timestamp and one review notification', async () => {
        const reviewed = await inspections.review(reviewer, submitted.id, 'REJECTED', 'Synthetic evidence requires another angle');
        assert.equal(reviewed.reviewerId, admin.id); assert.ok(reviewed.reviewedAt);
        assert.equal(reviewed.attachments[0].id, submitted.attachments[0].id);
        await assert.rejects(() => inspections.review(reviewer, submitted.id, 'APPROVED', ''), (e) => e.status === 409);
      });
      await t.test('maintenance creation, duplicate constraint, assignment and transitions preserve history', async () => {
        const body = { assetId: asset.id, inspectionId: submitted.id, assignedTechnicianId: tech.id, title: 'Synthetic repair', description: 'Replace test fixture cover', priority: 'HIGH' };
        work = await maintenance.create(reviewer, body);
        await tx.$executeRawUnsafe('SAVEPOINT duplicate_workflow_maintenance');
        await assert.rejects(() => maintenance.create(reviewer, body), (e) => e.status === 409);
        await tx.$executeRawUnsafe('ROLLBACK TO SAVEPOINT duplicate_workflow_maintenance');
        await assert.rejects(() => maintenance.get(stranger, work.id), (e) => e.status === 404);
        await maintenance.transition(actor, work.id, 'start');
        await assert.rejects(() => maintenance.update(reviewer, work.id, { title: 'Cannot edit started work' }), (e) => e.status === 409);
        const complete = await maintenance.transition(actor, work.id, 'complete', 'Synthetic test cover replaced');
        assert.equal(complete.status, 'COMPLETED'); assert.ok(complete.completedAt);
        await assert.rejects(() => maintenance.transition(reviewer, work.id, 'cancel', 'No longer needed'), (e) => e.status === 409);
      });
      await t.test('notification read operations enforce owner and retain first read timestamp', async () => {
        const first = (await notifications.list(actor, { page: 1, pageSize: 50 })).data[0];
        await assert.rejects(() => notifications.read(stranger, first.id), (e) => e.status === 404);
        await notifications.read(actor, first.id);
        const at = (await tx.notification.findUnique({ where: { id: first.id } })).readAt;
        await notifications.read(actor, first.id);
        assert.deepEqual((await tx.notification.findUnique({ where: { id: first.id } })).readAt, at);
        await notifications.readAll(actor); assert.equal((await notifications.unread(actor)).count, 0);
      });
      throw rollback;
    }, { timeout: 60000 }), (e) => e === rollback);
  } finally { await disconnectDatabase(); }
});
