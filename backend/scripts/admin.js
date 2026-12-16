import bcrypt from 'bcrypt';
import { createInterface } from 'node:readline/promises';
import { getPrisma, disconnectDatabase } from '../src/config/database.js';
import { readAuthConfig } from '../src/config/auth.js';
import { normalizeEmail, password, text } from '../src/utils/validation.js';

import { hidden } from './terminal.js';

try {
  if (!process.stdin.isTTY || !process.stdout.isTTY) throw Error();
  const mode = process.argv[2];
  if (!['bootstrap', 'recover'].includes(mode)) throw Error();
  const db = getPrisma();
  const rl = createInterface({ input: process.stdin, output: process.stdout });
  let name, email, confirm;
  try {
    if (mode === 'bootstrap') name = text(await rl.question('Administrator name: '), 120, 'name');
    email = normalizeEmail(await rl.question('Administrator email: '));
    if (mode === 'recover') confirm = await rl.question('Local database operator recovery revokes all admin sessions. Type RECOVER: ');
  } finally { rl.close(); }
  if (mode === 'recover' && confirm !== 'RECOVER') throw Error();
  const secret = password(await hidden('New password (12+ characters, upper/lower/number/symbol): '), { provisioning: true });
  if (!/[A-Z]/.test(secret) || !/[a-z]/.test(secret) || !/[0-9]/.test(secret) || !/[^a-zA-Z0-9]/.test(secret) || secret.toLowerCase().includes(email.split('@')[0])) throw Error();
  if (secret !== await hidden('Confirm password: ')) throw Error();
  const passwordHash = await bcrypt.hash(secret, readAuthConfig().rounds);
  await db.$transaction(async (tx) => {
    await tx.$queryRaw`SELECT pg_advisory_xact_lock(18347291)`;
    if (mode === 'bootstrap') {
      if (await tx.user.count({ where: { role: 'ADMIN' } })) throw Error();
      const user = await tx.user.create({ data: { name, email, passwordHash, role: 'ADMIN', onboardingStatus: 'ACTIVE' } });
      await tx.securityAudit.create({ data: { actorId: user.id, targetId: user.id, action: 'ADMIN_BOOTSTRAPPED' } });
    } else {
      const user = await tx.user.findUnique({ where: { email } });
      if (!user || user.role !== 'ADMIN' || !user.isActive) throw Error();
      await tx.$queryRaw`SELECT id FROM users WHERE id = ${user.id}::uuid FOR UPDATE`;
      await tx.user.update({ where: { id: user.id }, data: { passwordHash } });
      await tx.session.updateMany({ where: { userId: user.id, revokedAt: null }, data: { revokedAt: new Date() } });
      await tx.securityAudit.create({ data: { actorId: user.id, targetId: user.id, action: 'ADMIN_OPERATOR_RECOVERY' } });
    }
  });
  console.log('Administrator operation completed; no credentials stored outside PostgreSQL.');
} catch { console.error('Administrator operation refused. Check terminal, password requirements, existing accounts and database availability.'); process.exitCode = 1; }
finally { await disconnectDatabase(); }
