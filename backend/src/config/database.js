import { PrismaClient } from '@prisma/client';
import { PrismaPg } from '@prisma/adapter-pg';
import './env.js';

export function readDatabaseUrl(source = process.env) {
  try {
    const url = new URL(source.DATABASE_URL);
    if (!['postgresql:', 'postgres:'].includes(url.protocol) || !url.username || !url.password || !url.pathname.slice(1)) throw new Error();
    return source.DATABASE_URL;
  } catch {
    throw new Error('Configure a valid DATABASE_URL.');
  }
}

// One module instance and one small connection pool for the entire Node process.
let client;
export function getPrisma() {
  client ??= new PrismaClient({
    adapter: new PrismaPg({
      connectionString: readDatabaseUrl(),
      max: 5,
      connectionTimeoutMillis: 1500,
      idleTimeoutMillis: 10000,
      statement_timeout: 1500,
      query_timeout: 1800,
    }),
    log: [],
    errorFormat: 'minimal',
  });
  return client;
}

export async function disconnectDatabase() {
  if (client) await client.$disconnect();
}
