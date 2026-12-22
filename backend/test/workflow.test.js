import test from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import sharp from 'sharp';
import { createApp } from '../src/app.js';
import { inspectionBody, inspectionQuery, maintenanceBody, reviewBody } from '../src/utils/workflow-validation.js';
import { validatePhotos, photoLimits } from '../src/middleware/photos.middleware.js';
import { submissionFingerprint, createInspectionService } from '../src/services/inspection.service.js';
import { createMaintenanceService } from '../src/services/maintenance.service.js';
import { createNotificationService } from '../src/services/notification.service.js';
import { deliverOutbox } from '../src/jobs/delivery.js';

const user = { id: randomUUID(), role: 'TECHNICIAN', sessionId: randomUUID(), deviceId: randomUUID() };
const admin = { id: randomUUID(), role: 'ADMIN', sessionId: randomUUID() };
const metadata = () => ({ clientSubmissionId: randomUUID(), assetId: randomUUID(), condition: 'DAMAGED', remarks: 'Replace damaged cover', maintenanceRequired: true, latitude: 0, longitude: 0, locationAccuracy: 12, locationCapturedAt: new Date().toISOString(), inspectedAt: new Date().toISOString() });
// Coordinates in tests are synthetic fixtures, never application fallback values.
async function jpeg() { return sharp({ create: { width: 2, height: 2, channels: 3, background: '#008040' } }).jpeg().toBuffer(); }
function principalSession(actor) { return { id: actor.sessionId, userId: actor.id, deviceId: actor.deviceId, user: { role: actor.role, isActive: true, onboardingStatus: 'ACTIVE' }, device: { id: actor.deviceId, userId: actor.id, isActive: true }, expiresAt: new Date(Date.now() + 60000) }; }
function fakeDb(actor = user) {
  const records = [], reservations = [], events = [], objects = new Map();
  const db = {
    $queryRaw: async () => [{ acquired: true }],
    session: { findUnique: async () => principalSession(actor) },
    asset: { findUnique: async () => ({ isActive: true }) },
    user: { findMany: async () => [{ id: admin.id }] },
    objectCleanup: { createMany: async ({ data }) => reservations.push(...data), deleteMany: async ({ where }) => { for (let i = reservations.length - 1; i >= 0; i--) if (where.objectKey.in.includes(reservations[i].objectKey)) reservations.splice(i, 1); }, findMany: async () => reservations },
    inspection: { findUnique: async ({ where }) => records.find((r) => where.id ? r.id === where.id : r.clientSubmissionId === where.clientSubmissionId), create: async ({ data }) => { const record = { ...data, attachments: data.attachments.create }; records.push(record); return record; } },
    notification: { create: async ({ data }) => { events.push(data); return data; } },
    attachment: { findUnique: async ({ where }) => records.flatMap((r) => r.attachments).find((a) => a.objectKey === where.objectKey) },
    $transaction: async (fn) => fn(db),
  };
  const storage = { uploadObject: async (key, bytes) => objects.set(key, bytes), deleteObject: async (key) => objects.delete(key) };
  return { db, storage, records, reservations, events, objects };
}

