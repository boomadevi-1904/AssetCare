import http from 'node:http';
import https from 'node:https';
import { Client } from 'minio';
import { readStorageConfig } from '../config/storage.js';

export class StorageError extends Error {
  constructor() {
    super('Object storage is unavailable.');
    this.name = 'StorageError';
  }
}

export function validateObjectKey(key) {
  if (typeof key !== 'string' || !/^[a-zA-Z0-9][a-zA-Z0-9/_.-]{0,511}$/.test(key)
      || key.split('/').some((part) => !part || part === '.' || part === '..')) {
    throw new Error('Invalid object key.');
  }
  return key;
}

export function createStorageService(config, injectedClient) {
  const protocol = config.useSSL ? https : http;
  const client = injectedClient ?? new Client({
    ...config,
    region: 'us-east-1',
    retryOptions: { disableRetry: true },
    // A fresh abort signal bounds DNS, connection, headers, and response body.
    transport: {
      request(options, callback) {
        return protocol.request({ ...options, signal: AbortSignal.timeout(2500) }, callback);
      },
    },
  });
  const bucket = config.bucket;
  const safe = async (operation) => {
    try { return await operation(); } catch { throw new StorageError(); }
  };
  const bucketExists = () => safe(() => client.bucketExists(bucket));
  const checkPrivate = () => safe(async () => {
    try {
      const policy = await client.getBucketPolicy(bucket);
      if (policy && JSON.parse(policy).Statement?.length) throw new StorageError();
    } catch (error) {
      if (error.code !== 'NoSuchBucketPolicy') throw error;
    }
    return true;
  });

  return {
    bucketExists,
    async checkConnectivity() {
      if (!await bucketExists()) throw new StorageError();
      return checkPrivate();
    },
    ensureBucket: () => safe(async () => {
      if (!await client.bucketExists(bucket)) {
        try { await client.makeBucket(bucket, 'us-east-1'); } catch (error) {
          if (!['BucketAlreadyOwnedByYou', 'BucketAlreadyExists'].includes(error.code)) throw error;
        }
      }
      // Remove any bucket policy. No anonymous grants are ever created.
      await client.setBucketPolicy(bucket, '');
      return true;
    }),
    uploadObject(key, data, mimeType = 'application/octet-stream') {
      validateObjectKey(key);
      if (!Buffer.isBuffer(data) || data.length > 10 * 1024 * 1024) throw new Error('Object must be a buffer of at most 10 MB.');
      if (!/^[\w.+-]+\/[\w.+-]+$/.test(mimeType)) throw new Error('Invalid MIME type.');
      return safe(() => client.putObject(bucket, key, data, data.length, { 'Content-Type': mimeType }));
    },
    retrieveObject(key) {
      validateObjectKey(key);
      return safe(async () => {
        const stream = await client.getObject(bucket, key);
        const chunks = [];
        let size = 0;
        for await (const chunk of stream) {
          size += chunk.length;
          if (size > 10 * 1024 * 1024) { stream.destroy(); throw new StorageError(); }
          chunks.push(chunk);
        }
        return Buffer.concat(chunks);
      });
    },
    deleteObject(key) {
      validateObjectKey(key);
      return safe(() => client.removeObject(bucket, key));
    },
    presignedAccessUrl(key, expiresInSeconds = 60) {
      validateObjectKey(key);
      if (!Number.isInteger(expiresInSeconds) || expiresInSeconds < 1 || expiresInSeconds > 900) throw new Error('URL expiry must be 1–900 seconds.');
      return safe(() => client.presignedGetObject(bucket, key, expiresInSeconds));
    },
  };
}

let storage;
export function getStorageService() {
  storage ??= createStorageService(readStorageConfig());
  return storage;
}
