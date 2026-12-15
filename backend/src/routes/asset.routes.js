import { Router } from 'express';
import { authenticate, requireRole } from '../middleware/auth.middleware.js';
import { assetControllers } from '../controllers/asset.controller.js';

export function createAssetRoutes({ authService, assetService } = {}) {
  const router = Router();
  const controller = assetControllers(assetService);
  router.use(authenticate(authService));
  router.get('/', controller.list);
  router.get('/code/:assetCode', controller.byCode);
  router.get('/:id', controller.detail);
  router.post('/', requireRole('ADMIN'), controller.create);
  router.patch('/:id', requireRole('ADMIN'), controller.update);
  router.delete('/:id', requireRole('ADMIN'), controller.deactivate);
  return router;
}
