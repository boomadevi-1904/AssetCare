# Day 2 implementation and verification report

## Outcome and scope

Authentication, backend role authorization, asset management, secure native
sessions, browser memory sessions, role dashboards, profile/logout and dynamic QR
generation are implemented. Day 1 health/readiness, database relationships, three
sample assets and private MinIO storage are preserved. Inspection submission,
camera/scanning, GPS, biometrics, offline synchronization, notifications, public
registration and password recovery remain future work.

Inspection confirmed Day 1 was already committed as `a0f4245` before changes.
Day 2 remains uncommitted on main; nothing was staged, committed or pushed.
Final Git status: 22 tracked files modified and 44 new files (66 paths total).
No new schema migration was necessary: User and Asset already had the needed
fields. The existing initial migration remains applied and up to date. No reset,
drop, volume deletion, infrastructure image change or unrelated service restart
was performed.

## Implemented components and files

The complete changed/new file inventory is [day2-files.txt](day2-files.txt).
Actual ignored backend/.env was also updated; its values are intentionally absent
from the inventory, documentation and logs. Root infrastructure credentials and
Compose configuration were preserved.

```text
AssetCare/
  AGENTS.md, README.md, docker-compose.yml, .gitignore
  backend/
    .env.example, package.json, package-lock.json
    prisma/                    existing schema + initial migration
    scripts/                   provision-users, verify-day2 + Day 1 checks
    src/
      config/                  auth, database, env, storage
      controllers/             auth, asset, health
      middleware/              authentication/roles, errors
      routes/                  auth, asset, health
      services/                auth, asset + readiness/storage/shutdown
      utils/                   validation and safe API errors
      app.js, server.js
    test/                      unit/API and live integration tests
  mobile/
    android/                   debug HTTP policy; backup disabled
    web/                       local Chrome development entry point
    lib/
      core/                    API config, validation, Dio/interceptor, theme
      features/auth/           models, services, provider, login
      features/assets/         models, services, provider, screens, QR widget
      features/dashboard/      role shell + preserved diagnostics
      features/profile/        identity, diagnostics, logout
      shared/widgets/, main.dart
    test/                      mocked network/provider/widget tests
  scripts/                     setup-auth-env.py + preserved infra helpers
  docs/                        API, setup, architecture/ER, auth, QR, security
```

## Dependency and security review

Node 26.6.0 and npm 11.18.0 were retained. Installed dependency engines accept
the environment; actual native bcrypt, Prisma, SDK, API and test execution worked.
Prisma CLI/Client/adapter remain 7.10.1. New exact backend dependencies are bcrypt
6.0.0, jsonwebtoken 9.0.3 and express-rate-limit 8.7.6. Flutter adds
flutter_secure_storage 11.2.0 and qr_flutter 4.1.0; Provider/Dio are retained.

The initial audit reported seven affected dependency nodes: six high and one
moderate. A compatible, scoped @prisma/config override upgraded Effect 3.20.0 to
3.22.1 within its major version and removed that three-node advisory chain.
Existing tests and Prisma/storage checks were rerun after the change. No
audit fix --force or major upgrade/downgrade was applied.

Both final all-dependency and --omit=dev audits report **four findings: three high,
one moderate, zero critical**:

| Dependency path | Kind | Severity |
| --- | --- | --- |
| minio 8.0.7 | Direct production dependency / affected parent | High |
| minio → query-string 7.1.3 | Transitive production dependency / affected parent | High |
| minio → query-string → decode-uri-component 0.2.2 | Transitive decoding parser | High |
| minio → stream-json 1.9.1 | Transitive streaming parser | Moderate |

These counts are affected package nodes, not four independent vulnerabilities.
npm proposes MinIO 7.1.3, a breaking major downgrade; it was not applied. There is
no compatible in-range fix on the retained path. No finding was reported against
the newly installed authentication libraries. The remaining parsers are not the
login/JWT/bcrypt path; they still prevent claiming production readiness.
Prisma's optional peer appears in production resolution too: the original seven
findings were not exclusively development-only. See [security.md](security.md).

