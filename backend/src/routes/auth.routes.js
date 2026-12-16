import { Router } from 'express';
import { rateLimit } from 'express-rate-limit';
import { login, profile } from '../controllers/auth.controller.js';
import { getAuthService } from '../services/auth.service.js';
import { getTechnicianAuthService } from '../services/technician-auth.service.js';
import { bodyFields, password } from '../utils/validation.js';
import { requireRole } from '../middleware/auth.middleware.js';
import { authenticate } from '../middleware/auth.middleware.js';

export function createAuthRoutes({ authService, loginLimit = 10, technicianAuthService } = {}) {
  const router = Router();
  const limiter = rateLimit({
    windowMs: 15 * 60 * 1000, limit: loginLimit,
    standardHeaders: 'draft-8', legacyHeaders: false,
    message: { error: 'Too many login attempts. Please try again later.' },
  });
  router.post('/login', limiter, login(authService));
  router.get('/me', authenticate(authService), profile);
  const service = () => authService ?? getAuthService();
  const technician = () => technicianAuthService ?? getTechnicianAuthService();
  router.post('/logout', authenticate(authService), async (req, res) => { await service().logout(req.user); res.json({ loggedOut: true }); });
  router.post('/reauthenticate', limiter, authenticate(authService), requireRole('ADMIN'), async (req, res) => {
    bodyFields(req.body, ['password']); res.json(await service().reauthenticate(req.user, password(req.body.password)));
  });
  for (const [path, method, fields] of [
    ['verify-activation', 'verify', ['phoneNumber', 'code']],
    ['set-pin', 'setPin', ['onboardingCredential', 'pin', 'confirmation', 'deviceIdentifier', 'deviceName', 'platform']],
    ['pin-login', 'pinLogin', ['phoneNumber', 'deviceId', 'deviceCredential', 'pin']],
  ]) router.post(`/technician/${path}`, limiter, async (req, res) => {
    bodyFields(req.body, fields); res.set('Cache-Control', 'no-store'); res.json(await technician()[method](req.body));
  });
  router.post('/technician/logout', authenticate(authService), requireRole('TECHNICIAN'), async (req, res) => { await service().logout(req.user); res.json({ loggedOut: true }); });
  router.post('/technician/deregister', authenticate(authService), requireRole('TECHNICIAN'), async (req, res) => { res.json(await technician().deregister(req.user)); });
  return router;
}