test('inspection validation requires evidence metadata, bounded GPS, timestamps and meaningful maintenance remarks', () => {
  assert.equal(inspectionBody(metadata()).condition, 'DAMAGED');
  for (const patch of [{ technicianId: user.id }, { reviewerId: admin.id }, { condition: 'BROKEN' }, { latitude: 91 }, { longitude: -181 }, { locationAccuracy: -1 }, { locationCapturedAt: null }, { inspectedAt: 'tomorrow' }, { remarks: 'short' }, { maintenanceRequired: 'yes' }, { remarks: 'a'.repeat(5001) }]) assert.throws(() => inspectionBody({ ...metadata(), ...patch }), (e) => e.status === 400);
  assert.equal(inspectionBody({ ...metadata(), maintenanceRequired: false, remarks: '' }).remarks, '');
});
test('inspection filters reject unbounded pagination, invalid dates and technician impersonation', () => {
  assert.throws(() => inspectionQuery({ technicianId: user.id }, 'TECHNICIAN'));
  for (const query of [{ pageSize: '1000' }, { page: '0' }, { status: 'SYNCED' }, { maintenanceRequired: '1' }, { from: 'bad' }, { from: '2026-12-20T00:00:00Z', to: '2026-12-19T00:00:00Z' }]) assert.throws(() => inspectionQuery(query, 'ADMIN'));
  assert.equal(inspectionQuery({ maintenanceRequired: 'false', status: 'PENDING' }, 'ADMIN').maintenanceRequired, false);
});
test('photo validation fully decodes formats, rejects empty/oversized/spoofed/truncated images and limits count', async () => {
  const buffer = await jpeg(), file = { buffer, mimetype: 'image/jpeg' };
  const accepted = await validatePhotos([file]);
  assert.equal(accepted[0].mimeType, 'image/jpeg');
  assert.equal(accepted[0].checksum.length, 64);
  for (const files of [[], Array(4).fill(file), [{ ...file, mimetype: 'image/png' }], [{ ...file, buffer: Buffer.from('not a picture') }], [{ ...file, buffer: buffer.subarray(0, 12) }], [{ ...file, buffer: Buffer.alloc(photoLimits.bytes + 1) }]]) await assert.rejects(() => validatePhotos(files), (e) => [400, 413].includes(e.status));
});
test('submission idempotency returns original evidence and protects payload and owner', async () => {
  const f = fakeDb(), service = createInspectionService(f.db, f.storage);
  const data = inspectionBody(metadata()), photos = await validatePhotos([{ buffer: await jpeg(), mimetype: 'image/jpeg' }]);
  const first = await service.submit(user, data, photos), replay = await service.submit(user, data, photos);
  assert.equal(first.replayed, false); assert.equal(replay.replayed, true);
  assert.equal(first.inspection.id, replay.inspection.id); assert.equal(f.records.length, 1); assert.equal(f.objects.size, 1); assert.equal(f.events.length, 2);
  await assert.rejects(() => service.submit(user, { ...data, remarks: 'Different evidence' }, photos), (e) => e.status === 409);
  f.db.session.findUnique = async () => principalSession({ ...user, id: admin.id });
  await assert.rejects(() => service.submit({ ...user, id: admin.id }, data, photos), (e) => e.status === 409);
  assert.equal(submissionFingerprint(data, photos), submissionFingerprint(data, photos));
});
test('submission rejects revoked sessions, inactive assets and concurrent advisory contention before upload', async () => {
  for (const scenario of ['revoked', 'inactive', 'busy']) {
    const f = fakeDb();
    if (scenario === 'revoked') f.db.session.findUnique = async () => ({ ...principalSession(user), revokedAt: new Date() });
    if (scenario === 'inactive') f.db.asset.findUnique = async () => ({ isActive: false });
    if (scenario === 'busy') f.db.$queryRaw = async () => [{ acquired: false }];
    await assert.rejects(() => createInspectionService(f.db, f.storage).submit(user, inspectionBody(metadata()), [{ buffer: Buffer.alloc(8), checksum: 'test', size: 8, mimeType: 'image/jpeg', originalFileName: 'evidence.jpg' }]), (e) => e.status === (scenario === 'revoked' ? 401 : 409));
    assert.equal(f.objects.size, 0); assert.equal(f.records.length, 0);
  }
});
test('partial upload and database failure preserve durable reservations; reconciliation never deletes referenced objects', async () => {
  const f = fakeDb();
  let uploads = 0;
  f.storage.uploadObject = async (key, bytes) => { if (++uploads === 2) throw Object.assign(new Error(), { name: 'StorageError' }); f.objects.set(key, bytes); };
  const photo = { buffer: Buffer.alloc(8), checksum: 'fixture', mimeType: 'image/jpeg', size: 8, originalFileName: 'evidence.jpg' };
  const service = createInspectionService(f.db, f.storage);
  await assert.rejects(() => service.submit(user, inspectionBody(metadata()), [photo, photo]), (e) => e.status === 503);
  assert.equal(f.reservations.length, 2);
  const keep = f.reservations[0].objectKey;
  f.db.attachment.findUnique = async ({ where }) => where.objectKey === keep ? { id: randomUUID() } : null;
  f.db.objectCleanup.deleteMany = async ({ where }) => { const index = f.reservations.findIndex((r) => r.objectKey === where.objectKey); if (index >= 0) f.reservations.splice(index, 1); };
  await service.reconcileObjects(); assert.equal(f.objects.has(keep), true);
  const g = fakeDb(); g.db.inspection.create = async () => { throw new Error('withheld database details'); };
  await assert.rejects(() => createInspectionService(g.db, g.storage).submit(user, inspectionBody(metadata()), [photo]), (e) => e.status === 503 && !e.message.includes('details'));
  assert.equal(g.reservations.length, 1);
});
test('reviews enforce pending compare-and-set, ADMIN identity and rejection reason', async () => {
  assert.throws(() => reviewBody({ reviewRemarks: 'No' }, 'REJECTED'));
  const f = fakeDb(admin), id = randomUUID();
  let pending = true;
  f.records.push({ id, technicianId: user.id });
  f.db.inspection.updateMany = async ({ data, where }) => { assert.equal(where.status, 'PENDING'); assert.equal(data.reviewerId, admin.id); if (!pending) return { count: 0 }; pending = false; return { count: 1 }; };
  const service = createInspectionService(f.db, f.storage);
  await service.review(admin, id, 'APPROVED', '');
  await assert.rejects(() => service.review(admin, id, 'REJECTED', 'Evidence unclear'), (e) => e.status === 409);
  await assert.rejects(() => service.review(user, id, 'APPROVED', ''), (e) => e.status === 403);
  assert.equal(f.events.length, 1);
});
test('maintenance validates fields and enforces assignment and status transitions', async () => {
  const data = maintenanceBody({ assetId: randomUUID(), assignedTechnicianId: user.id, title: 'Repair asset', description: 'Replace worn belt', priority: 'HIGH' });
  assert.equal(data.priority, 'HIGH');
  assert.throws(() => maintenanceBody({ ...data, status: 'COMPLETED' }));
  const f = fakeDb(), row = { id: randomUUID(), status: 'OPEN', assignedTechnicianId: user.id };
  f.db.maintenanceRequest = { findFirst: async ({ where }) => where.assignedTechnicianId && where.assignedTechnicianId !== user.id ? null : row, updateMany: async ({ where, data }) => { if (!where.status.in.includes(row.status)) return { count: 0 }; Object.assign(row, data); return { count: 1 }; } };
  const service = createMaintenanceService(f.db);
  await assert.rejects(() => service.transition(user, row.id, 'complete', 'Replaced damaged belt'), (e) => e.status === 409);
  await service.transition(user, row.id, 'start', null); assert.equal(row.status, 'IN_PROGRESS');
  await service.transition(user, row.id, 'complete', 'Replaced damaged belt'); assert.equal(row.status, 'COMPLETED');
  await assert.rejects(() => service.transition(user, row.id, 'cancel', 'Cancel this work'), (e) => e.status === 403);
});
test('notification ownership and optional push delivery remain independent of Firebase', async () => {
  const calls = [];
  const service = createNotificationService({ notification: { findFirst: async () => null, count: async ({ where }) => { calls.push(where); return 2; } } });
  assert.deepEqual(await service.unread(user), { count: 2 }); assert.equal(calls[0].userId, user.id);
  await assert.rejects(() => service.read(user, randomUUID()), (e) => e.status === 404);
  assert.deepEqual(await deliverOutbox({}, null), { enabled: false, delivered: 0 });
});
test('push outbox claims once, removes invalid tokens and retries temporary delivery failures without sensitive payloads', async () => {
  const updates = [], tokenUpdates = [];
  const row = { id: randomUUID(), notificationId: randomUUID(), attempts: 0 };
  const db = { notificationOutbox: { findMany: async () => [row], updateMany: async (q) => { updates.push(q); return { count: 1 }; } }, notification: { findUnique: async () => ({ id: row.notificationId, userId: user.id }) }, deviceToken: { findMany: async () => [{ id: 'invalid', token: 'placeholder' }], updateMany: async (q) => tokenUpdates.push(q) } };
  await deliverOutbox(db, { send: async (payload) => { assert.deepEqual(Object.keys(payload.data), ['notificationId']); throw Object.assign(new Error(), { code: 'messaging/registration-token-not-registered' }); } });
  assert.equal(tokenUpdates.length, 1); assert.ok(updates.at(-1).data.deliveredAt);
  updates.length = 0;
  await deliverOutbox(db, { send: async () => { throw new Error('transient'); } });
  assert.ok(updates.at(-1).data.availableAt > new Date());
});
test('HTTP workflow authorization rejects unauthenticated, ADMIN uploads and technician reviews', async () => {
  const app = createApp(undefined, { authService: { authenticate: async (token) => token === 'a.b.c' ? user : admin } });
  const server = app.listen(0, '127.0.0.1'); await new Promise((resolve) => server.once('listening', resolve));
  const base = `http://127.0.0.1:${server.address().port}`;
  try {
    assert.equal((await fetch(`${base}/api/inspections`)).status, 401);
    assert.equal((await fetch(`${base}/api/inspections/${randomUUID()}/approve`, { method: 'POST', headers: { Authorization: 'Bearer a.b.c', 'Content-Type': 'application/json' }, body: '{}' })).status, 403);
    assert.equal((await fetch(`${base}/api/inspections`, { method: 'POST', headers: { Authorization: 'Bearer x.y.z' } })).status, 403);
    assert.equal((await fetch(`${base}/api/inspections`, { method: 'POST', headers: { Authorization: 'Bearer a.b.c' } })).status, 415);
  } finally { await new Promise((resolve) => server.close(resolve)); }
});

test('hung push transport has a bounded deadline and retains its durable delivery intent', async () => {
  const updates = [], row = { id: randomUUID(), notificationId: randomUUID(), attempts: 0 };
  const db = { notificationOutbox: { findMany: async () => [row], updateMany: async (q) => { updates.push(q); return { count: 1 }; } }, notification: { findUnique: async () => ({ id: row.notificationId, userId: user.id }) }, deviceToken: { findMany: async () => [{ id: randomUUID(), token: 'fixture-target' }] } };
  await deliverOutbox(db, { send: () => new Promise(() => {}) }, { sendTimeoutMs: 2 });
  assert.ok(updates.at(-1).data.availableAt > new Date());
  assert.equal(updates.at(-1).data.deliveredAt, undefined);
});
