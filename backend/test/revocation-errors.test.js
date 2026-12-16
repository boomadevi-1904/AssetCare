import test from 'node:test';
import assert from 'node:assert/strict';
import { createApp } from '../src/app.js';
import { ApiError } from '../src/utils/api-error.js';

test('HTTP authentication exposes only approved terminal-state codes without sensitive fields', async () => {
  for (const code of ['DEVICE_REVOKED', 'ACCOUNT_DISABLED', 'REACTIVATION_REQUIRED', undefined, 'P2002']) {
    const app = createApp(undefined, { authService: { authenticate: async () => { throw new ApiError(401, 'Authentication rejected.', code); } } });
    const server = app.listen(0, '127.0.0.1'); await new Promise((resolve) => server.once('listening', resolve));
    try {
      const response = await fetch(`http://127.0.0.1:${server.address().port}/api/auth/me`, { headers: { Authorization: 'Bearer synthetic.header.signature' } });
      assert.equal(response.status, 401);
      const body = await response.json();
      assert.deepEqual(Object.keys(body).sort(), ['DEVICE_REVOKED', 'ACCOUNT_DISABLED', 'REACTIVATION_REQUIRED'].includes(code) ? ['code', 'error'] : ['error']);
      if (code !== 'P2002') assert.equal(body.code, code);
    } finally { await new Promise((resolve) => server.close(resolve)); }
  }
});
