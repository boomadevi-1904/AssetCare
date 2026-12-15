import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { getStorageService } from '../src/services/storage.service.js';
import { readStorageConfig } from '../src/config/storage.js';

const storage = getStorageService();
const config = readStorageConfig();
const key = `checks/${randomUUID()}.txt`;
const payload = Buffer.from('AssetCare temporary storage verification');
const base = `${config.useSSL ? 'https' : 'http'}://${config.endPoint}:${config.port}`;
let uploaded = false;
try {
  await storage.ensureBucket();
  await storage.ensureBucket();
  await storage.checkConnectivity();
  await storage.uploadObject(key, payload, 'text/plain');
  uploaded = true;
  assert.deepEqual(await storage.retrieveObject(key), payload);
  const signed = await storage.presignedAccessUrl(key, 60);
  const response = await fetch(signed, { signal: AbortSignal.timeout(3000) });
  assert.equal(response.status, 200);
  assert.equal(await response.text(), payload.toString());
  for (const path of [`/${config.bucket}`, `/${config.bucket}/${key}`]) {
    const anonymous = await fetch(base + path, { signal: AbortSignal.timeout(3000) });
    assert.equal(anonymous.status, 403);
    await anonymous.arrayBuffer();
  }
  const blocked = await fetch(`${base}/${config.bucket}/${key}`, {
    method: 'PUT', headers: { 'X-Amz-Content-Sha256': 'STREAMING-UNSIGNED-PAYLOAD-TRAILER' },
    body: 'blocked request', signal: AbortSignal.timeout(3000),
  });
  assert.equal(blocked.status, 403);
  await blocked.arrayBuffer();
  await storage.deleteObject(key);
  uploaded = false;
  await assert.rejects(() => storage.retrieveObject(key));
  console.log('PASS: private bucket initialization is repeatable; upload/download/presigned GET/delete verified.');
  console.log('PASS: anonymous bucket/object reads denied; unsigned-trailer PUT rejected. Temporary object removed.');
} catch {
  console.error('Live storage verification failed; no internal errors or credentials displayed.');
  process.exitCode = 1;
} finally {
  if (uploaded) {
    try { await storage.deleteObject(key); } catch {
      console.error('Temporary-object cleanup failed; rerun verification after restoring storage.');
      process.exitCode = 1;
    }
  }
}
