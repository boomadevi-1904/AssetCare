import './env.js';

export function readStorageConfig(source = process.env) {
  const required = (name) => {
    const value = source[name];
    if (!value || value.includes('replace_with_')) throw new Error(`Configure ${name}.`);
    return value;
  };
  const endPoint = required('MINIO_ENDPOINT');
  if (!/^[a-zA-Z0-9.-]+$/.test(endPoint)) throw new Error('MINIO_ENDPOINT must be a hostname without a scheme or path.');
  const port = Number(required('MINIO_PORT'));
  if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error('Invalid MINIO_PORT.');
  if (!['true', 'false'].includes(required('MINIO_USE_SSL'))) throw new Error('MINIO_USE_SSL must be true or false.');
  const bucket = required('MINIO_BUCKET');
  if (!/^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$/.test(bucket)) throw new Error('Invalid MINIO_BUCKET.');
  const accessKey = required('MINIO_ACCESS_KEY');
  const secretKey = required('MINIO_SECRET_KEY');
  if (accessKey.length < 3 || secretKey.length < 8) throw new Error('Invalid storage credential length.');
  return { endPoint, port, bucket, accessKey, secretKey, useSSL: source.MINIO_USE_SSL === 'true' };
}
