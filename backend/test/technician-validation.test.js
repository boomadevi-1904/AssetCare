import test from 'node:test';
import assert from 'node:assert/strict';
import { technicianBody, technicianQuery, phoneNumber } from '../src/utils/technician-validation.js';
import { validatePin } from '../src/services/technician-auth.service.js';
test('technician identity validation normalizes explicit international numbers and optional fields', () => {
  assert.equal(phoneNumber('+91 (98765) 43210'), '+919876543210');
  assert.deepEqual(technicianBody({ name: ' Technician ', phoneNumber: '+919876543210', employeeId: 'tech-001', email: '' }), { name: 'Technician', phoneNumber: '+919876543210', employeeId: 'TECH-001', email: null });
  for (const body of [{}, { name: 'A', phoneNumber: '9876543210' }, { name: 'A', phoneNumber: '+919876543210', role: 'ADMIN' }, { email: 'invalid' }]) assert.throws(() => technicianBody(body), (e) => e.status === 400);
  assert.equal(technicianQuery({ status: 'PENDING_ACTIVATION', page: '2' }).page, 2);
  assert.throws(() => technicianQuery({ page: '0' }));
});
test('PIN validation preserves leading zeros and rejects weak, mismatched and malformed PINs', () => {
  const acceptable = String.fromCharCode(48, 52, 57, 50, 55, 51);
  assert.equal(validatePin(acceptable, acceptable), acceptable);
  for (const pin of ['123456', '000000', '112233', '987654', '123123', '12345', 123456, '12345x']) assert.throws(() => validatePin(pin), (e) => e.status === 400);
  assert.throws(() => validatePin(acceptable, 'different'), (e) => e.status === 400);
});
