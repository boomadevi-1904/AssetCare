import { getAssetService } from '../services/asset.service.js';
import { assetBody, assetCode, assetQuery, uuid } from '../utils/validation.js';

export function assetControllers(injected) {
  const service = () => injected ?? getAssetService();
  return {
    list: async (req, res) => res.json(await service().list(req.user.role, assetQuery(req.query, req.user.role))),
    detail: async (req, res) => res.json({ asset: await service().getById(req.user.role, uuid(req.params.id)) }),
    byCode: async (req, res) => res.json({ asset: await service().getByCode(req.user.role, assetCode(req.params.assetCode)) }),
    create: async (req, res) => res.status(201).json({ asset: await service().create(assetBody(req.body)) }),
    update: async (req, res) => res.json({ asset: await service().update(uuid(req.params.id), assetBody(req.body, { patch: true })) }),
    deactivate: async (req, res) => res.json({ asset: await service().deactivate(uuid(req.params.id)) }),
  };
}