Archived MinIO remains a modified pinned-source localhost learning build. Private
policy and the existing unsigned-trailer mitigation are not a comprehensive fix
for archived software. Use sample/test data only. No public storage or file API
was introduced. Production TLS, maintained storage, least-privilege infrastructure
accounts, shared rate limiting and a JWT revocation decision remain deployment work.

## Authentication architecture and permissions

Login validates/normalizes email and compares bcrypt hashes (cost 12). Passwords
are never trimmed and must fit within 72 UTF-8 bytes. Unknown email and wrong
password share a generic 401; dummy comparison and per-IP 10/15-minute limiting
reduce enumeration/brute-force exposure. Only safe user fields leave the service.

JWTs use a generated secret, HS256 only, expiry, issuer/audience, UUID subject/token
ID and access type. Every protected request reloads the database user and current
role; deleted users and expired/invalid tokens receive 401. Database errors remain
sanitized 503s. Flutter controls are supplementary to backend permissions.

| Action | ADMIN | TECHNICIAN |
| --- | --- | --- |
| Own profile | Yes | Yes |
| View active assets / look up code | Yes | Yes |
| View inactive assets or their counts/categories | Yes | No |
| Create/edit/deactivate/reactivate | Yes | 403 |
| Access inactive detail by ID/code | Yes | 404 |

Android persists only the token in secure storage, without biometrics; backup is
disabled. Chrome intentionally keeps tokens in memory and signs out on reload.
Startup verifies saved native sessions with /auth/me. Temporary network failures
offer Retry without treating them as invalid credentials. Dio attaches credentials
only to the configured backend, avoids redirects and handles session 401s centrally.
Generation guards prevent stale responses from changing a newer session.

Logout clears storage/user state and discards the asset provider and protected
Navigator, including immediate relogin as the same user. Failed secure deletion
blocks sign-in until retried. Local logout does not revoke an already-issued
stateless JWT. See [authentication.md](authentication.md) for the flow diagram.

## API and Flutter features

Public: GET /api/health, GET /api/health/ready, POST /api/auth/login.
Authenticated: GET /api/auth/me, GET /api/assets, GET /api/assets/:id,
GET /api/assets/code/:assetCode. ADMIN mutations: POST /api/assets,
PATCH /api/assets/:id and DELETE /api/assets/:id. Full bodies, responses, filters,
pagination, ordering and errors are in [api.md](api.md).

Asset codes are unique/immutable; DELETE soft-deactivates with isActive=false.
Historical relationships and printed QR codes survive. QR payload is
`ASSETCARE:V1:<assetCode>`, for example `ASSETCARE:V1:AST-001`. It contains no
credentials or personal information. The future scanner will parse this version
and use the protected lookup-by-code endpoint. See [qr-payload.md](qr-payload.md).

Flutter screens: green/white login with validation/visibility/loading; ADMIN/TECHNICIAN
Home, Assets and Profile tabs; actual ADMIN counts; searchable/filterable paginated
asset list with refresh/states; detail/QR; ADMIN add/edit/deactivate confirmation/
reactivate and larger QR preview; Profile with version, diagnostics and logout.
Future inspection functionality is explicitly marked unavailable rather than
inventing statistics. Runtime assets and connection statuses come from APIs.

## Executed verification

