# AssetCare

AssetCare is a QR-based asset inspection and maintenance application. Technicians
will inspect assets and submit photos and GPS information; administrators will
manage assets and approve or reject reports.

Day 1 provides a Flutter service-status dashboard, Express liveness/readiness APIs,
a migrated PostgreSQL schema with sample assets, and private MinIO storage.
Authentication, asset CRUD, inspection/upload APIs, QR scanning, camera, GPS,
SQLite/offline sync, and FCM are future work.

## Start locally

From the repository root:

```sh
python3 scripts/setup-env.py
python3 scripts/build-minio.py
docker compose config --quiet
docker compose up -d --no-build --pull never --wait postgres minio
cd backend
npm ci
npm run db:generate
npm run db:migrate
npm run db:seed
npm run storage:init
npm run dev
```

The generator preserves existing credentials and API settings. Its actual `.env`
files are ignored; `.env.example` files contain placeholders. Never publish
expanded Compose configuration or credentials.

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
Prisma CLI/Client/pg adapter 7.10.1; PostgreSQL 17.12; MinIO SDK 8.0.7; Docker Compose.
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
project development rules. No commit or push has been made.
