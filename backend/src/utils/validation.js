import { ApiError } from './api-error.js';

export const invalid = (message = 'Invalid request.') => { throw new ApiError(400, message); };
export const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
export function uuid(value) {
  if (typeof value !== 'string' || !uuidPattern.test(value)) invalid('Invalid asset ID.');
  return value;
}
export function bodyFields(value, allowed) {
  if (!value || typeof value !== 'object' || Array.isArray(value) || Object.keys(value).some((key) => !allowed.includes(key))) invalid();
  return value;
}
export function text(value, max, field) {
  if (typeof value !== 'string' || !value.trim() || value.trim().length > max || /[\u0000-\u0008\u000B\u000C\u000E-\u001F]/.test(value)) invalid(`Invalid ${field}.`);
  return value.trim();
}
export function normalizeEmail(value) {
  const email = text(value, 254, 'email').toLowerCase();
  const [local, domain, extra] = email.split('@');
  if (extra !== undefined || !local || local.length > 64 || !domain || !/^[a-z0-9._%+-]+$/.test(local)
      || local.startsWith('.') || local.endsWith('.') || local.includes('..') || !domain.includes('.')
      || domain.split('.').some((part) => !/^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/.test(part))) invalid('Invalid email.');
  return email;
}
export function password(value, { provisioning = false } = {}) {
  if (typeof value !== 'string' || value.length < (provisioning ? 12 : 1) || Buffer.byteLength(value, 'utf8') > 72 || value.includes('\0')) invalid('Password must fit within 72 UTF-8 bytes.');
  return value;
}
export function loginBody(body) {
  bodyFields(body, ['email', 'password']);
  return { email: normalizeEmail(body.email), password: password(body.password) };
}
export function assetCode(value) {
  const code = text(value, 64, 'asset code').toUpperCase();
  if (!/^[A-Z0-9][A-Z0-9_-]*$/.test(code)) invalid('Asset code may contain letters, numbers, hyphens and underscores.');
  return code;
}
export function assetBody(body, { patch = false } = {}) {
  const editable = ['name', 'category', 'location', 'description', 'isActive'];
  bodyFields(body, patch ? editable : ['assetCode', ...editable]);
  if (!Object.keys(body).length) invalid();
  const data = {};
  if (!patch) data.assetCode = assetCode(body.assetCode);
  for (const [field, max] of Object.entries({ name: 160, category: 100, location: 255 })) {
    if (!patch || Object.hasOwn(body, field)) data[field] = text(body[field], max, field);
  }
  if (Object.hasOwn(body, 'description')) {
    if (body.description !== null && (typeof body.description !== 'string' || body.description.length > 5000 || body.description.includes('\0'))) invalid('Invalid description.');
    data.description = body.description?.trim() || null;
  }
  if (Object.hasOwn(body, 'isActive')) {
    if (typeof body.isActive !== 'boolean') invalid('Invalid active status.');
    data.isActive = body.isActive;
  }
  return data;
}
export function assetQuery(query, role) {
  bodyFields(query, ['search', 'category', 'page', 'pageSize', 'status']);
  const integer = (value, fallback, max) => {
    if (value === undefined) return fallback;
    if (typeof value !== 'string' || !/^[1-9][0-9]*$/.test(value) || Number(value) > max) invalid('Invalid pagination.');
    return Number(value);
  };
  const result = { page: integer(query.page, 1, 100000), pageSize: integer(query.pageSize, 20, 50) };
  for (const key of ['search', 'category']) {
    if (query[key] !== undefined) {
      if (typeof query[key] !== 'string' || query[key].trim().length > 100) invalid('Invalid asset filter.');
      result[key] = query[key].trim();
    }
  }
  result.status = query.status ?? (role === 'ADMIN' ? 'all' : 'active');
  if (!['all', 'active', 'inactive'].includes(result.status)) invalid('Invalid status filter.');
  if (role !== 'ADMIN' && result.status !== 'active') throw new ApiError(403, 'Insufficient permissions.');
  return result;
}
