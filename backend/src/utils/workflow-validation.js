import { bodyFields, invalid, text, uuid } from './validation.js';

export const conditions = ['GOOD', 'FAIR', 'DAMAGED'];
export const reviewStatuses = ['PENDING', 'APPROVED', 'REJECTED'];
export const maintenanceStatuses = ['OPEN', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED'];
export const priorities = ['LOW', 'MEDIUM', 'HIGH'];
export function oneOf(value, values, field) {
  if (!values.includes(value)) invalid(`Invalid ${field}.`);
  return value;
}
export function date(value, field, { future = false } = {}) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}T/.test(value)) invalid(`Invalid ${field}.`);
  const result = new Date(value);
  if (!Number.isFinite(result.getTime()) || (!future && result.getTime() > Date.now() + 300000)) invalid(`Invalid ${field}.`);
  return result;
}
function coordinate(value, min, max, field) {
  if (typeof value !== 'number' || !Number.isFinite(value) || value < min || value > max) invalid(`Invalid ${field}.`);
  return value;
}
export function inspectionBody(body) {
  bodyFields(body, ['clientSubmissionId', 'assetId', 'condition', 'remarks', 'maintenanceRequired', 'latitude', 'longitude', 'locationAccuracy', 'locationCapturedAt', 'inspectedAt']);
  if (typeof body.maintenanceRequired !== 'boolean') invalid('Maintenance requirement is required.');
  const remarks = body.remarks === '' ? '' : text(body.remarks, 5000, 'remarks');
  if (body.maintenanceRequired && remarks.length < 10) invalid('Describe the maintenance need in at least 10 characters.');
  return {
    clientSubmissionId: uuid(body.clientSubmissionId), assetId: uuid(body.assetId),
    condition: oneOf(body.condition, conditions, 'condition'), remarks, maintenanceRequired: body.maintenanceRequired,
    latitude: coordinate(body.latitude, -90, 90, 'latitude'), longitude: coordinate(body.longitude, -180, 180, 'longitude'),
    locationAccuracy: coordinate(body.locationAccuracy, 0, 100000, 'location accuracy'),
    locationCapturedAt: date(body.locationCapturedAt, 'location timestamp'), inspectedAt: date(body.inspectedAt, 'inspection timestamp'),
  };
}
export function pageQuery(query, allowed = []) {
  bodyFields(query, ['page', 'pageSize', ...allowed]);
  const integer = (value, fallback, max) => {
    if (value === undefined) return fallback;
    if (typeof value !== 'string' || !/^[1-9]\d*$/.test(value) || Number(value) > max) invalid('Invalid pagination.');
    return Number(value);
  };
  return { page: integer(query.page, 1, 100000), pageSize: integer(query.pageSize, 20, 50) };
}
export function inspectionQuery(query, role) {
  const result = pageQuery(query, ['search', 'assetId', 'technicianId', 'condition', 'status', 'maintenanceRequired', 'from', 'to']);
  for (const key of ['assetId', 'technicianId']) if (query[key] !== undefined) result[key] = uuid(query[key]);
  if (role !== 'ADMIN' && result.technicianId) invalid('Technician filter requires ADMIN.');
  if (query.condition !== undefined) result.condition = oneOf(query.condition, conditions, 'condition');
  if (query.status !== undefined) result.status = oneOf(query.status, reviewStatuses, 'status');
  if (query.search !== undefined) result.search = text(query.search, 100, 'search');
  if (query.maintenanceRequired !== undefined) result.maintenanceRequired = oneOf(query.maintenanceRequired, ['true', 'false'], 'maintenance filter') === 'true';
  for (const key of ['from', 'to']) if (query[key] !== undefined) result[key] = date(query[key], key, { future: true });
  if (result.from && result.to && result.from > result.to) invalid('Invalid date range.');
  return result;
}
export function reviewBody(body, status) {
  bodyFields(body, ['reviewRemarks']);
  const remarks = body.reviewRemarks ? text(body.reviewRemarks, 5000, 'review remarks') : '';
  if (status === 'REJECTED' && remarks.length < 10) invalid('Rejection needs at least 10 characters.');
  return remarks;
}
export function maintenanceBody(body, patch = false) {
  bodyFields(body, patch ? ['title', 'description', 'priority', 'assignedTechnicianId', 'dueDate'] : ['assetId', 'inspectionId', 'title', 'description', 'priority', 'assignedTechnicianId', 'dueDate']);
  if (!Object.keys(body).length) invalid();
  const data = {};
  for (const [key, max] of Object.entries({ title: 160, description: 5000 })) if (!patch || body[key] !== undefined) data[key] = text(body[key], max, key);
  for (const key of patch ? ['assignedTechnicianId'] : ['assetId', 'assignedTechnicianId']) if (!patch || body[key] !== undefined) data[key] = uuid(body[key]);
  if (body.inspectionId !== undefined) data.inspectionId = uuid(body.inspectionId);
  if (body.priority !== undefined) data.priority = oneOf(body.priority, priorities, 'priority');
  if (body.dueDate !== undefined) data.dueDate = body.dueDate === null ? null : date(body.dueDate, 'due date', { future: true });
  return data;
}
