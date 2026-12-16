import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { createApp } from '../src/app.js';
import { getPrisma, disconnectDatabase } from '../src/config/database.js';
export async function verifyDay3(email, password) {
  if (process.env.NODE_ENV !== 'development') throw Error();
  const server = createApp().listen(0, '127.0.0.1');
  await new Promise((resolve) => server.once('listening', resolve));
  const base = `http://127.0.0.1:${server.address().port}`;
  const employeeId = `VERIFY-${randomUUID().slice(0,12)}`, phoneNumber = '+999' + String(Date.now()).slice(-10);
  let id;
  async function call(path, token, body) {
    const res = await fetch(base + path, { method: body ? 'POST' : 'GET', headers: { ...(token ? { Authorization: `Bearer ${token}` } : {}), ...(body ? {'Content-Type':'application/json'} : {}) }, body: body ? JSON.stringify(body) : undefined, signal: AbortSignal.timeout(10000) });
    return { status: res.status, data: await res.json() };
  }
  try {
    assert.equal((await call('/api/health')).status,200); assert.equal((await call('/api/health/ready')).status,200);
    const admin = await call('/api/auth/login',null,{email,password}); assert.equal(admin.status,200); const at = admin.data.accessToken;
    assert.equal((await call('/api/auth/reauthenticate',at,{password})).status,200);
    const created = await call('/api/technicians',at,{name:'Isolated Day 3 verification',phoneNumber,employeeId}); assert.equal(created.status,201); id=created.data.technician.id;
    const path=`/api/technicians/${id}`;
    const pin=[0,4,9,2,7,3].join('');
    async function activate(code) {
      const grant=await call('/api/auth/technician/verify-activation',null,{phoneNumber,code}); assert.equal(grant.status,200);
      const result=await call('/api/auth/technician/set-pin',null,{onboardingCredential:grant.data.onboardingCredential,pin,confirmation:pin,deviceIdentifier:randomUUID(),deviceName:'Verification client',platform:'android'}); assert.equal(result.status,200); return result.data;
    }
    let issued=await call(`${path}/activation-code`,at,{}); assert.equal(issued.status,200);
    let device=await activate(issued.data.code);
    assert.equal((await call('/api/assets',device.accessToken)).status,200);
    assert.equal((await call('/api/technicians',device.accessToken)).status,403);
    assert.equal((await call('/api/auth/technician/logout',device.accessToken,{})).status,200);
    assert.equal((await call('/api/auth/me',device.accessToken)).status,401);
    const credentials=()=>({phoneNumber,deviceId:device.device.id,deviceCredential:device.deviceCredential,pin});
    const login=await call('/api/auth/technician/pin-login',null,credentials()); assert.equal(login.status,200);
    issued=await call(`${path}/reset-pin`,at,{}); assert.equal(issued.status,200);
    assert.equal((await call('/api/auth/me',login.data.accessToken)).status,401);
    assert.equal((await call('/api/auth/technician/pin-login',null,credentials())).status,401);
    device=await activate(issued.data.code);
    assert.equal((await call(`${path}/devices/${device.device.id}/revoke`,at,{})).status,200);
    assert.equal((await call('/api/auth/me',device.accessToken)).status,401);
    assert.equal((await call(`${path}/deactivate`,at,{})).status,200);
    assert.equal((await call('/api/auth/technician/pin-login',null,credentials())).status,401);
    assert.equal((await call('/api/auth/me',at)).status,200);
    assert.equal((await call('/api/assets',at)).status,200);
    await call('/api/auth/logout',at,{});
    console.log('PASS: live health/readiness, existing ADMIN, technician create/activation/PIN/device/assets, logout/PIN login, reset, old-credential rejection, device revocation and deactivation. Secrets withheld.');
  } finally {
    try {
      if(id) await getPrisma().$transaction(async(tx)=>{
        if(!await tx.user.findFirst({where:{id,employeeId,phoneNumber}})) return;
        await tx.session.deleteMany({where:{userId:id}}); await tx.activationChallenge.deleteMany({where:{userId:id}});
        await tx.registeredDevice.deleteMany({where:{userId:id}}); await tx.securityAudit.deleteMany({where:{targetId:id}});
        await tx.user.delete({where:{id}});
      });
    } finally { await new Promise((resolve)=>server.close(resolve)); await disconnectDatabase(); }
  }
}

// No account credentials in env: the normal CLI prompts locally and hides input.
if (process.argv[1] && import.meta.url === (await import('node:url')).pathToFileURL(process.argv[1]).href) {
  try {
    if (!process.stdin.isTTY) throw Error();
    const { createInterface } = await import('node:readline/promises');
    const { hidden } = await import('./terminal.js');
    const rl = createInterface({ input: process.stdin, output: process.stdout });
    let email;
    try { email = (await rl.question('Existing ADMIN email: ')).trim().toLowerCase(); } finally { rl.close(); }
    await verifyDay3(email, await hidden('ADMIN password: '));
  } catch { console.error('Day 3 verification failed; credentials and internal details withheld.'); process.exitCode = 1; }
}
