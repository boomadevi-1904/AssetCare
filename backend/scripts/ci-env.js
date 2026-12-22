import { randomBytes } from 'node:crypto';
import { appendFileSync } from 'node:fs';

if (!process.env.GITHUB_ACTIONS || !process.env.GITHUB_ENV) throw new Error('This helper is for isolated GitHub Actions runners only.');
const jwtSecret = randomBytes(32).toString('hex'), pepper = randomBytes(32).toString('hex');
// GitHub consumes these workflow commands without displaying their values and
// masks subsequent step environment headers. Never run this helper outside CI.
process.stdout.write(`::add-mask::${jwtSecret}\n::add-mask::${pepper}\n`);
appendFileSync(process.env.GITHUB_ENV, `JWT_SECRET=${jwtSecret}\nAUTH_PEPPER=${pepper}\n`);
console.log('Ephemeral CI authentication settings generated without displaying values.');
