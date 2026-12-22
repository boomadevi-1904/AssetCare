import multer from 'multer';
import sharp from 'sharp';
import { createHash } from 'node:crypto';
import { ApiError } from '../utils/api-error.js';

export const photoLimits = Object.freeze({ count: 3, bytes: 8 * 1024 * 1024, requestBytes: 25 * 1024 * 1024 });
const parser = multer({ storage: multer.memoryStorage(), limits: { fileSize: photoLimits.bytes, files: photoLimits.count, fields: 1, fieldSize: 32 * 1024, parts: 4, headerPairs: 100 }, fileFilter: (req, file, cb) => ['image/jpeg', 'image/png'].includes(file.mimetype) ? cb(null, true) : cb(new ApiError(415, 'Only JPEG and PNG evidence is supported.')) }).array('photos', photoLimits.count);
// Bound aggregate buffering across requests. Reject before parsing, and release on disconnect.
let active = 0;
export function parsePhotos(req, res, next) {
  if (!req.is('multipart/form-data')) return next(new ApiError(415, 'Use multipart/form-data with metadata and photos.'));
  if (Number(req.get('content-length')) > photoLimits.requestBytes || active >= 2) return next(new ApiError(active >= 2 ? 429 : 413, 'Photo request limit reached. Retry with smaller photos.'));
  active++;
  let released = false;
  const release = () => { if (!released) { released = true; active--; } };
  res.once('close', release);
  res.once('finish', release);
  let received = 0;
  const counter = (chunk) => { received += chunk.length; if (received > photoLimits.requestBytes) req.destroy(); };
  req.on('data', counter);
  parser(req, res, (error) => {
    req.removeListener('data', counter);
    if (error) return next(error instanceof ApiError ? error : new ApiError(413, 'Invalid multipart request or attachment limits exceeded.'));
    if (Object.keys(req.body ?? {}).some((key) => key !== 'metadata') || typeof req.body?.metadata !== 'string') return next(new ApiError(400, 'One JSON metadata field is required.'));
    next();
  });
}
export async function validatePhotos(files) {
  if (!Array.isArray(files) || files.length < 1 || files.length > photoLimits.count) throw new ApiError(400, 'One to three evidence photos are required.');
  const result = [];
  for (const file of files) {
    const bytes = file.buffer;
    if (!Buffer.isBuffer(bytes) || bytes.length < 8 || bytes.length > photoLimits.bytes) throw new ApiError(413, 'Photo exceeds 8 MiB.');
    const png = bytes.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]));
    const jpeg = bytes[0] === 255 && bytes[1] === 216 && bytes[2] === 255;
    if ((file.mimetype !== 'image/png' || !png) && (file.mimetype !== 'image/jpeg' || !jpeg)) throw new ApiError(400, 'Photo signature does not match JPEG or PNG.');
    try {
      // Fully decode with pixel/frame limits, re-encode and remove EXIF (including GPS).
      const image = sharp(bytes, { limitInputPixels: 24000000, animated: false, failOn: 'warning' });
      const meta = await image.metadata();
      if (!['jpeg', 'png'].includes(meta.format) || (meta.pages ?? 1) !== 1) throw new Error();
      const buffer = await image.resize({ width: 2400, height: 2400, fit: 'inside', withoutEnlargement: true }).jpeg({ quality: 85 }).toBuffer();
      result.push({ buffer, checksum: createHash('sha256').update(bytes).digest('hex'), size: buffer.length, mimeType: 'image/jpeg', originalFileName: 'evidence.jpg' });
    } catch { throw new ApiError(400, 'Photo cannot be safely decoded. Use a valid JPEG or PNG.'); }
  }
  return result;
}