| Check | Actual result |
| --- | --- |
| Compose config and service status | Valid; PostgreSQL and MinIO healthy |
| Prisma validate / generate / migration status | Passed; 7.10.1; one migration up to date |
| Database verification | assetcare connected; AST-001/002/003 retained |
| Dev provisioning repeated | Both roles exist; hashes/profile timestamps unchanged; cost 12 verified |
| JavaScript syntax | 37 files passed |
| Backend unit/API suite | 16 passed, zero failed |
| Live integration suite | 8 passed including six nested auth/asset cases; all test writes rolled back |
| Live development-account/API script | Both logins/profiles and CRUD/RBAC/filter/pagination/immutable/soft-delete checks passed |
| Temporary API asset | Removed only by its generated ID/code; sample assets untouched |
| Health/readiness | HTTP 200; ready with database/storage connected |
| MinIO live checks | Repeatable private init; upload/download/presigned GET/delete; anonymous denial; mitigation check passed; temporary object removed |
| Flutter pub get / formatting | Executed successfully |
| Flutter analysis | No issues found |
| Flutter suite | 26 passed, zero failed; fake networking used |
| ARM64 Android debug build | Passed; build/app/outputs/flutter-apk/app-debug.apk |
| Flutter web build | Passed; build/web |
| Actual Chrome with final web build | ADMIN login/stats/assets/QR, reload signs out, TECHNICIAN role/profile/logout passed |
| Browser token persistence probe | No JWT found in localStorage/sessionStorage |
| Physical Day 2 Android run | Pending: ADB device list empty; no device launch claimed |

Backend tests cover wrong/unknown credentials, invalid input, missing/invalid/
expired JWTs, claims/algorithm checks, missing users, safe profiles, current roles,
rate limiting/CORS, CRUD, duplicate409, inactive hiding, validation and DB errors.
Flutter tests cover login validation/visibility/loading, restoration/temporary
failure, secure-delete failure, stale sessions, interceptor origin rules, roles,
list/search/filter/pagination/errors/retry, forms, dynamic QR/larger preview,
create/edit/refresh/deactivate/cancel/reactivate and logout/back navigation.

An expanded widget test caught Future-returning setState callbacks in asset detail
edit/refresh/status changes. Those callbacks were fixed and all checks rerun. The
intentional database duplicate test uses a savepoint so the transaction can keep
testing after PostgreSQL aborts that statement. Remaining warnings: pg's concurrent
query deprecation in the preserved schema test, npm lifecycle allow-scripts notices,
and four newer constrained Flutter transitive packages. No broad upgrade was made.

Chrome used an isolated temporary headless profile with password saving disabled;
no existing browser profile was changed. Screenshots in /private/tmp contain only
an empty login form or sample asset/QR, not passwords/tokens. Android's merged
permissions were checked: no biometric, camera or GPS permission was added.
Most recent available disk check: **4.4 GiB**, still tight despite successful builds.

## Infrastructure and processes

| Service | Image/version | Status and mapping |
| --- | --- | --- |
| postgres | Official 17.12-bookworm, existing digest pin | Healthy; 127.0.0.1:5433 → 5432 |
| minio | assetcare-minio:2025-10-15-local1, archived pinned official source | Healthy; 127.0.0.1:9000/9001 |
| backend | Host Node 26.6.0 | Verified on 127.0.0.1:5000; temporary verification server stopped afterward |

Named volumes and localhost bindings were preserved. n8n remained running with
its original start time and zero restarts. Existing local PostgreSQL on 5432 was
not stopped or changed. Only this task's temporary API/static browser servers
were stopped after verification; Docker infrastructure remains available.

## Commands executed and how to run

Checks executed during this phase included git status/log/diff, disk/port/device
inspection, Docker Compose config/ps, npm audit (all and production), npm install
with the compatible override and new pinned libraries, existing tests after that
change, auth-env generation, repeat dev provisioning, Prisma validate/generate/
status, database/storage checks, syntax/unit/integration suites, live verify:day2,
flutter pub get, Dart formatting, analyze/test, ARM64 APK/web builds, ADB lists,
and isolated Chrome/CDP checks. No force audit fix, database reset or Git mutation
was used. Audit exits nonzero because the four findings remain.

From the repository root:

```sh
docker compose up -d --no-build --pull never --wait postgres minio
python3 scripts/setup-auth-env.py
cd backend
npm ci
npm run db:generate
npm run dev:users
npm run dev
```

