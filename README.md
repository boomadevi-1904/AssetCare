# AssetCare

AssetCare is a green-and-white Flutter application for learning asset inspection.
Version **0.3.0+3** adds an explicit standalone Android demo while preserving the
existing full-stack application and backend.

## Standalone Android demo

Build with `--dart-define=APP_MODE=demo`. The installed demo uses SQLite and private
photo storage. It needs no backend, PostgreSQL, MinIO, Docker, Firebase, internet,
USB or connection to the development Mac. Its package ID is
`com.assetcare.assetcare.demo`, separate from the original application.

**Demo administrator:** `admin@assetcare.demo` / `DemoAdmin@123`. Create technicians
inside the app, generate a local activation code and choose a six-digit PIN;
there is no pre-provisioned technician or default PIN.

Admin/technician onboarding, assets/QR, photo inspections, optional actual GPS,
local approval/rejection, dashboards, history and persistent in-app notifications
reuse the existing screens. A Demo Mode banner identifies local data. Server-only
actions are hidden. Real camera/GPS/scanner/biometrics require phone acceptance.

```sh
cd mobile
flutter test --concurrency=1
flutter test --concurrency=1 --dart-define=APP_MODE=demo test/demo_startup_test.dart
df -h .
flutter build apk --debug --target-platform android-arm64 --dart-define=APP_MODE=demo
python3 tool/package_apk.py --mode demo
```

**Delivery is currently blocked by host sandbox restrictions:** analysis/format
are clean and local automated headless checks pass, but Gradle cannot create its
normal file-lock socket. No new APK exists. Shell access to GitHub also fails DNS.
Do not use an older full-stack APK as the demo deliverable.

After a successful build, the APK will be
`mobile/build/app/outputs/flutter-apk/app-debug.apk`. Open its folder with:

```sh
open /Users/grootan/Documents/Flutter/AssetCare/mobile/build/app/outputs/flutter-apk
```

See [demo credentials, architecture, transfer/install instructions and manual phone
checklist](docs/demo-mode.md), [actual results](docs/final-project-report.md) and
[resumable checkpoint](docs/implementation-checkpoint.md). Physical Vivo testing
is pending and does not require a connected phone during development.

## Preserved full-stack mode

Omit APP_MODE (or set `APP_MODE=fullstack`) for the existing Express/PostgreSQL/MinIO
application, with optional Firebase and foreground synchronization. Its application
ID and data remain unchanged. Original infrastructure recovery, production release
signing and Firebase delivery are outside this demo task. The historical full-stack
report is [preserved here](docs/checkpoints/fullstack-report-pre-demo-2026-12-22.md).
The following sections describe that retained full-stack setup.

## Features

- ADMIN password login, revocable sessions, asset CRUD/search/filter/QR and
  soft deactivation; administrator-managed technician lifecycle.
- Expiring single-use activation codes, device-scoped six-digit PINs, persisted
  attempts/lockouts, reset/revocation and optional biometric session unlock.
- Strict QR scanning, on-demand camera and real foreground GPS; complete inspection
  form/review, incomplete drafts, private evidence and immutable submission IDs.
- Authorized inspection history, ADMIN approval/rejection, filters and pagination;
  lightweight assigned maintenance with enforced state transitions.
- Android owner-scoped SQLite/private files, durable offline queue, foreground
  synchronization, lost-response reconciliation, retry/backoff and restart recovery.
- Transactional in-app notifications/outbox, optional real Firebase adapters,
  role-scoped aggregated dashboard charts, profile/settings and diagnostics.
- Unit/API, SQL integration/concurrency, SQLite/filesystem and mocked Flutter UI
  tests; GitHub Actions definitions for backend, Flutter/web and Android artifacts.

## Stack and architecture

