import { createInterface } from 'node:readline/promises';
import { Writable } from 'node:stream';
export async function hidden(prompt) {
  if (!process.stdin.isTTY || !process.stdout.isTTY) throw new Error('An interactive terminal is required.');
  process.stdout.write(prompt);
  const output = new Writable({ write(chunk, encoding, callback) { callback(); } });
  output.isTTY = true; output.columns = process.stdout.columns;
  const input = createInterface({ input: process.stdin, output, terminal: true });
  try { return await input.question(''); } finally { input.close(); process.stdout.write('\n'); }
}
