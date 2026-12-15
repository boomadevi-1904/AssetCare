import { getHealth } from '../services/health.service.js';
import { getReadiness } from '../services/readiness.service.js';

export function healthCheck(req, res) {
  res.status(200).json(getHealth());
}

export function readinessCheck(options) {
  return async (req, res) => {
    const result = await getReadiness(options);
    res.status(result.status === 'ready' ? 200 : 503).json(result);
  };
}
