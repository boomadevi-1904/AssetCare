# Local development setup

## Requirements and versions

The inspected environment is macOS ARM64, Flutter 3.50.2 / Dart 3.14.2, Node.js
26.6.0 / npm 11.18.0, Docker Desktop (ARM64 engine 29.4.1), and Compose v5.1.3.
Prisma CLI, Client, and pg adapter are pinned together at 7.10.1. Their Node engine
range is `^20.19 || ^22.12 || >=24.0`; MinIO SDK 8.0.7 accepts Node `^16 || ^18 ||
>=20`. Node 26 satisfies those ranges and was used for the executed checks. No
Node version was changed. Keep matching Prisma packages; do not install the
Prisma 8 release candidate accidentally via an unpinned `latest` command.

Xcode/CocoaPods are incomplete; Android does not need them. This project contains Android and web platform files. Chrome development is supported;
macOS native platform files have not been generated.

## Infrastructure and local secrets

From the repository root:

```sh
python3 scripts/setup-env.py
python3 scripts/build-minio.py
docker compose config --quiet
docker compose up -d --no-build --pull never --wait postgres minio
docker compose ps
```

The source build may take several minutes and consumes disk for the Go toolchain
and build cache. The helper uses a temporary anonymous Docker config for public
inputs, avoiding a stalled desktop credential-helper lookup while preserving your
Docker logins. `docker compose build minio` is also valid when your registry helper
works. The PostgreSQL image was already pulled during phase 2; on a clean machine
run `docker compose pull postgres` before starting with `--pull never`.

Compose project `assetcare` manages only its own containers/network/volumes.
PostgreSQL uses the official digest-pinned `17.12-bookworm` ARM64 image; MinIO uses
local `assetcare-minio:2025-10-15-local1`, built from pinned official source plus a
tracked security mitigation. Both services use `unless-stopped` and health checks.
The MinIO container runs as UID/GID 10001 and drops Linux capabilities.

| Component | Host mapping | Persistent volume |
| --- | --- | --- |
| PostgreSQL | 127.0.0.1:5433 -> 5432 | assetcare_postgres_data |
| MinIO S3 API | 127.0.0.1:9000 -> 9000 | assetcare_minio_data |
| MinIO console | 127.0.0.1:9001 -> 9001 | same MinIO volume |
| Express (host process) | 127.0.0.1:5000 | none |

Existing local PostgreSQL on 5432 and n8n on 5678 are unrelated and must remain
unchanged. MinIO uses a dedicated bridge; an `internal` network prevented Docker
Desktop from publishing its ports, so it is not used. All published ports still
bind only to loopback. The unused network from that initial attempt was removed;
no data volumes were removed.

The root generator creates 256-bit random passwords and a random MinIO access
identifier. It preserves root credentials on repeated runs, preserves existing
backend API settings, and synchronizes the backend connection values. Both actual
`.env` files have mode 600 and are ignored. Do not copy template placeholders into
running services. Do not display `.env` or plain `docker compose config` in shared
output: Compose expands secrets. Use `config --quiet` instead.

Root settings:

| Variable | Meaning |
| --- | --- |
| POSTGRES_DB | `assetcare` |
| POSTGRES_USER | Dedicated local bootstrap user `assetcare_dev` |
| POSTGRES_PASSWORD | Generated development password |
| MINIO_ROOT_USER / MINIO_ROOT_PASSWORD | Generated local storage administrator credentials |
| MINIO_BUCKET | `assetcare-inspections` |

The PostgreSQL image creates POSTGRES_USER as a bootstrap superuser. MinIO's local
SDK account uses the generated root credentials. These are development
conveniences; production must use separate least-privilege application accounts.
See [security.md](security.md) for archived MinIO limitations and audit warnings.

## Backend, Prisma, and private bucket

```sh
cd backend
npm ci
npm run db:validate
npm run db:generate
npm run db:migrate
npm run db:status
npm run db:seed
npm run storage:init
npm run dev
```

`db:migrate` runs `prisma migrate deploy`: it applies checked-in migrations without
resetting the database or creating a shadow database. `db:seed` runs the seed from
Prisma 7's `prisma.config.js`; it upserts three assets by assetCode, preserves edits
to existing assets, and creates no users. Repeated seeding does not duplicate rows.
`storage:init` creates the bucket if missing and removes its bucket policy so
anonymous access is not granted. It is safe to repeat and deliberately enforces
a private bucket, even if someone changed the local policy.

For a future schema change, use a reviewed new migration. `npm run db:migrate:dev
-- --name <change>` is a development authoring command that can request a reset
when drift exists: do not approve a reset. Never edit an already-applied migration,
run `migrate reset`, or drop data as a shortcut. SQL check constraints for positive
attachment size and valid paired coordinates are included in the initial migration.

Backend `.env` settings:

