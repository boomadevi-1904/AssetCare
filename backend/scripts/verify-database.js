import assert from 'node:assert/strict';
import { getPrisma, disconnectDatabase } from '../src/config/database.js';

try {
  const prisma = getPrisma();
  const database = await prisma.$queryRaw`SELECT current_database() AS name`;
  assert.equal(database[0].name, 'assetcare');
  const assets = await prisma.asset.findMany({
    where: { assetCode: { in: ['AST-001', 'AST-002', 'AST-003'] } },
    select: { assetCode: true, name: true, category: true, location: true },
    orderBy: { assetCode: 'asc' },
  });
  assert.equal(assets.length, 3);
  assert.equal(new Set(assets.map((asset) => asset.assetCode)).size, 3);
  console.log('PASS: connected to assetcare on configured host port; all three unique sample assets exist.');
  console.table(assets);
} catch {
  console.error('Database verification failed. Check connection settings, migrations, and seed.');
  process.exitCode = 1;
} finally {
  await disconnectDatabase();
}
