# AssetCare

AssetCare is a QR-based asset inspection and maintenance application. Technicians
will inspect assets and submit photos and GPS information; administrators will
manage assets and approve or reject reports.

Day 3 adds ADMIN-managed technicians, device-scoped PIN authentication, revocable sessions, optional local biometric unlock and inspection preparation. Day 2 added email/password login, signed access tokens, backend role permissions,
asset management with soft deletion, and dynamic asset QR display. The Flutter app
now has role-based Home/Assets/Profile tabs and retains Day 1 diagnostics under
Profile. Inspection submission/upload, offline sync and FCM remain future work. Read the [Day 3 report](docs/day3-report.md) for verification and unfinished details. Day 1 baseline commit: a0f4245.

## Start locally

From the repository root:

```sh
python3 scripts/setup-env.py
python3 scripts/setup-auth-env.py
python3 scripts/build-minio.py
docker compose config --quiet
docker compose up -d --no-build --pull never --wait postgres minio
cd backend
npm ci
npm run db:generate
npm run db:migrate
npm run db:seed
npm run storage:init
# Fresh database only; skip when an ADMIN exists:
npm run admin:bootstrap
npm run dev
```

The generators preserve infrastructure secrets. Accounts are stored in PostgreSQL;
no ADMIN or TECHNICIAN credentials are required in `.env`. Existing ADMIN login
is preserved. ADMIN creates technicians in the Flutter app; technicians activate
with an admin-issued code, choose a PIN and register one Android device.
See [Day 3 authentication](docs/authentication.md) and [native features](docs/native-features.md).

In a second terminal, from the repository root:

```sh
"$HOME/Library/Android/sdk/platform-tools/adb" -s 10BD3Z0X2H000BZ reverse tcp:5000 tcp:5000
cd mobile
flutter pub get
flutter run -d 10BD3Z0X2H000BZ --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

## Local services

| Service | Address | Purpose |
| --- | --- | --- |
| Express | 127.0.0.1:5000 | Mobile API |
| PostgreSQL | 127.0.0.1:5433 | Database `assetcare` |
| MinIO API | 127.0.0.1:9000 | Private object storage |
| MinIO console | 127.0.0.1:9001 | Local browser interface |

Existing local PostgreSQL on 5432 and n8n on 5678 are preserved. PostgreSQL and
MinIO have health checks, restart policies, and named volumes. The private bucket
is `assetcare-inspections`.

**MinIO is for localhost learning with test data only.** Its community repository
is archived. The image is built from checksummed official source with a tracked
mitigation for unsigned-trailer authentication bypasses; it is not a maintained or
production-hardened storage system. See [security limitations](docs/security.md).

## Technology

Flutter 3.50.2 / Dart 3.14.2; Provider; Dio; Node.js 26.6.0 / npm 11.18.0; Express;
Prisma CLI/Client/pg adapter 7.10.1; PostgreSQL 17.12; MinIO SDK 8.0.7; bcrypt 6.0.0;
jsonwebtoken 9.0.3; express-rate-limit 8.7.6; flutter_secure_storage 11.2.0;
qr_flutter 4.1.0; Docker Compose.
All authored backend code is JavaScript ES modules. Prisma 7's supported
`prisma-client-js` generator keeps the client usable by this JavaScript project;
CLI connection settings live in `prisma.config.js`.

## APIs and checks

```sh
curl --fail-with-body http://127.0.0.1:5000/api/health
curl --fail-with-body http://127.0.0.1:5000/api/health/ready
```

Liveness always returns `{"status":"ok","service":"AssetCare API"}` while the API
is running. Readiness returns 200 only when database and private storage checks
succeed, otherwise 503 with individual `connected`, `unavailable`, or `timeout`
statuses. Flutter shows these actual results and supports refresh and retry.

```sh
cd backend
npm run check
npm test
npm run test:integration
npm run db:verify
npm run storage:verify
npm audit
```

In `mobile/`: `dart format lib test tool`, `flutter analyze`, and `flutter test`.
`dart run tool/verify_api.dart` exercises the real Dio service from the Mac while
the API is running. Unit/widget tests mock network calls; live checks are separate.

## Repository and learning guides

```text
backend/        Express application, Prisma schema/migrations/seed, scripts/tests
mobile/         Flutter app, dashboard, HTTP service, Provider state, tests
infra/minio/    Pinned Dockerfile, request mitigation, compiled health check
scripts/        Safe local environment and source-build helpers
docs/           Architecture, database, API, setup, security, Day 1 report
docker-compose.yml
```

Read [setup](docs/setup.md), [architecture](docs/architecture.md),
[database design](docs/database.md), [API contract](docs/api.md), and the
[Day 1 verification report](docs/day1-report.md). Follow [AGENTS.md](AGENTS.md) for
project development rules. Day 1 is committed; Day 3 changes remain uncommitted and will not be pushed without approval.


## Day 2 authentication and assets

ADMIN can create, update, deactivate/reactivate, and view all assets. TECHNICIAN
can browse active assets only. Both can view their own profile. Backend middleware
always enforces permissions; Flutter controls are only a convenience. Asset codes
are immutable so printed QR labels stay valid. DELETE sets isActive=false.

Read [authentication](docs/authentication.md), [API formats](docs/api.md),
[QR contract](docs/qr-payload.md), and [Day 2 report](docs/day2-report.md).
The compatible Effect override reduced npm audit to 4 findings (3 high, 1 moderate),
all in the MinIO SDK dependency path; see the updated security review.

For local Chrome development, use a fixed allowed origin:

```sh
cd mobile
flutter run -d chrome --web-port=5173 --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

Chrome sessions are memory-only and end on reload. Android uses secure token
storage and validates restored sessions through /api/auth/me. To verify backend
login and asset permissions safely: `cd backend` then `npm run verify:day3` while
the API runs. The verifier prompts privately; no passwords or JWTs are printed.
