import { Router } from 'express';
import { rateLimit } from 'express-rate-limit';
import { authenticate, requireRole } from '../middleware/auth.middleware.js';
import { parsePhotos } from '../middleware/photos.middleware.js';
import { workflowControllers } from '../controllers/workflow.controller.js';

export function createWorkflowRoutes(options = {}) {
  const router = Router(), c = workflowControllers(options);
  router.use(authenticate(options.authService));
  const limiter = rateLimit({ windowMs: 60000, limit: 30, standardHeaders: 'draft-8', legacyHeaders: false, message: { error: 'Too many requests. Try again shortly.' } });
  router.post('/inspections', requireRole('TECHNICIAN'), limiter, parsePhotos, c.submit);
  router.get('/inspections', c.inspections);
  router.get('/inspections/client/:clientId', c.client);
  router.get('/inspections/:id', c.inspection);
  router.get('/inspections/:id/attachments/:attachmentId', c.attachment);
  router.post('/inspections/:id/approve', requireRole('ADMIN'), c.review('APPROVED'));
  router.post('/inspections/:id/reject', requireRole('ADMIN'), c.review('REJECTED'));
  router.get('/maintenance', c.maintenance);
  router.post('/maintenance', requireRole('ADMIN'), c.createMaintenance);
  router.get('/maintenance/:id', c.maintenanceDetail);
  router.patch('/maintenance/:id', requireRole('ADMIN'), c.updateMaintenance);
  router.post('/maintenance/:id/start', requireRole('TECHNICIAN'), c.transition('start'));
  router.post('/maintenance/:id/complete', requireRole('TECHNICIAN'), c.transition('complete'));
  router.post('/maintenance/:id/cancel', requireRole('ADMIN'), c.transition('cancel'));
  router.get('/notifications', c.notifications);
  router.get('/notifications/unread-count', c.unread);
  router.patch('/notifications/:id/read', c.read);
  router.post('/notifications/read-all', c.readAll);
  router.post('/devices/push-token', limiter, c.push());
  router.delete('/devices/push-token', c.push(true));
  router.get('/dashboard', c.dashboard);
  return router;
}
