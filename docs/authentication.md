# Day 3 authentication

ADMIN signs in with email/password. TECHNICIAN uses ADMIN-managed activation,
a device-scoped PIN and a random device secret. There is no public registration,
refresh token, phone-only login or device-ID-only login.

## Existing database compatibility

Migration `20261216000100_technician_onboarding` preserves every user, password
hash and historical relationship. ADMIN becomes ACTIVE; existing technicians
remain PENDING_ACTIVATION with null phone/employee ID. ADMIN must supply a real
phone before issuing a code. Legacy technician password login is rejected.
Existing stateless JWTs lack a session ID and require reauthentication.

Existing administrator access was checked against its stored bcrypt hash and
through the new live API before obsolete local DEV_ADMIN/DEV_TECHNICIAN entries
were removed. Startup and login now require no account values in environment files.
JWT_SECRET and the independent AUTH_PEPPER remain backend-only configuration.
Keep the pepper backed up privately: changing it invalidates device/PIN digests
and outstanding activation challenges; technicians then require new activation.

## Activation and replacement

ADMIN creates a technician with name, explicit international phone, optional
employee ID and optional email. Phone normalization strips presentation separators
and requires E.164 syntax; it does not establish number ownership or SMS delivery.
Phone and optional employee/email identities are unique.

ADMIN reauthenticates through `/api/auth/reauthenticate`. Sensitive actions require
that session's password confirmation within five minutes. This includes profile
edits, activation, reset, unlock, status changes and device revocation.

Issuance generates a random six-digit code for five minutes (configurable),
revokes earlier challenges and displays the code only in that response/dialog.
ADMIN communicates it privately. **This is an admin-issued code, not an SMS OTP.**
The response identifies `ADMIN_HANDOFF`; there is no simulated delivery. A future
SMS transport can replace that handoff without changing the challenge lifecycle.

The database stores HMAC-SHA256 verification digests keyed by AUTH_PEPPER, bound
to challenge ID and purpose. A challenge allows five incorrect attempts. Correct
verification marks it verified and returns a random, single-use onboarding grant,
valid for at most three minutes and never beyond the challenge expiry. The grant
cannot authenticate protected APIs. Retry after losing the grant requires a newly
issued code.

PIN setup checks the grant, locks the user row, revokes previous devices/sessions,
creates one device, consumes the challenge and creates a session in one transaction.
The installation UUID is random, not a hardware identifier. The server returns a
32-byte random device credential once and retains only its keyed digest. The
partial unique index enforces at most one active device per account.

## PIN login and lockouts

PINs are strings of six digits; leading zeros survive. Repeats, sequences and
listed common guesses are rejected. PIN confirmation must match. The server
bcrypt-hashes a keyed PIN digest, cost 12 (minimum runtime cost 10). PINs never
enter local persistent storage. Six digits have low entropy: hashing alone is
insufficient. Login also requires phone, device registration UUID, random device
credential, current active account, ACTIVE onboarding and active device.

The server verifies the device secret before incrementing PIN counters. Someone
who knows only the phone cannot lock that account through the PIN endpoint.
Valid-device PIN failures persist in PostgreSQL across app restarts, lock after
five failures for 15 minutes, and reset after success or ADMIN unlock. HTTP IP
throttling also protects login and verification (10 requests/15 minutes); sensitive
management actions have a separate limit. Deployment behind a proxy needs an
explicit trusted-proxy policy; no broad trust-proxy setting is enabled.

## Sessions, logout and reset

Access JWTs restrict HS256, issuer, audience, type, sub, jti, sid and lifetime;
technician JWTs include did. Every protected request checks the current user,
role, active account, session expiry/revocation and technician device state.
Role changes invalidate mismatched claims. Database session records provide
immediate revocation rather than waiting for JWT expiry.

| Action | Server | Android |
| --- | --- | --- |
| Lock | Session remains valid | Remove protected scope; PIN or enabled biometrics required |
| Logout | Revoke current session | Clear JWT and protected state; preserve registration |
| Deregister | Revoke devices/sessions/challenges; RESET_REQUIRED | Clear registration and session after confirmed revocation |
| Reset PIN | Immediately revoke existing access; issue PIN_RESET challenge | Activate and register again with a new PIN |
| Replacement | Atomically revoke previous registration at successful setup | New secret and biometric enrollment |
| Phone change/deactivate | Revoke devices/sessions/challenges | Next protected request rejected |
| Reactivate | Account enabled only | Previously revoked credentials stay revoked |

If logout cannot contact the server, the app explicitly reports local logout
without confirmed server revocation. Deregistration fails visibly and preserves
local registration for a retry if server revocation cannot be confirmed.