| Variable | Meaning |
| --- | --- |
| HOST / PORT | API binding; defaults 127.0.0.1 and 5000 |
| NODE_ENV | Express environment, development locally |
| DATABASE_URL | Private connection string using 127.0.0.1:5433/assetcare |
| MINIO_ENDPOINT / MINIO_PORT | Hostname without scheme; 127.0.0.1 and 9000 |
| MINIO_USE_SSL | `false` locally; strict true/false parsing |
| MINIO_ACCESS_KEY / MINIO_SECRET_KEY | Synchronized credentials, backend only |
| MINIO_BUCKET | Private bucket name |

The backend runs on the Mac, so it uses loopback rather than Docker service DNS.
CLI connection URL lives in `prisma.config.js`; Prisma's runtime adapter receives
the same URL. One Prisma pool (maximum five connections) is reused across requests.
Config loading resolves `.env` relative to the source file and respects shell
variable precedence. Restart after editing `.env`; nodemon watches JS, not env.
`npm start` runs without nodemon. Ctrl+C closes HTTP and disconnects Prisma.

```sh
curl --fail-with-body http://127.0.0.1:5000/api/health
curl --fail-with-body http://127.0.0.1:5000/api/health/ready
```

Read [api.md](api.md) for 200/503 contracts and timeout behavior. Health is API
liveness only; readiness checks real database access and private-bucket access.

## Flutter and the physical Android phone

Enable USB debugging, connect/unlock the phone, and authorize the Mac. No emulator
is required. From root, in another terminal:

```sh
"$HOME/Library/Android/sdk/platform-tools/adb" devices -l
"$HOME/Library/Android/sdk/platform-tools/adb" -s 10BD3Z0X2H000BZ reverse tcp:5000 tcp:5000
"$HOME/Library/Android/sdk/platform-tools/adb" -s 10BD3Z0X2H000BZ reverse --list
cd mobile
flutter pub get
flutter devices
flutter run -d 10BD3Z0X2H000BZ --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

ADB was not on PATH, so the commands use its full path. Add its directory to your
shell PATH if desired. Reverse forwarding connects the phone's localhost:5000 to
the Mac's localhost:5000 over USB; repeat it after reconnecting the phone if lost.
Use `r` to hot reload, `R` to restart, `d` to detach while leaving the app running,
and `q` to stop a Flutter run. Change a dart-define by relaunching, not hot reload.

API_BASE_URL defaults to the local physical-device URL and may be overridden:

| Runtime | Development value |
| --- | --- |
| USB Android with reverse | http://127.0.0.1:5000 |
| Android emulator, if added later | http://10.0.2.2:5000 |
| Chrome / future native macOS | http://localhost:5000 |

Android INTERNET permission is in the main manifest. Only the debug resource
allows HTTP to those three development hosts. Release cleartext remains disabled;
use an HTTPS API_BASE_URL for future release builds. TLS certificate validation is
never disabled. Flutter contains no PostgreSQL/MinIO credentials.

Build the physical phone's architecture to reduce disk usage:

```sh
flutter build apk --debug --target-platform android-arm64 --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

APK output: `mobile/build/app/outputs/flutter-apk/app-debug.apk` from root.
On the phone, confirm login, the correct role dashboard, assets, QR details, and
Profile/logout. Profile → Development diagnostics preserves the Day 1 service
indicators and Refresh/Retry behavior.
Automated failure checks use mocks rather than stopping unrelated real services.

## Verification commands

In backend:

```sh
npm run check
npm test
npm run test:integration
npm run db:verify
npm run storage:verify
npm audit
```

Unit/API tests inject mocks. The live database integration test checks relations,
uniqueness, FK restrictions, and SQL checks in a transaction that rolls back every
test write. Storage verification creates a unique temporary object, checks bytes,
presigned GET, anonymous denial, mitigation, deletion, and cleanup in finally.

In mobile:

```sh
flutter pub get
dart format lib test tool
flutter analyze
flutter test
dart run tool/verify_api.dart
```

The last command needs the running backend and uses the real Dio service from the
Mac. It is not a physical-phone test. Widget tests use fake services; Dio parser
and timeout tests use an injected HTTP adapter and make no external requests.

## Troubleshooting and preserving data

- Port conflict: inspect `lsof -nP -iTCP:5000 -iTCP:5433 -iTCP:9000 -iTCP:9001 -sTCP:LISTEN`.
  Report the owner before changing ports. Never stop existing services on 5432/5678.
- Docker error: start Docker Desktop, check `docker context show`, then `docker
  compose ps`. An agent sandbox may need socket approval; that is separate from a
  Docker installation fault. Use the source-build helper if a credential helper hangs.
- DB credentials changed in a file: initialization variables do not update roles
  inside an existing volume. Restore matching values or perform a deliberate SQL
  rotation and synchronize backend settings. Never delete the volume to fix login.
- Readiness 503: inspect the individual database/storage fields. Check containers,
  `npm run db:status`, and `npm run storage:init`. A missing/private-policy-invalid
  bucket also causes storage to be unavailable. Liveness can remain 200.
