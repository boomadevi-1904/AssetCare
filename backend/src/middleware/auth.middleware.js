import { ApiError } from '../utils/api-error.js';
import { getAuthService } from '../services/auth.service.js';

export function authenticate(service) {
  return async (req, res, next) => {
    const header = req.get('Authorization');
    const match = typeof header === 'string' && header.length <= 4096 && /^Bearer ([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)$/i.exec(header);
    if (!match) throw new ApiError(401, 'Authentication required.');
    req.user = await (service ?? getAuthService()).authenticate(match[1]);
    res.set('Cache-Control', 'no-store');
    next();
  };
}

export function requireRole(...roles) {
  return (req, res, next) => {
    if (!req.user) throw new ApiError(401, 'Authentication required.');
    if (!roles.includes(req.user.role)) throw new ApiError(403, 'Insufficient permissions.');
    next();
  };
}