## Biometrics and lifecycle

`local_auth` provides an application-level OS biometric gate. It cannot prove a
biometric to the backend. Enrollment is optional from technician Profile after
successful authentication. A successful OS prompt can unlock only an existing
JWT after `/api/auth/me` succeeds. No JWT is minted, no PIN is stored and no
biometric templates are collected. Logout/expiry requires PIN again.

Technician app pause and registered-technician session restoration lock protected screens. Native camera, permission and
biometric operations use a shared activity guard to avoid unintended auth loops.
Scanner pause stops its controller; returning requires an active scanner screen.
Chrome ADMIN sessions remain memory-only. Technician activation/camera capture
are Android-only; browser native security is not represented as equivalent.

Hardware-specific biometric enrollment changes, prompt cancellation/lockout,
app-switch timing, process death and secure storage must still be tested on the
physical phone. Advanced biometric cryptographic challenge-response is deferred.

## Local operator commands

Fresh database only: `cd backend && npm run admin:bootstrap`. Enter name/email,
then a hidden password and confirmation: at least 12 characters, upper/lowercase,
a digit and symbol, within bcrypt's 72 UTF-8 byte limit. Bootstrap refuses if
any ADMIN exists and serializes initialization with a database advisory lock.
It never writes a password to an env file or prints it.

Controlled recovery: stop the API, protect local database/operator access, run
`npm run admin:recover`, provide the existing ADMIN email, type RECOVER, and enter
a new hidden password twice. It changes only that active ADMIN's hash, revokes
its sessions and writes a security audit event. This is a privileged local
operator tool, not a public API; protect database access accordingly.


## Acceptance hardening

Terminal device/account states have explicit allowlisted 401 codes, distinct from
ordinary session expiry, bad PIN and network failures. Confirmed terminal state
removes JWT/device registration/biometric preference and the protected provider/
Navigator scope, clears decoded image caches, retires the pending-camera owner
marker and cleans only known owned orphan photos. Sensitive secure-store writes
and removals share a queue; stale PIN setup or biometric results cannot recreate
a removed credential or affect a newer session. Failed cleanup blocks sign-in
until retry succeeds. Very old registrations without a saved user UUID never
justify guessing ownership; their old private scopes are reconciled after the
owner is established by server-validated profile or fresh activation.

A technician JWT with absent or mismatched local registration now forces
reactivation rather than bypassing the lock screen. Restored registered technician
sessions always lock before displaying protected content. Biometrics still cannot
mint a JWT, revive logout, or override backend expiry/revocation. Manual local
removal on the PIN screen is explicitly separate from confirmed server-side
deregistration. It requires a confirmation and explains the need for ADMIN remote
revocation and a fresh code. No public registration or authentication bypass was
added.

A locked technician may enter an ADMIN activation/reset code without first
obtaining another normal session. Only successful grant verification permits
set-pin; the backend still consumes that grant once and atomically replaces the
old device/session. The replacement local registration starts without biometric
enrollment, so the prior device preference cannot carry over.


## Current offline and business boundaries

Existing ADMIN credentials/access are preserved. No password recovery from hashes,
account duplication, public registration or fake SMS was introduced. Use the
interactive admin:recover command privately when necessary. New business mutations
recheck the current session/user/device after acquiring the same user row lock used
by reset/revocation. Read endpoints enforce current auth middleware and ownership.
Pending local work is preserved across logout and confirmed device revocation.
See offline-sync.md for the deliberately bounded biometric-only offline policy.

```mermaid
sequenceDiagram
  actor A as ADMIN
  participant F as Flutter
  participant E as Express
  participant P as PostgreSQL
  A->>F: Email and private password
  F->>E: Login over configured API
  E->>P: Load active ADMIN and verify bcrypt
  E->>P: Create revocable session
  E-->>F: Restricted JWT and safe profile
  F->>F: Secure Android token or browser memory
  F->>E: Protected request
  E->>P: Validate current user, role and session
```

```mermaid
sequenceDiagram
  actor A as ADMIN
  actor T as Technician
  participant E as Express
  participant P as PostgreSQL
  A->>E: Create technician and issue code after reauthentication
  E->>P: Expiring keyed challenge and audit
  A-->>T: Private ADMIN handoff (no SMS claim)
  T->>E: Verify code
  E-->>T: Short-lived single-use grant
  T->>E: Grant, chosen PIN and installation registration
  E->>P: Lock user, consume grant, replace device and issue session
  E-->>T: Random device credential and JWT once
  T->>T: Secure device/session storage; never persist PIN
  T->>E: Registered device credential plus PIN on later login
  E->>P: Check active device, bcrypt PIN and lockout counters
```
