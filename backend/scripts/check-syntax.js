import { readdir } from 'node:fs/promises';
import { spawnSync } from 'node:child_process';

let count = 0;
async function check(directory) {
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    const path = `${directory}/${entry.name}`;
    if (entry.isDirectory()) await check(path);
    else if (entry.name.endsWith('.js')) {
      const result = spawnSync(process.execPath, ['--check', path], { stdio: 'inherit' });
      if (result.status !== 0) process.exit(1);
      count++;
    }
  }
}
for (const directory of ['src', 'scripts', 'prisma', 'test']) await check(directory);
const config = spawnSync(process.execPath, ['--check', 'prisma.config.js'], { stdio: 'inherit' });
if (config.status !== 0) process.exit(1);
console.log(`JavaScript syntax passed for ${count + 1} files.`);
