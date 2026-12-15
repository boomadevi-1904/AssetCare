import test from 'node:test';
import assert from 'node:assert/strict';
import { createAssetService } from '../src/services/asset.service.js';
import { assetBody, assetQuery, assetCode } from '../src/utils/validation.js';

test('asset validation keeps codes stable and rejects mass assignment and invalid filters', () => {
  assert.equal(assetCode(' ast-001 '), 'AST-001');
  for (const body of [{ assetCode: 'NEW' }, { role: 'ADMIN' }, { isActive: 'false' }, { name: '' }]) assert.throws(() => assetBody(body, { patch: true }));
  assert.throws(() => assetQuery({ status: 'all' }, 'TECHNICIAN'), (error) => error.status === 403);
  assert.throws(() => assetQuery({ page: '-1' }, 'ADMIN'));
});

test('database failures and duplicate codes are sanitized', async () => {
  for (const [code, status] of [['P2002', 409], ['P2025', 404], ['PRIVATE_DB_ERROR', 503]]) {
    const service = createAssetService({ asset: { update: async () => { throw { code, message: 'private connection detail' }; } } });
    await assert.rejects(() => service.update('test', {}), (error) => error.status === status && !error.message.includes('private'));
  }
});
