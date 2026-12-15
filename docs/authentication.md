# Authentication and session design

Authentication establishes who a user is. Authorization decides what that user
may do. Hiding an Edit button is useful UI, but the backend independently enforces
every permission.

## Request and session flow

```mermaid
sequenceDiagram
  participant UI as Flutter login
  participant State as AuthProvider
  participant API as Express
  participant DB as PostgreSQL
  participant Store as TokenStore
  UI->>State: Email and password (transient)
  State->>API: POST /api/auth/login
  API->>DB: Find normalized email
  API->>API: bcrypt compare; sign access JWT
  API-->>State: accessToken + safe user
  State->>Store: Store token only
  State-->>UI: Role-based dashboard
  UI->>API: Bearer token on asset requests
  API->>API: Verify signature, algorithm and claims
  API->>DB: Load current user/role
  API-->>UI: Authorized data or 401/403
```

Email is trimmed and lowercased; common ASCII email addresses are validated.
Passwords are not trimmed. They must be nonempty for login and fit within
**72 UTF-8 bytes**, not 72 characters. Development provisioning requires at least
12 characters. bcrypt uses random salts and work factor 12 by default; configured
production/runtime bounds are 10–14. Isolated tests use a lower cost only for
temporary test accounts. Neither database rows nor API responses store plaintext
passwords. The private development env file is an explicit local credential source.

Unknown email and incorrect password return the same 401 message. A cached dummy
hash ensures unknown users also perform a bcrypt comparison. Login is limited to
10 attempts per IP per 15 minutes, counting successes and failures. The in-memory
limiter is for this single-process MVP; restarts clear counters. A production
multi-process deployment needs a reviewed shared limiter and trusted-proxy policy.

## JWT rules

JWT_SECRET is generated from 32 random bytes and stored as hex in the ignored
backend env file. Tokens use HS256 only, an explicit issuer/audience, UUID subject
and token ID, role, access-token type, issued-at, and expiry. Expiry defaults to
3600 seconds and is configurable from 60 to 86400 seconds. Verification requires
these claims and checks lifetime, signature, algorithm, issuer, audience, and time.
No refresh tokens, registration, or client-selected roles exist.

The middleware loads the subject from PostgreSQL on every authenticated request.
The current database role authorizes operations; a stale ADMIN claim cannot grant
permissions after a role change. Missing/deleted users and invalid/expired tokens
return 401. Database outages return 503 rather than pretending credentials are
invalid. Safe user DTOs contain only id/name/email/role; passwordHash is excluded.

JWTs are signed bearer credentials, not encrypted data. Do not put secrets in their
payload or log them. The app uses HTTPS outside the documented localhost debug
environment. Authentication responses use Cache-Control: no-store.

## Flutter ownership and storage

AuthProvider owns session restoration, sign-in/out state, safe user information,
and the in-memory access token. It never persists passwords. Android uses
flutter_secure_storage's standard non-biometric storage; application backup is
disabled. The plugin's web LocalStorage implementation is deliberately not used:
Chrome uses MemoryTokenStore and requires a new login after full reload/tab close.
This avoids persistent browser token storage but does not eliminate XSS risks.

On native startup, a saved token must pass GET /api/auth/me before a dashboard is
shown. A network/503 failure keeps the saved token and offers Retry or Sign out.
Only a confirmed 401 invalidates the session. If secure storage cannot be cleared,
protected state is removed and the app blocks further sign-in until deletion is
retried successfully; it never silently reports a successful secure deletion.

Dio's interceptor attaches the token only to the configured backend origin/path,
skips login, removes authorization from external requests, and disables automatic
redirect following. It handles authenticated 401s centrally. Session generation
numbers prevent an old request's 401 from signing out a new session. Network/503
and forbidden 403 responses do not incorrectly erase a valid token. A local expiry
timer is a UX hint; backend verification remains authoritative.

Logout clears the stored token and user, disposes the session's AssetsProvider,
and replaces the Navigator. Search state, asset caches and protected detail/form
routes cannot be reached with Back, including rapid logout/relogin of the same
user. Storage writes/deletes are serialized to prevent a delayed login from
recreating a logged-out session.

Local logout **does not revoke an already-issued stateless JWT**. A copied token
remains valid until expiry unless its user is removed or the signing secret is
changed. Password reset, token revocation, MFA and refresh tokens are not Day 2
features.

## Safe development account provisioning

From the repository root:

```sh
python3 scripts/setup-auth-env.py
cd backend
npm run dev:users
```

The generator adds strong random local passwords and JWT settings to backend/.env,
preserves existing values, and keeps mode 600. Open that ignored file privately
in your editor to obtain DEV_ADMIN_EMAIL/DEV_ADMIN_PASSWORD and the corresponding
DEV_TECHNICIAN values. No password/token is printed or embedded in Flutter/docs.
Templates contain placeholders; do not copy them as working credentials.

Provisioning requires NODE_ENV=development and DEV_USER_PROVISIONING=true. The
server never runs it automatically, and production mode refuses it. Only the two
configured missing email accounts are created with their fixed ADMIN/TECHNICIAN
roles. Existing profiles/passwords are untouched; conflicting existing roles
cause a refusal. Sample assets and unrelated users are preserved. Changing an env
password afterward does not reset an existing database password—keep the original
local values or plan an explicit future password-reset operation.

Authentication APIs accept no role field and there is no public registration
endpoint. Never commit env files or paste local credentials/JWTs into chat, shell
history, screenshots, issues or reports. Use npm run verify:day2 for credential-safe
live checks rather than putting passwords in curl arguments.

## Library references

The implementation follows the libraries' documented limits and verification
options: [bcrypt password-byte limits](https://github.com/kelektiv/node.bcrypt.js#security-issues-and-concerns),
[jsonwebtoken verification options](https://github.com/auth0/node-jsonwebtoken#jwtverifytoken-secretorpublickey-options-callback),
and [flutter_secure_storage platform guidance](https://pub.dev/packages/flutter_secure_storage).
The browser deliberately uses the separate in-memory abstraction described above.