- Phone absent: unlock, check cable/USB mode and debugging authorization, then
  rerun devices and forwarding. An installed APK alone does not verify USB networking.
- APK packaging disk error: the initial multi-architecture debug build ran out of
  space. `flutter clean` removes only this project's generated output; use the
  ARM64 build command above. Do not delete unrelated files or Docker volumes/prune.
- npm audit warnings: see security.md. No `audit fix --force` or breaking upgrade
  was applied. Review advisories before exposing services or adding real data.

`docker compose stop postgres minio` stops only this project's infrastructure;
`docker compose up -d --no-build --pull never --wait postgres minio` starts it again.
Named volumes persist. Never use `down --volumes` or global system prune here.
Historical phase reports remain under docs; [day1-report.md](day1-report.md) records
the final Day 1 state and supersedes their earlier MinIO blocker.


## Day 2: authentication and asset management

Day 1 is committed as a0f4245. No new database migration is needed for Day 2: the
existing User/Asset models already contain the required fields. Existing sample
assets, database contents and MinIO configuration are preserved.

From root, prepare authentication settings before starting the updated backend:

```sh
python3 scripts/setup-auth-env.py
cd backend
npm ci
npm run db:generate
npm run dev:users
npm run dev
```

JWT_SECRET and both local passwords are generated into ignored backend/.env with
owner-only permissions. Open that file privately in your editor to obtain or
configure DEV_ADMIN_EMAIL/DEV_ADMIN_PASSWORD and DEV_TECHNICIAN_EMAIL/
DEV_TECHNICIAN_PASSWORD. The CLI never prints them. Do not copy placeholders
from .env.example as credentials. Provisioning requires development mode and
DEV_USER_PROVISIONING=true, refuses production, and preserves existing passwords.
Change account settings before first provisioning; changing an env password later
does not reset an existing user. See authentication.md for lifecycle details.

| New backend variable | Meaning |
| --- | --- |
| JWT_SECRET | At least 32 random bytes encoded as 64–128 even-count hex characters |
| JWT_ACCESS_TTL_SECONDS | Access lifetime; default 3600, range 60–86400 |
| JWT_ISSUER / JWT_AUDIENCE | Expected token issuer and client audience |
| BCRYPT_ROUNDS | Default 12; accepted runtime range 10–14 |
| CORS_ALLOWED_ORIGINS | Comma-separated exact frontend origins; no wildcard |
| DEV_USER_PROVISIONING | Explicit opt-in to the manual development CLI |
| DEV_ADMIN_NAME/EMAIL/PASSWORD | Local ADMIN provisioning inputs |
| DEV_TECHNICIAN_NAME/EMAIL/PASSWORD | Local TECHNICIAN provisioning inputs |

CORS defaults to localhost:5173 and 127.0.0.1:5173 in development, with full http
scheme. Production has no default browser origins and explicit origins must use
HTTPS. A native request without Origin still requires bearer authentication.

Physical Android remains the primary target:

```sh
"$HOME/Library/Android/sdk/platform-tools/adb" -s 10BD3Z0X2H000BZ reverse tcp:5000 tcp:5000
cd mobile
flutter run -d 10BD3Z0X2H000BZ --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

For Chrome, from mobile/:

```sh
flutter run -d chrome --web-port=5173 --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

Use that fixed frontend port so the explicit CORS allowlist matches. A different
port requires a deliberate allowlist update, not wildcard CORS. Chrome stores the
session in memory only and signs out on reload; Android persists only the token
using secure storage and validates it through /api/auth/me on startup. No browser
LocalStorage/sessionStorage token persistence is used. Android backup is disabled;
no biometric login or permission was added. Release HTTP policy and TLS checks
remain strict.

For compiled local browser testing:

```sh
flutter build web --dart-define=API_BASE_URL=http://127.0.0.1:5000
python3 -m http.server 5173 --bind 127.0.0.1 --directory build/web
```

Open http://localhost:5173. Stop the static server with Ctrl+C after testing. Build
ARM64 APKs as documented above and check disk space first; the phone is optional
for implementation/tests. APK generation does not prove physical secure-storage
restoration, so test that on the phone when reconnected.

Additional backend checks while the local API is running:

```sh
npm run verify:day2
npm run check
npm test
npm run test:integration
npm audit
```

verify:day2 reads account credentials privately, checks both roles and asset
operations, and physically removes only its uniquely identified temporary test
asset. API DELETE itself remains soft deletion. Live integration tests roll back
their isolated users/assets, using a savepoint for the deliberate duplicate-key
failure; the three original sample assets are not cleared.

If login returns 429, wait for the 15-minute development rate-limit window. A 401
requires sign-in; a 403 means the current database role cannot perform that action.
If restoration fails from a network/503 error, use Retry instead of assuming the
password is wrong. If secure session removal fails, retry deletion before sign-in.
Profile links to the preserved Day 1 diagnostics screen. See day2-report.md for
executed results, authentication.md for security decisions, and qr-payload.md for
future scanner integration.
