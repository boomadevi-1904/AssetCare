import test from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID, randomBytes } from 'node:crypto';
import bcrypt from 'bcrypt';
import sharp from 'sharp';
import { getPrisma, disconnectDatabase } from '../../src/config/database.js';
import { createApp } from '../../src/app.js';
import { createAuthService } from '../../src/services/auth.service.js';
import { createTechnicianAuthService } from '../../src/services/technician-auth.service.js';
import { createTechnicianService } from '../../src/services/technician.service.js';
import { createInspectionService } from '../../src/services/inspection.service.js';

test('independent HTTP transactions: onboarding, duplicate/review races, history, maintenance and revocation', async (t) => {
  assert.equal(process.env.NODE_ENV, 'development');
  const db = getPrisma(), marker = randomUUID(), employeeId = `FLOW-${marker.slice(0, 16)}`.toUpperCase();
  const password = randomBytes(24).toString('hex');
  const config = { secret: randomBytes(32), pepper: randomBytes(32), rounds: 4, ttl: 3600, issuer: 'workflow-race', audience: 'workflow-test', activationTtl: 300, maxAttempts: 5, lockSeconds: 900 };
  const objects = new Map(), reservations = [];
  const storage = { uploadObject: async (key, bytes) => { objects.set(key, bytes); }, retrieveObject: async (key) => objects.get(key), deleteObject: async (key) => objects.delete(key) };
  const tracked = new Proxy(db, { get(target, key) {
    if (key === 'objectCleanup') return { createMany: async (args) => { reservations.push(...args.data.map((r) => r.objectKey)); return db.objectCleanup.createMany(args); } };
    const value = target[key]; return typeof value === 'function' ? value.bind(target) : value;
  } });
  const auth = createAuthService({ db, config });
  const app = createApp({ checks: { database: () => true, storage: () => true } }, { authService: auth, technicianAuthService: createTechnicianAuthService({ db, config }), technicianService: createTechnicianService(db), inspectionService: createInspectionService(tracked, storage), loginLimit: 50 });
  let server, admin, tech, asset, adminToken, technicianToken, device, inspection, maintenance;
  const request = async (path, { token = adminToken, method = 'GET', body, form } = {}) => {
    const response = await fetch(`http://127.0.0.1:${server.address().port}/api${path}`, { method, headers: { ...(token && { Authorization: `Bearer ${token}` }), ...(body && { 'Content-Type': 'application/json' }) }, ...(body && { body: JSON.stringify(body) }), ...(form && { body: form }) });
    const json = response.headers.get('content-type')?.includes('application/json') ? await response.json() : Buffer.from(await response.arrayBuffer());
    return { status: response.status, json };
  };
  try {
    admin = await db.user.create({ data: { name: 'Isolated workflow ADMIN', email: `${marker}@example.invalid`, role: 'ADMIN', passwordHash: await bcrypt.hash(password, 4) } });
    asset = await db.asset.create({ data: { assetCode: `FLOW-${marker}`, name: 'Isolated workflow asset', category: 'Test', location: 'Synthetic fixture' } });
    server = app.listen(0, '127.0.0.1'); await new Promise((resolve) => server.once('listening', resolve));
    await t.test('real ADMIN login, reauthentication and technician activation issue usable revocable sessions', async () => {
      const login = await request('/auth/login', { method: 'POST', body: { email: admin.email, password } }); assert.equal(login.status, 200); adminToken = login.json.accessToken;
      assert.equal((await request('/auth/reauthenticate', { method: 'POST', body: { password } })).status, 200);
      const phoneNumber = '+999' + String(BigInt('0x' + randomBytes(6).toString('hex'))).padStart(12, '0').slice(-12);
      const created = await request('/technicians', { method: 'POST', body: { name: 'Isolated workflow technician', phoneNumber, employeeId } }); assert.equal(created.status, 201); tech = created.json.technician;
      const issued = await request(`/technicians/${tech.id}/activation-code`, { method: 'POST', body: {} }); assert.equal(issued.status, 200);
      const grant = await request('/auth/technician/verify-activation', { method: 'POST', body: { phoneNumber, code: issued.json.code } }); assert.equal(grant.status, 200);
      const pin = [0,4,9,2,7,3].join('');
      const setup = await request('/auth/technician/set-pin', { method: 'POST', body: { onboardingCredential: grant.json.onboardingCredential, pin, confirmation: pin, deviceIdentifier: randomUUID(), deviceName: 'Workflow fixture phone', platform: 'android' } }); assert.equal(setup.status, 200); technicianToken = setup.json.accessToken; device = setup.json.device;
    });
    const clientSubmissionId = randomUUID(), at = new Date().toISOString();
    const metadata = { clientSubmissionId, assetId: asset.id, condition: 'DAMAGED', remarks: 'Synthetic evidence of damaged fixture', maintenanceRequired: true, latitude: 0, longitude: 0, locationAccuracy: 5, locationCapturedAt: at, inspectedAt: at };
    const image = await sharp({ create: { width: 4, height: 4, channels: 3, background: '#006040' } }).jpeg().toBuffer();
    const form = () => { const value = new FormData(); value.append('metadata', JSON.stringify(metadata)); value.append('photos', new Blob([image], { type: 'image/jpeg' }), 'fixture.jpg'); return value; };
    await t.test('concurrent duplicate multipart submissions preserve exactly one row and object', async () => {
      const results = await Promise.all([request('/inspections', { token: technicianToken, method: 'POST', form: form() }), request('/inspections', { token: technicianToken, method: 'POST', form: form() })]);
      assert.equal(results.filter((r) => r.status === 201).length, 1);
      assert.ok(results.every((r) => [200, 201, 409].includes(r.status)));
      inspection = results.find((r) => r.status === 201).json.inspection;
      assert.equal(await db.inspection.count({ where: { clientSubmissionId } }), 1); assert.equal(objects.size, 1);
      const recovered = await request(`/inspections/client/${clientSubmissionId}`, { token: technicianToken }); assert.equal(recovered.json.inspection.id, inspection.id);
      const replay = await request('/inspections', { token: technicianToken, method: 'POST', form: form() }); assert.equal(replay.status, 200); assert.equal(objects.size, 1);
    });
    await t.test('authenticated private image bytes and technician history are accessible', async () => {
      const photo = await request(`/inspections/${inspection.id}/attachments/${inspection.attachments[0].id}`, { token: technicianToken }); assert.equal(photo.status, 200); assert.ok(photo.json.length > 0);
      const history = await request(`/inspections?assetId=${asset.id}`, { token: technicianToken }); assert.equal(history.json.pagination.total, 1);
    });
    await t.test('concurrent approval and rejection produce one recorded review and one event', async () => {
      const results = await Promise.all([request(`/inspections/${inspection.id}/approve`, { method: 'POST', body: { reviewRemarks: '' } }), request(`/inspections/${inspection.id}/reject`, { method: 'POST', body: { reviewRemarks: 'Synthetic evidence needs another angle' } })]);
      assert.deepEqual(results.map((r) => r.status).sort(), [200, 409]);
      assert.equal(await db.notification.count({ where: { eventKey: `review:${inspection.id}` } }), 1);
      assert.equal(await db.attachment.count({ where: { inspectionId: inspection.id } }), 1);
    });
    await t.test('maintenance assignment, start and completion create persistent notifications', async () => {
      const created = await request('/maintenance', { method: 'POST', body: { assetId: asset.id, inspectionId: inspection.id, assignedTechnicianId: tech.id, title: 'Repair test fixture', description: 'Synthetic repair instructions', priority: 'HIGH' } }); assert.equal(created.status, 201); maintenance = created.json.maintenance;
      assert.equal((await request(`/maintenance/${maintenance.id}/start`, { token: technicianToken, method: 'POST', body: {} })).status, 200);
      const complete = await request(`/maintenance/${maintenance.id}/complete`, { token: technicianToken, method: 'POST', body: { remarks: 'Synthetic fixture successfully repaired' } }); assert.equal(complete.status, 200); assert.equal(complete.json.maintenance.status, 'COMPLETED');
      const notices = await request('/notifications', { token: technicianToken }); assert.ok(notices.json.data.length >= 4);
    });
    await t.test('concurrent push registration and logout cannot resurrect an active delivery target', async () => {
      const token = randomBytes(16).toString('base64url');
      const results = await Promise.all([
        request('/devices/push-token', { token: technicianToken, method: 'POST', body: { token, platform: 'android' } }),
        request('/auth/technician/logout', { token: technicianToken, method: 'POST', body: {} }),
      ]);
      assert.ok([200, 401].includes(results[0].status)); assert.equal(results[1].status, 200);
      assert.equal(await db.deviceToken.count({ where: { userId: tech.id, isActive: true } }), 0);
    });
    await t.test('device revocation prevents submission and preserves committed evidence', async () => {
      assert.equal((await request(`/technicians/${tech.id}/devices/${device.id}/revoke`, { method: 'POST', body: {} })).status, 200);
      const denied = await request('/inspections', { token: technicianToken, method: 'POST', form: form() }); assert.equal(denied.status, 401); assert.equal(denied.json.code, 'DEVICE_REVOKED');
      assert.equal(await db.inspection.count({ where: { clientSubmissionId } }), 1);
    });
  } finally {
    if (server) await new Promise((resolve) => server.close(resolve));
    try {
      await db.$transaction(async (tx) => {
        const target = tech ?? await tx.user.findFirst({ where: { employeeId } });
        if (target && await tx.user.findFirst({ where: { id: target.id, employeeId } })) {
          const inspections = await tx.inspection.findMany({ where: { technicianId: target.id, assetId: asset?.id }, select: { id: true } });
          const inspectionIds = inspections.map((r) => r.id);
          await tx.notification.deleteMany({ where: { OR: [{ userId: target.id }, ...(admin ? [{ userId: admin.id }] : [])] } });
          await tx.maintenanceRequest.deleteMany({ where: { assignedTechnicianId: target.id, createdById: admin?.id } });
          await tx.attachment.deleteMany({ where: { inspectionId: { in: inspectionIds } } });
          await tx.inspection.deleteMany({ where: { id: { in: inspectionIds } } });
          await tx.deviceToken.deleteMany({ where: { userId: target.id } });
          await tx.session.deleteMany({ where: { userId: target.id } });
          await tx.registeredDevice.deleteMany({ where: { userId: target.id } });
          await tx.activationChallenge.deleteMany({ where: { userId: target.id } });
          await tx.securityAudit.deleteMany({ where: { targetId: target.id } });
          await tx.user.delete({ where: { id: target.id } });
        }
        await tx.objectCleanup.deleteMany({ where: { objectKey: { in: reservations } } });
        if (asset) await tx.asset.deleteMany({ where: { id: asset.id, assetCode: `FLOW-${marker}` } });
        if (admin) { await tx.session.deleteMany({ where: { userId: admin.id } }); await tx.user.deleteMany({ where: { id: admin.id, email: `${marker}@example.invalid` } }); }
      });
    } catch (error) {
      console.error(`Workflow fixture cleanup failed (code=${/^[A-Z0-9]+$/.test(error.code ?? '') ? error.code : 'unknown'}, model=${/^[A-Za-z]+$/.test(error.meta?.modelName ?? '') ? error.meta.modelName : 'withheld'}).`);
      throw new Error('Marker-scoped workflow cleanup failed; original records were not targeted.');
    } finally { await disconnectDatabase(); }
  }
});
