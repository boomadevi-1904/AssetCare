import bcrypt from 'bcrypt';
import { getPrisma, disconnectDatabase } from '../src/config/database.js';
import { readAuthConfig } from '../src/config/auth.js';
import { normalizeEmail, password, text } from '../src/utils/validation.js';

try {
  if (process.env.NODE_ENV !== 'development' || process.env.DEV_USER_PROVISIONING !== 'true') throw new Error();
  const config = readAuthConfig();
  const db = getPrisma();
  const accounts = ['ADMIN', 'TECHNICIAN'].map((role) => ({
    role, email: normalizeEmail(process.env[`DEV_${role}_EMAIL`]),
    name: text(process.env[`DEV_${role}_NAME`], 120, 'name'),
    password: password(process.env[`DEV_${role}_PASSWORD`], { provisioning: true }),
  }));
  if (accounts[0].email === accounts[1].email) throw new Error();
  for (const account of accounts) {
    const found = await db.user.findUnique({ where: { email: account.email }, select: { role: true } });
    if (found) {
      if (found.role !== account.role) throw new Error();
      console.log(`${account.role} development account already exists; password and profile unchanged.`);
      continue;
    }
    await db.user.create({ data: {
      email: account.email, name: account.name, role: account.role,
      passwordHash: await bcrypt.hash(account.password, config.rounds),
    } });
    console.log(`${account.role} development account created; no credentials displayed.`);
  }
} catch {
  console.error('Development provisioning refused or failed. Check opt-in, environment values, account conflicts, and database health.');
  process.exitCode = 1;
} finally { await disconnectDatabase(); }
