import { randomBytes } from 'node:crypto';
import { appendFileSync } from 'node:fs';

if (!process.env.GITHUB_ACTIONS || !process.env.GITHUB_ENV) throw new Error('This helper is for isolated GitHub Actions runners only.');
appendFileSync(process.env.GITHUB_ENV, `JWT_SECRET=${randomBytes(32).toString('hex')}\nAUTH_PEPPER=${randomBytes(32).toString('hex')}\n`);
console.log('Ephemeral CI authentication settings generated without displaying values.');
