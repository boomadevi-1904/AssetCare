import dotenv from 'dotenv';
import { fileURLToPath } from 'node:url';

// Resolve from this file so loading .env does not depend on the working directory.
dotenv.config({
  path: fileURLToPath(new URL('../../.env', import.meta.url)),
  quiet: true,
});

const port = Number(process.env.PORT ?? 5000);

if (!Number.isInteger(port) || port < 1 || port > 65535) {
  throw new Error('PORT must be an integer between 1 and 65535.');
}

export const env = {
  host: process.env.HOST || '127.0.0.1',
  port,
};
