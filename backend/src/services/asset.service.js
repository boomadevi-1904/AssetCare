import { getPrisma } from '../config/database.js';
import { ApiError, databaseUnavailable } from '../utils/api-error.js';

export function createAssetService(db) {
  const safe = async (operation) => {
    try { return await operation(); } catch (error) {
      if (error instanceof ApiError) throw error;
      if (error.code === 'P2002') throw new ApiError(409, 'Asset code already exists.');
      if (error.code === 'P2025') throw new ApiError(404, 'Asset not found.');
      throw databaseUnavailable();
    }
  };
  const visible = (role) => role === 'ADMIN' ? {} : { isActive: true };
  const find = (role, identity) => safe(async () => {
    const asset = await db.asset.findFirst({ where: { ...identity, ...visible(role) } });
    if (!asset) throw new ApiError(404, 'Asset not found.');
    return asset;
  });
  return {
    list(role, query) {
      return safe(async () => {
        if (role !== 'ADMIN' && query.status !== 'active') throw new ApiError(403, 'Insufficient permissions.');
        const where = { ...visible(role) };
        if (role === 'ADMIN' && query.status !== 'all') where.isActive = query.status === 'active';
        if (query.category) where.category = { equals: query.category, mode: 'insensitive' };
        if (query.search) where.OR = ['assetCode', 'name', 'category', 'location'].map((field) => ({ [field]: { contains: query.search, mode: 'insensitive' } }));
        const [data, total, categories, groups] = await Promise.all([
          db.asset.findMany({ where, skip: (query.page - 1) * query.pageSize, take: query.pageSize, orderBy: [{ assetCode: 'asc' }, { id: 'asc' }] }),
          db.asset.count({ where }),
          db.asset.findMany({ where: visible(role), select: { category: true }, distinct: ['category'], orderBy: { category: 'asc' } }),
          role === 'ADMIN' ? db.asset.groupBy({ by: ['isActive'], _count: { _all: true } }) : [],
        ]);
        const active = groups.find((group) => group.isActive)?._count._all ?? 0;
        const inactive = groups.find((group) => !group.isActive)?._count._all ?? 0;
        return {
          data, pagination: { page: query.page, pageSize: query.pageSize, total, totalPages: Math.ceil(total / query.pageSize), hasNextPage: query.page * query.pageSize < total },
          filters: { categories: categories.map((item) => item.category) },
          summary: role === 'ADMIN' ? { totalAssets: active + inactive, activeAssets: active, inactiveAssets: inactive } : null,
        };
      });
    },
    getById: (role, id) => find(role, { id }),
    getByCode: (role, assetCode) => find(role, { assetCode }),
    create: (data) => safe(() => db.asset.create({ data })),
    update: (id, data) => safe(() => db.asset.update({ where: { id }, data })),
    deactivate: (id) => safe(() => db.asset.update({ where: { id }, data: { isActive: false } })),
  };
}

let service;
export function getAssetService() { service ??= createAssetService(getPrisma()); return service; }
