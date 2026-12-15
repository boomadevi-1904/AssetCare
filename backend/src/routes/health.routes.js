import { Router } from 'express';
import { healthCheck, readinessCheck } from '../controllers/health.controller.js';

export function createHealthRoutes(options) {
  const router = Router();
  router.get('/health', healthCheck);
  router.get('/health/ready', readinessCheck(options));
  return router;
}
