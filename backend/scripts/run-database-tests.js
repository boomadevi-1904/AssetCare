import { readdir } from 'node:fs/promises';
import { spawn } from 'node:child_process';
import { getPrisma, disconnectDatabase } from '../src/config/database.js';

const suite = process.argv[2];
if (!['integration', 'concurrency'].includes(suite)) throw new Error('Choose a database test suite.');
try {
  await getPrisma().$queryRaw`SELECT 1`;
} catch {
  console.error('Database tests blocked: configured PostgreSQL is unavailable. No reset or recovery attempted.');
  process.exitCode = 1;
} finally { await disconnectDatabase(); }
if (!process.exitCode) {
  const files = (await readdir(`test/${suite}`)).filter((name) => name.endsWith('.test.js')).sort().map((name) => `test/${suite}/${name}`);
  const child = spawn(process.execPath, ['--test', '--test-reporter=spec', ...files], { stdio: ['ignore', 'pipe', 'pipe'] });
  let output = '';
  child.stdout.on('data', (chunk) => { output += chunk; });
  // Raw driver/SDK error objects may contain connection details; never relay them.
  child.stderr.on('data', () => {});
  child.on('error', () => { console.error('Database test runner could not start.'); process.exitCode = 1; });
  child.on('close', (code) => {
    for (const line of output.split('\n')) {
      if (/^[✔✖ℹ]/u.test(line) || line.startsWith('Workflow fixture cleanup failed (code=')) console.log(line);
    }
    if (code) console.error('Database suite failed. Inspect the named assertions; internal driver details were withheld.');
    process.exitCode = code === 0 ? 0 : 1;
  });
}
