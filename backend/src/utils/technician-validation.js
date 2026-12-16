import { bodyFields, invalid, normalizeEmail, text } from './validation.js';

// Require an explicit country calling code: no guessed country or invented number.
export function phoneNumber(value) {
  if (typeof value !== 'string' || !/^\+[\d ()-]+$/.test(value.trim())) invalid('Use a phone number with country code.');
  const normalized = value.trim().replace(/[ ()-]/g, '');
  if (!/^\+[1-9][0-9]{7,14}$/.test(normalized)) invalid('Invalid international phone number.');
  return normalized;
}
export function technicianBody(body, patch = false) {
  bodyFields(body, ['name', 'phoneNumber', 'employeeId', 'email']);
  if (!Object.keys(body).length) invalid();
  const data = {};
  if (!patch || Object.hasOwn(body, 'name')) data.name = text(body.name, 120, 'name');
  if (!patch || Object.hasOwn(body, 'phoneNumber')) data.phoneNumber = phoneNumber(body.phoneNumber);
  if (Object.hasOwn(body, 'email')) data.email = body.email === null || body.email === '' ? null : normalizeEmail(body.email);
  if (Object.hasOwn(body, 'employeeId')) {
    data.employeeId = body.employeeId === null || body.employeeId === '' ? null : text(body.employeeId, 40, 'employee ID').toUpperCase();
    if (data.employeeId && !/^[A-Z0-9][A-Z0-9_-]*$/.test(data.employeeId)) invalid('Invalid employee ID.');
  }
  return data;
}
export function technicianQuery(query) {
  bodyFields(query, ['search', 'status', 'page', 'pageSize']);
  const number = (v, fallback, max) => {
    if (v === undefined) return fallback;
    if (typeof v !== 'string' || !/^[1-9]\d*$/.test(v) || Number(v) > max) invalid('Invalid pagination.');
    return Number(v);
  };
  const status = query.status ?? 'all';
  if (!['all', 'active', 'inactive', 'PENDING_ACTIVATION', 'ACTIVE', 'RESET_REQUIRED'].includes(status)) invalid('Invalid technician status.');
  const search = query.search === undefined || query.search === '' ? '' : text(query.search, 100, 'search');
  return { search, status, page: number(query.page, 1, 100000), pageSize: number(query.pageSize, 20, 50) };
}
