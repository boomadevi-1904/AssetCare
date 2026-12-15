import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { getPrisma, disconnectDatabase } from '../src/config/database.js';

const base = 'http://127.0.0.1:5000';
let createdId;
const code = `CHECK-${randomUUID().slice(0, 12).toUpperCase()}`;
async function request(path, { method = 'GET', token, body } = {}) {
  const response = await fetch(base + path, { method, headers: { ...(token ? { Authorization: `Bearer ${token}` } : {}), ...(body ? { 'Content-Type': 'application/json' } : {}) }, body: body ? JSON.stringify(body) : undefined, signal: AbortSignal.timeout(5000) });
  return { status: response.status, data: await response.json() };
}
try {
  if (process.env.NODE_ENV !== 'development' || process.env.DEV_USER_PROVISIONING !== 'true') throw new Error();
  const tokens = {};
  for (const role of ['ADMIN', 'TECHNICIAN']) {
    const email = process.env[`DEV_${role}_EMAIL`];
    const password = process.env[`DEV_${role}_PASSWORD`];
    if (!email || !password) throw new Error();
    const login = await request('/api/auth/login', { method: 'POST', body: { email, password } });
    assert.equal(login.status, 200); assert.equal(login.data.user.role, role);
    assert.equal('passwordHash' in login.data.user, false);
    tokens[role] = login.data.accessToken;
    const me = await request('/api/auth/me', { token: tokens[role] });
    assert.equal(me.status, 200); assert.equal(me.data.user.role, role);
  }
  const draft = { assetCode: code, name: 'Temporary Day 2 verification', category: 'Development verification', location: 'Local test only' };
  const created = await request('/api/assets', { method: 'POST', token: tokens.ADMIN, body: draft });
  assert.equal(created.status, 201); createdId = created.data.asset.id;
  assert.equal((await request('/api/assets', { method: 'POST', token: tokens.ADMIN, body: draft })).status, 409);
  assert.equal((await request('/api/assets', { method: 'POST', token: tokens.TECHNICIAN, body: draft })).status, 403);
  assert.equal((await request(`/api/assets/${createdId}`, { method: 'PATCH', token: tokens.ADMIN, body: { name: 'Updated temporary verification' } })).status, 200);
  assert.equal((await request(`/api/assets/${createdId}`, { method: 'PATCH', token: tokens.ADMIN, body: { assetCode: 'IMMUTABLE' } })).status, 400);
  const list = await request(`/api/assets?search=${code}&category=Development%20verification&pageSize=1`, { token: tokens.TECHNICIAN });
  assert.equal(list.status, 200); assert.equal(list.data.pagination.total, 1);
  assert.equal((await request(`/api/assets/${createdId}`, { method: 'DELETE', token: tokens.ADMIN })).data.asset.isActive, false);
  assert.equal((await request(`/api/assets/code/${code}`, { token: tokens.TECHNICIAN })).status, 404);
  assert.equal((await request(`/api/assets/${createdId}`, { token: tokens.ADMIN })).status, 200);
  assert.equal((await request(`/api/assets/${createdId}`, { method: 'PATCH', token: tokens.ADMIN, body: { isActive: true } })).data.asset.isActive, true);
  assert.equal((await request(`/api/assets/code/${code}`, { token: tokens.TECHNICIAN })).status, 200);
  assert.equal((await request('/api/assets')).status, 401);
  console.log('PASS: live development-account login/profile for both roles; no hashes exposed.');
  console.log('PASS: live create/update/search/filter/pagination/soft-delete/reactivation, immutable code, duplicate rejection and technician restrictions.');
} catch {
  console.error('Day 2 live verification failed. Check backend health and local development configuration; secrets withheld.');
  process.exitCode = 1;
} finally {
  try {
    if (createdId) {
      await getPrisma().asset.deleteMany({ where: { id: createdId, assetCode: code } });
      console.log('Removed only the uniquely identified temporary verification asset; sample assets preserved.');
    }
  } catch { console.error('Temporary asset cleanup failed; no unrelated records were modified.'); process.exitCode = 1; }
  await disconnectDatabase();
}
