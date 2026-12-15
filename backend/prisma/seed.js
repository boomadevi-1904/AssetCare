import { getPrisma, disconnectDatabase } from '../src/config/database.js';

const samples = [
  { assetCode: 'AST-001', name: 'Office Printer', category: 'Electronics', location: 'Administration Office' },
  { assetCode: 'AST-002', name: 'Dell Laptop', category: 'IT Equipment', location: 'IT Department' },
  { assetCode: 'AST-003', name: 'Air Conditioner', category: 'Electrical Equipment', location: 'Conference Hall' },
];

try {
  const prisma = getPrisma();
  await prisma.$transaction(samples.map((asset) => prisma.asset.upsert({
    where: { assetCode: asset.assetCode }, update: {}, create: asset,
  })));
  const count = await prisma.asset.count({ where: { assetCode: { in: samples.map((a) => a.assetCode) } } });
  if (count !== 3) throw new Error();
  console.log('Seed verified: all three sample assets exist. Existing asset edits were preserved. No users created.');
} catch {
  console.error('Asset seed failed. Check database health and migration status.');
  process.exitCode = 1;
} finally {
  await disconnectDatabase();
}
