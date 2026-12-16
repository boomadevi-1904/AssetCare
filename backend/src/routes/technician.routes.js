import { Router } from 'express';
import { rateLimit } from 'express-rate-limit';
import { authenticate, requireRole } from '../middleware/auth.middleware.js';
import { getAuthService } from '../services/auth.service.js';
import { technicianAction } from '../controllers/technician.controller.js';
export function createTechnicianRoutes(options = {}) {
  const router = Router();
  router.use(authenticate(options.authService), requireRole('ADMIN'));
  router.use((req, res, next) => { res.set('Cache-Control', 'no-store'); next(); });
  const recent = async (req, res, next) => { await (options.authService ?? getAuthService()).requireRecent(req.user); next(); };
  const sensitive = rateLimit({ windowMs: 900000, limit: 30, standardHeaders: 'draft-8', legacyHeaders: false, message: { error: 'Too many sensitive actions. Try again later.' } });
  const handle = (action) => technicianAction(action, options);
  router.get('/', handle('list'));
  router.post('/', handle('create'));
  router.get('/:id', handle('get'));
  // Reauthentication on all profile edits avoids missing a phone change in a mixed PATCH.
  router.patch('/:id', recent, handle('update'));
  router.get('/:id/devices', handle('devices'));
  for (const action of ['deactivate', 'reactivate', 'activation-code', 'reset-pin', 'unlock']) router.post(`/:id/${action}`, sensitive, recent, handle(action));
  router.post('/:id/devices/:deviceId/revoke', sensitive, recent, handle('revokeDevice'));
  return router;
}
