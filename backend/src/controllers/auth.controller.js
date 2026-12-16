import { loginBody } from '../utils/validation.js';
import { getAuthService } from '../services/auth.service.js';

export function login(service) {
  return async (req, res) => {
    res.set('Cache-Control', 'no-store');
    const result = await (service ?? getAuthService()).login(loginBody(req.body));
    res.json(result);
  };
}

export function profile(req, res) { const { sessionId, ...user } = req.user; res.json({ user }); }
