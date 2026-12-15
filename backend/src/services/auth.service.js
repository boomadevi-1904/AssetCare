import bcrypt from 'bcrypt';
import jwt from 'jsonwebtoken';
import { randomBytes, randomUUID } from 'node:crypto';
import { readAuthConfig } from '../config/auth.js';
import { getPrisma } from '../config/database.js';
import { ApiError, databaseUnavailable } from '../utils/api-error.js';
import { uuidPattern } from '../utils/validation.js';

export const safeUserSelect = { id: true, name: true, email: true, role: true };
const safeUser = ({ id, name, email, role }) => ({ id, name, email, role });

export function createAuthService({ db, config }) {
  let dummyHash;
  const invalidSession = () => new ApiError(401, 'Invalid or expired session.');
  const findUser = async (args) => {
    try { return await db.user.findUnique(args); } catch { throw databaseUnavailable(); }
  };
  return {
    async login({ email, password }) {
      const user = await findUser({ where: { email }, select: { ...safeUserSelect, passwordHash: true } });
      const fallback = await (dummyHash ??= bcrypt.hash(randomBytes(32).toString('hex'), config.rounds));
      const valid = await bcrypt.compare(password, user?.passwordHash ?? fallback);
      if (!user || !valid || !['ADMIN', 'TECHNICIAN'].includes(user.role)) throw new ApiError(401, 'Invalid email or password.');
      const accessToken = jwt.sign({ role: user.role, type: 'access' }, config.secret, {
        algorithm: 'HS256', issuer: config.issuer, audience: config.audience,
        expiresIn: config.ttl, subject: user.id, jwtid: randomUUID(),
      });
      return { accessToken, user: safeUser(user) };
    },
    async authenticate(token) {
      let claims;
      try {
        const verified = jwt.verify(token, config.secret, {
          algorithms: ['HS256'], issuer: config.issuer, audience: config.audience,
          maxAge: config.ttl, complete: true,
        });
        claims = verified.payload;
        if (verified.header.typ !== 'JWT' || typeof claims !== 'object' || claims.type !== 'access'
            || !uuidPattern.test(claims.sub) || !uuidPattern.test(claims.jti)
            || !Number.isInteger(claims.iat) || !Number.isInteger(claims.exp)
            || claims.iat > Math.floor(Date.now() / 1000) + 5 || claims.exp <= claims.iat
            || claims.exp - claims.iat > config.ttl || !['ADMIN', 'TECHNICIAN'].includes(claims.role)) throw invalidSession();
      } catch { throw invalidSession(); }
      const user = await findUser({ where: { id: claims.sub }, select: safeUserSelect });
      if (!user || !['ADMIN', 'TECHNICIAN'].includes(user.role)) throw invalidSession();
      // Current database role, not a stale role claim, authorizes every request.
      return safeUser(user);
    },
  };
}

let service;
export function getAuthService() {
  service ??= createAuthService({ db: getPrisma(), config: readAuthConfig() });
  return service;
}
