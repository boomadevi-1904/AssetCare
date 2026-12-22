import express from 'express';
import { createTechnicianRoutes } from './routes/technician.routes.js';
import cors from 'cors';
import helmet from 'helmet';
import { createHealthRoutes } from './routes/health.routes.js';
import { errorHandler, notFound } from './middleware/error.middleware.js';
import { createAuthRoutes } from './routes/auth.routes.js';
import { allowedOrigins } from './config/auth.js';
import { createAssetRoutes } from './routes/asset.routes.js';
import { randomUUID } from 'node:crypto';
import { createWorkflowRoutes } from './routes/workflow.routes.js';

export function createApp(readinessOptions, options = {}) {
  const app = express();

  app.disable('x-powered-by');
  app.use((req, res, next) => { req.requestId = randomUUID(); res.set('X-Request-ID', req.requestId); next(); });
  app.use(helmet());
  const origins = allowedOrigins();
  app.use(cors({
    origin: (origin, callback) => callback(null, !origin || origins.has(origin)),
    methods: ['GET', 'POST', 'PATCH', 'DELETE', 'OPTIONS'],
    allowedHeaders: ['Content-Type', 'Authorization'], credentials: false,
  }));
  app.use(express.json({ limit: '32kb' }));
  app.use('/api', createHealthRoutes(readinessOptions));
  app.use('/api/auth', createAuthRoutes(options));
  app.use('/api/assets', createAssetRoutes(options));
  app.use('/api/technicians', createTechnicianRoutes(options));
  app.use('/api', createWorkflowRoutes(options));
  app.use(notFound);
  app.use(errorHandler);

  return app;
}

export default createApp();
