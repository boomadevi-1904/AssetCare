import { Router } from 'express';
import { rateLimit } from 'express-rate-limit';
import { login, profile } from '../controllers/auth.controller.js';
import { authenticate } from '../middleware/auth.middleware.js';

export function createAuthRoutes({ authService, loginLimit = 10 } = {}) {
  const router = Router();
  const limiter = rateLimit({
    windowMs: 15 * 60 * 1000, limit: loginLimit,
    standardHeaders: 'draft-8', legacyHeaders: false,
    message: { error: 'Too many login attempts. Please try again later.' },
  });
  router.post('/login', limiter, login(authService));
  router.get('/me', authenticate(authService), profile);
  return router;
}