Flutter 3.50.2 / Dart 3.14.2, Material 3 (this SDK's material_ui imports), Provider,
Dio, flutter_secure_storage, mobile_scanner, image_picker, geolocator,
permission_handler, local_auth, qr_flutter, sqflite, connectivity_plus and optional
FlutterFire/local notifications. Node.js 26.6.0 ES modules, Express, bcrypt, JWT,
Prisma CLI/client/pg adapter 7.10.1, PostgreSQL, MinIO SDK, Multer, Sharp and optional
Firebase Admin SDK. Existing architecture and migrations are preserved.

```mermaid
flowchart LR
  A[Android Flutter with private SQLite/files] --> E[Authenticated Express API]
  C[Chrome online development client] --> E
  E --> P[PostgreSQL business data and outbox]
  E --> M[Private localhost MinIO photos]
  P --> W[Delivery and cleanup worker]
  W --> F[Optional Firebase generic reminders]
```

```text
.github/workflows/  Backend, Flutter and Android CI definitions
backend/            Prisma schema/migrations, routes/controllers/services/jobs/tests
mobile/             One role-based Flutter app, Android resources, tests and tooling
infra/minio/        Existing pinned archived source build and tracked mitigation
scripts/            Safe settings/source helpers and isolated SQL verification
docs/               Architecture, contracts, workflows, security and actual reports
docker-compose.yml Existing private local PostgreSQL and MinIO
docker-compose.api.yml Optional API container overlay
```

## Local setup

Read [setup](docs/setup.md), [security](docs/security.md) and current blockers first.
Do not reset PostgreSQL, remove volumes, modify unrelated services, or print env
values. Existing PostgreSQL 5432 and n8n 5678 are unrelated and must be preserved.

```sh
python3 scripts/setup-env.py
python3 scripts/setup-auth-env.py
docker compose config --quiet
docker compose ps
# After infrastructure health is verified; source build only when needed:
# python3 scripts/build-minio.py
# docker compose up -d --no-build --pull never --wait postgres minio
cd backend
npm ci
npm run db:generate
npm run db:validate
npm run db:migrate
npm run db:status
npm run db:seed
npm run storage:init
npm run dev
```

API is 127.0.0.1:5000, Docker PostgreSQL 127.0.0.1:5433, MinIO 127.0.0.1:9000/9001.
Root and backend actual .env files stay ignored; templates contain placeholders.
Only on a fresh database without an ADMIN run `npm run admin:bootstrap` privately.
Existing ADMIN email: admin@assetcare.local. Preserve its access; if recovery is
needed, run `cd backend` then `npm run admin:recover` and enter passwords privately.
No credentials belong in chat or .env. ADMIN creates technicians, issues an
activation code after password reauthentication and privately hands it to the
technician; Android activation chooses a PIN and registers one device. No SMS or
public registration is simulated. [Authentication guide](docs/authentication.md).

## Run Flutter

```sh
"$HOME/Library/Android/sdk/platform-tools/adb" -s 10BD3Z0X2H000BZ reverse tcp:5000 tcp:5000
cd mobile
flutter pub get
flutter run -d 10BD3Z0X2H000BZ --dart-define=API_BASE_URL=http://127.0.0.1:5000
# Or the secondary development client:
flutter run -d chrome --web-port=5173 --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

Detach Flutter with `d` after verification. Android uses secure session/device
storage and private evidence. Chrome sessions/caches are memory-only; persistent
camera/offline work targets Android. iOS is deferred. See [Android acceptance](docs/android-testing.md).

## Verify and build

```sh
# backend/
npm run check
npm test
npm run test:integration
npm run test:concurrency
npm run db:verify
npm run storage:verify
npm audit
# root, optional existing native PostgreSQL binaries; no original data touched:
python3 scripts/verify-isolated.py
# mobile/
dart format lib test tool
flutter analyze
flutter test --concurrency=1
flutter build apk --debug --target-platform android-arm64 --dart-define=API_BASE_URL=http://127.0.0.1:5000
flutter build web --no-wasm-dry-run --dart-define=API_BASE_URL=http://127.0.0.1:5000
python3 tool/package_apk.py
```

Check disk first. Intended debug APK output is
mobile/build/app/outputs/flutter-apk/app-debug.apk; its current availability and
checksum are reported only after an actual successful build. APKs are ignored by
Git. [CI](docs/ci-cd.md) packages version/commit/checksum artifacts without public
deployment or release publishing. Workflows are not successful runs until verified
on [GitHub Actions](https://github.com/boomadevi-1904/AssetCare/actions).

Firebase is optional: follow [legitimate setup](docs/firebase-setup.md). No fake
client JSON/service account is supplied. In-app notifications do not depend on
Firebase. Real delivery requires configuration and physical phone verification.

## Guides and limitations

[Architecture](docs/architecture.md), [database ER diagram](docs/database.md),
[API contract](docs/api.md), [OpenAPI](docs/openapi.json),
[inspection](docs/inspection-workflow.md), [private storage](docs/object-storage.md),
[maintenance](docs/maintenance.md), [offline/sync](docs/offline-sync.md),
[notifications](docs/notifications.md), [testing](docs/testing.md),
[deployment/backups](docs/deployment.md), [troubleshooting](docs/troubleshooting.md),
[implementation checklist](docs/implementation-checklist.md) and
[final project report](docs/final-project-report.md).

Important limits: archived local-only storage and four remaining dependency
findings; unencrypted private SQLite/photos; bounded biometric-only offline access;
foreground sync without continuous-background guarantees; pending physical/real
FCM acceptance; original Docker storage recovery; HTTPS and authorized signing
required before release. Do not uninstall or clear storage with pending work.
Historical [Day 1](docs/day1-report.md), [Day 2](docs/day2-report.md) and
[Day 3](docs/day3-report.md) reports retain historical results and scope.
