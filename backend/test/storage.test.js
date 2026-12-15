import test from 'node:test';
import assert from 'node:assert/strict';
import { Readable } from 'node:stream';
import { createStorageService, StorageError, validateObjectKey } from '../src/services/storage.service.js';
import { readStorageConfig } from '../src/config/storage.js';

test('private bucket initialization handles existing bucket and creation races', async () => {
  let exists = false;
  let policies = 0;
  const client = {
    bucketExists: async () => exists,
    makeBucket: async () => { exists = true; throw { code: 'BucketAlreadyOwnedByYou' }; },
    setBucketPolicy: async (_, policy) => { assert.equal(policy, ''); policies++; },
  };
  const storage = createStorageService({ bucket: 'test-bucket' }, client);
  await storage.ensureBucket(); await storage.ensureBucket();
  assert.equal(policies, 2);
});

test('storage operations preserve bytes and bound URL expiry', async () => {
  const data = Buffer.from('photo bytes');
  const storage = createStorageService({ bucket: 'test-bucket' }, {
    putObject: async (bucket, key, bytes) => { assert.deepEqual(bytes, data); return { etag: 'test' }; },
    getObject: async () => Readable.from([data]),
    removeObject: async () => {},
    presignedGetObject: async (_, key, expiry) => `https://example.invalid/${key}?expires=${expiry}`,
  });
  assert.equal((await storage.uploadObject('inspections/photo.jpg', data)).etag, 'test');
  assert.deepEqual(await storage.retrieveObject('inspections/photo.jpg'), data);
  await storage.deleteObject('inspections/photo.jpg');
  assert.match(await storage.presignedAccessUrl('inspections/photo.jpg'), /expires=60/);
  assert.throws(() => storage.presignedAccessUrl('photo.jpg', 901));
});

test('rejects unsafe keys and invalid storage configuration', () => {
  for (const key of ['../secret', '/absolute', 'a/../b', 'a//b', 'a\\b', 'a?key=value']) assert.throws(() => validateObjectKey(key));
  assert.throws(() => readStorageConfig({}));
  assert.throws(() => readStorageConfig({ MINIO_ENDPOINT: 'http://localhost' }));
});

test('storage rejects public policies and masks internal failures', async () => {
  const publicStorage = createStorageService({ bucket: 'test-bucket' }, {
    bucketExists: async () => true,
    getBucketPolicy: async () => JSON.stringify({ Statement: [{ Effect: 'Allow', Principal: '*' }] }),
  });
  await assert.rejects(() => publicStorage.checkConnectivity(), StorageError);
  const failed = createStorageService({ bucket: 'test-bucket' }, {
    bucketExists: async () => { throw new Error('sensitive internal detail'); },
  });
  await assert.rejects(() => failed.bucketExists(), (error) => error.message === 'Object storage is unavailable.');
});
