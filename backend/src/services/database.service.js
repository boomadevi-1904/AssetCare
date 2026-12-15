import { getPrisma } from '../config/database.js';

export async function checkDatabase(client = getPrisma()) {
  try {
    await client.$queryRaw`SELECT 1`;
    return true;
  } catch {
    throw new Error('Database is unavailable.');
  }
}