Open backend/.env privately in your editor to obtain/configure DEV_ADMIN_* and
DEV_TECHNICIAN_* credentials. They were generated locally and not printed. The
manual CLI requires development mode plus DEV_USER_PROVISIONING=true; it does
not run with server startup, reset existing passwords, or modify unrelated users.
Changing an env password later does not reset the database password.

In another terminal from root, with the phone reconnected/authorized:

```sh
"$HOME/Library/Android/sdk/platform-tools/adb" devices -l
"$HOME/Library/Android/sdk/platform-tools/adb" -s 10BD3Z0X2H000BZ reverse tcp:5000 tcp:5000
cd mobile
flutter pub get
flutter run -d 10BD3Z0X2H000BZ --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

ADB reverse sends phone-local port 5000 through USB to the host-local API. Repeat
after reconnection. Use d to detach or q to stop Flutter. Without a phone:

```sh
cd mobile
flutter run -d chrome --web-port=5173 --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

Keep port 5173 to match the explicit development CORS origins. Browser reload
intentionally signs out. Do not place passwords/JWTs in command arguments.

Reproduce automated checks:

```sh
cd backend
npm run check
npm test
npm run test:integration
npm run db:validate
npm run db:status
npm run db:verify
npm run storage:verify
npm run verify:day2
npm audit
npm audit --omit=dev
```

verify:day2 requires the running API; the other live checks need Docker services.
From mobile/: dart format lib test tool; flutter analyze; flutter test. Build with
the ARM64 command in [setup.md](setup.md); check disk first. Do not delete
unrelated files, volumes or Docker caches to free space.

## Manual checklist and remaining work

1. Sign in as ADMIN, verify actual counts, search/category/status filters, load-more
   when enough assets exist, and pull-to-refresh.
2. Add a clearly labeled test asset, edit it, open the larger QR, cancel/confirm
   deactivation, and reactivate it. Verify the code and QR stay unchanged.
3. Log out and sign in as TECHNICIAN. Verify active-only lists/details and absence
   of mutation controls. Backend automated tests separately enforce the permission.
4. Open Profile → Development diagnostics and refresh actual connection statuses.
5. On Android, close/reopen to verify native token restoration, then log out and
   check Back cannot return to protected screens. This physical check is pending.
6. Check friendly wrong-password/network errors and expired-session reauthentication.
   Use isolated tests for outages rather than stopping shared/unrelated services.
7. Review changes and the unresolved storage advisories before approving a commit.

Source implementation and automated/live browser checks are complete. Pending:
physical-device visual/native-keystore verification and user approval to commit.
Unresolved storage advisories and archived MinIO are deployment limitations.
Final secret review checked all 134 Git-eligible files against actual local secret
values; APK contents and the built web tree were checked too, with no matches.
This supplements manual review rather than proving every possible secret absent.
Both actual env files remain ignored with mode 600; git diff --check passed.

Recommended commit: `feat: implement authentication and asset management`.
Review using git status --short, git diff --stat and git diff; new files also need
review because git diff alone omits untracked contents. Git eligibility/secret
checks cover actual env values, ignored signing/Firebase/private keys, source,
lockfiles, schema/migrations and final web/APK artifacts. No credential values
belong in the commit. See the file inventory for all changed/new paths.

## What you learned and Day 3 plan

Authentication proves identity; authorization enforces permissions at the API.
bcrypt stores a salted one-way password hash; a JWT carries a short-lived signed
identity, not an encrypted password. Provider owns UI/session state, Dio interceptors
add scoped credentials, and secure storage retains only a native token. CRUD
uses one shared database service; soft deletion preserves history. A QR code is
a stable identifier that still needs an authorized backend lookup.

Day 3 can add QR parsing/scanning with camera permissions and explicit failure
states, lookup by immutable code, and the first authorized inspection capture
flow. Design validation, ownership, private photo handling and permission tests
before implementing uploads. GPS, offline queue/idempotency and FCM should be
introduced in separately tested increments. Review remaining storage security
limitations before any real photos or broader deployment.
