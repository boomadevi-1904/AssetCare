import test from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import { getPrisma, disconnectDatabase } from '../../src/config/database.js';

test('live model relationships and constraints hold; all test writes roll back', async () => {
  const prisma = getPrisma();
  const rollback = new Error('Intentional verification rollback');
  try {
    await assert.rejects(prisma.$transaction(async (tx) => {
      const technician = await tx.user.create({ data: {
        name: 'Temporary verification technician', email: `${randomUUID()}@example.invalid`,
        passwordHash: randomBytes(32).toString('hex'),
      } });
      const asset = await tx.asset.create({ data: {
        assetCode: `TEST-${randomUUID()}`, name: 'Temporary verification asset', category: 'Test', location: 'Test',
      } });
      const submission = randomUUID();
      const inspection = await tx.inspection.create({ data: {
        clientSubmissionId: submission, assetId: asset.id, technicianId: technician.id, condition: 'GOOD',
      } });
      const attachment = await tx.attachment.create({ data: {
        inspectionId: inspection.id, objectKey: `checks/${randomUUID()}.jpg`,
        originalFileName: 'test.jpg', mimeType: 'image/jpeg', size: 100,
      } });
      await tx.notification.create({ data: { userId: technician.id, inspectionId: inspection.id, title: 'Test', message: 'Test' } });
      const token = randomUUID();
      await tx.deviceToken.create({ data: { userId: technician.id, token, platform: 'ANDROID' } });
      const found = await tx.user.findUnique({ where: { id: technician.id }, include: {
        inspections: { include: { attachments: true } }, notifications: true, deviceTokens: true,
      } });
      assert.equal(found.inspections[0].attachments[0].id, attachment.id);
      assert.equal(found.notifications.length, 1);
      assert.equal(found.deviceTokens.length, 1);
      assert.equal(inspection.status, 'PENDING');
      assert.equal(technician.role, 'TECHNICIAN');

      async function rejectsConstraint(action, code) {
        await tx.$executeRawUnsafe('SAVEPOINT constraint_probe');
        await assert.rejects(action, code ? (error) => error.code === code : undefined);
        await tx.$executeRawUnsafe('ROLLBACK TO SAVEPOINT constraint_probe');
      }
      await rejectsConstraint(() => tx.inspection.create({ data: {
        clientSubmissionId: submission, assetId: asset.id, technicianId: technician.id, condition: 'FAIR',
      } }), 'P2002');
      await rejectsConstraint(() => tx.inspection.create({ data: {
        clientSubmissionId: randomUUID(), assetId: randomUUID(), technicianId: technician.id, condition: 'GOOD',
      } }), 'P2003');
      await rejectsConstraint(() => tx.asset.delete({ where: { id: asset.id } }), 'P2003');
      await rejectsConstraint(() => tx.user.delete({ where: { id: technician.id } }), 'P2003');
      await rejectsConstraint(() => tx.attachment.update({ where: { id: attachment.id }, data: { size: -1 } }));
      await rejectsConstraint(() => tx.inspection.update({ where: { id: inspection.id }, data: { latitude: 95, longitude: 10 } }));
      await rejectsConstraint(() => tx.deviceToken.create({ data: { userId: technician.id, token, platform: 'ANDROID' } }), 'P2002');
      throw rollback;
    }, { timeout: 15000 }), (error) => error === rollback);
  } finally {
    await disconnectDatabase();
  }
});
