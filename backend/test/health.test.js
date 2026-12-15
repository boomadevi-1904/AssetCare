import test from 'node:test';
import assert from 'node:assert/strict';
import { createApp } from '../src/app.js';
import { getReadiness } from '../src/services/readiness.service.js';
import { checkDatabase } from '../src/services/database.service.js';
import { closeResources } from '../src/services/shutdown.service.js';

async function serve(options, action) {
  const server = createApp(options).listen(0, '127.0.0.1');
  await new Promise((resolve) => server.once('listening', resolve));
  try { await action(`http://127.0.0.1:${server.address().port}`); }
  finally { await new Promise((resolve) => server.close(resolve)); }
}

test('liveness stays exact when dependencies fail; readiness reports accurate failures', async () => {
  const failure = () => { throw new Error('private connection detail'); };
  await serve({ checks: { database: failure, storage: failure } }, async (base) => {
    const live = await fetch(`${base}/api/health`);
    assert.equal(live.status, 200);
    assert.deepEqual(await live.json(), { status: 'ok', service: 'AssetCare API' });
    const ready = await fetch(`${base}/api/health/ready`);
    assert.equal(ready.status, 503);
    assert.deepEqual(await ready.json(), { status: 'not_ready', services: { database: 'unavailable', storage: 'unavailable' } });
  });
});

test('readiness returns 200 only when both services are connected', async () => {
  await serve({ checks: { database: async () => true, storage: async () => true } }, async (base) => {
    const result = await fetch(`${base}/api/health/ready`);
    assert.equal(result.status, 200);
    assert.deepEqual(await result.json(), { status: 'ready', services: { database: 'connected', storage: 'connected' } });
  });
});

test('individual failures and a hung check are bounded', async () => {
  const result = await getReadiness({ checks: { database: async () => true, storage: () => new Promise(() => {}) }, timeoutMs: 20 });
  assert.deepEqual(result, { status: 'not_ready', services: { database: 'connected', storage: 'timeout' } });
  const partial = await getReadiness({ checks: { database: async () => false, storage: async () => true } });
  assert.deepEqual(partial.services, { database: 'unavailable', storage: 'connected' });
});

test('database failures are masked and graceful shutdown disconnects after HTTP closes', async () => {
  await assert.rejects(() => checkDatabase({ $queryRaw: async () => { throw new Error('private detail'); } }), { message: 'Database is unavailable.' });
  const order = [];
  await closeResources({ close: (callback) => { order.push('http'); callback(); } }, async () => { order.push('database'); });
  assert.deepEqual(order, ['http', 'database']);
  await assert.rejects(() => closeResources({ close: () => {} }, async () => {}, 10), { message: 'Shutdown timed out.' });
});
