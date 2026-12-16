import jwt from 'jsonwebtoken';
import { randomUUID } from 'node:crypto';
import { ApiError } from '../utils/api-error.js';
import { uuidPattern } from '../utils/validation.js';
export const safeUserSelect = { id: true, name: true, email: true, phoneNumber: true, employeeId: true, role: true, isActive: true, onboardingStatus: true };
export async function issueSession(tx, config, user, deviceId = null) {
  const id = randomUUID();
  await tx.session.create({ data: { id, userId: user.id, deviceId, expiresAt: new Date(Date.now() + config.ttl * 1000) } });
  const accessToken = jwt.sign({ role: user.role, type: 'access', sid: id, ...(deviceId ? { did: deviceId } : {}) }, config.secret, {
    algorithm: 'HS256', issuer: config.issuer, audience: config.audience, expiresIn: config.ttl, subject: user.id, jwtid: id,
  });
  return { accessToken, user: Object.fromEntries(Object.keys(safeUserSelect).map((key) => [key, user[key]])) };
}
export function verifyAccess(token, config) {
  const invalid = () => new ApiError(401, 'Invalid or expired session.');
  try {
    const { header, payload: c } = jwt.verify(token, config.secret, { algorithms: ['HS256'], issuer: config.issuer, audience: config.audience, maxAge: config.ttl, complete: true });
    if (header.typ !== 'JWT' || c.type !== 'access' || !uuidPattern.test(c.sub) || !uuidPattern.test(c.sid) || c.jti !== c.sid
      || !Number.isInteger(c.iat) || !Number.isInteger(c.exp) || c.iat > Date.now() / 1000 + 5 || c.exp <= c.iat || c.exp - c.iat > config.ttl
      || !['ADMIN', 'TECHNICIAN'].includes(c.role) || (c.role === 'TECHNICIAN' && !uuidPattern.test(c.did))) throw invalid();
    return c;
  } catch { throw invalid(); }
}
