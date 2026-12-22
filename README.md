# AssetCare

**Standalone demo complete and accepted on the user's Vivo Android phone.**
Version **0.3.0+3** preserves the existing full-stack implementation and adds an
explicit offline learning mode. The user reports analysis passed, **101 standard
Flutter tests passed / 1 skipped**, a successful **159.2-second** APK build, and
**28/28 physical acceptance checks passed**, including the entire workflow in
airplane mode. These are user-performed results; Codex independently inspected
the existing APK file and signature, not the phone.

## Completed demo features

- Green/white Material UI, clear Demo Mode label and actual local dashboard counts.
- ADMIN login; technician creation, one-time activation codes, six-digit PIN setup
  and login, optional real biometric unlock, reset and account lifecycle controls.
- Local asset creation/editing/lifecycle, QR generation and actual camera scanning.
- Camera inspection photos, real GPS or explicit unavailable handling, condition,
  remarks, maintenance flag, drafts and local submission/history.
- ADMIN views inspections/private photos and approves or rejects; technicians see
  updated decisions and persistent local notifications.
- SQLite records and application-private photos survive restart and role changes.
  No backend, PostgreSQL, MinIO, Docker, Firebase, internet, USB or Mac connection
  is required to use the installed demo.

The exact **28/28 user acceptance report** is in
[physical-device-testing.md](docs/physical-device-testing.md). Extra negative or
reset test scenarios are not claimed as physical passes unless listed there.

## Demo credentials

| Role | Login |
| --- | --- |
| ADMIN | `admin@assetcare.demo` / `DemoAdmin@123` |
| Technician | Create inside ADMIN, issue an activation code, activate using that phone/code and choose a six-digit PIN. No default technician or PIN exists. |

These intentionally public credentials belong only to the learning demo.

## Verified APK and installation

The accepted APK is preserved at:

```text
/Users/grootan/Documents/Flutter/AssetCare/mobile/build/app/outputs/flutter-apk/app-debug.apk
```

| Verified from the existing file | Value |
| --- | --- |
| Application / label | `com.assetcare.assetcare.demo` / AssetCare Demo |
| Version | `0.3.0`, code `3` (`0.3.0+3`) |
| Size | **122,021,853 bytes**, 116.369 MiB (user's rounded report: 116 MB) |
| Android compatibility | Minimum API 24 (Android 7.0); target API 36 |
| Runtime / build | ARM64 Flutter engine; debuggable APK |
| Signature | Android Debug certificate; APK signature scheme v2 verified |

SHA-256:

```text
965f001dd8c024567eb79d756494243571d8b4be034c2d13edc5378c1085e617
```

The APK also bundles ARMv7/x86-64 plugin libraries. It is not an ARM64-only archive;
only ARM64 contains the Flutter engine. No broader device/ABI acceptance is claimed.

```sh
open /Users/grootan/Documents/Flutter/AssetCare/mobile/build/app/outputs/flutter-apk
```

Transfer this exact APK through Google Drive or another trusted private transfer,
open it on the Vivo and follow Android's installation prompts. If requested, allow
installation from the specific transfer/file-manager app you trust. A future
GitHub Actions artifact must match a verified successful run and commit before use;
its ZIP must be extracted to obtain the APK. No USB debugging or connected Mac is
needed. The `.demo` package can coexist with the original full-stack app. Clearing
app data or uninstalling destroys local demo records; neither is needed here.

No rebuild is needed for this accepted artifact. Reproduction instructions and
read-only verification commands are in [demo-mode.md](docs/demo-mode.md).

## Demo architecture

```mermaid
flowchart LR
  Screens[Existing Flutter screens and Provider] --> Mode{APP_MODE}
  Mode -->|demo| Local[DemoGateway and local submission adapter]
  Local --> SQLite[(Separate demo SQLite database)]
  Local --> Photos[Application-private photos]
  Local --> Auth[Android secure storage]
  Mode -->|fullstack default| API[Existing Dio and Express services]
```

`--dart-define=APP_MODE=demo` selects the local implementation and separate package
ID, SQLite database, photo namespace and secure keys. It skips Firebase, backend
health checks and server synchronization. ADMIN and technicians share local
business records with role/owner checks. SQLite and photo files are not encrypted
by the app; Android private storage and disabled backups provide app isolation.
One technician registration is retained at a time; activating another technician
replaces that login registration without deleting business records.

## Screenshots

No screenshots were captured or fabricated during closure. To add documentation
images later, use the Vivo's screenshot control with sample demo data and transfer
sanitized UI images into `docs/screenshots/`. Suggested names: `demo-dashboard.png`,
`demo-assets.png`, `demo-qr.png`, `demo-inspection.png`, `demo-review.png` and
`demo-notifications.png`. Crop/blur real identities, activation codes, PINs, exact
GPS and company/private evidence. Keep raw captured inspection photos outside Git.
Only add reviewed, sanitized UI screenshots; for example, once a file exists:

```markdown
![Demo dashboard](docs/screenshots/demo-dashboard.png)
```

## Closure and GitHub status

The standalone demo scope is **complete**, including user physical acceptance.
The user reports that the existing commits are pushed and the latest observed
Backend CI and Flutter CI passed, while Android APK CI failed. Cached local
origin/feature HEAD matches `5eecc32`, but live remote status is not verified.

The APK packager's documented ABI defect is now fixed and tested locally: it
requires an ARM64 Flutter engine and accepts additional plugin ABI directories.
Ten packaging regressions passed, and the accepted APK packaged successfully
without rebuilding it. The workflow now runs these tests before the Android build.
New fix commits still need publication and real CI verification.

Current access is **blocked**: terminal DNS cannot resolve `api.github.com`, and
public Actions/PR lookups are inaccessible. The GitHub connection is installed,
but repository/Actions tools are not exposed in this session. The existing
osxkeychain helper was not invoked or changed. Failed-run logs, pull requests,
issues, branch protection, current checks, merges and post-merge status therefore
cannot be verified or changed yet. No remote success or artifact URL is invented.

Repository: [boomadevi-1904/AssetCare](https://github.com/boomadevi-1904/AssetCare).
Branch: `feat/complete-assetcare-mvp`. See the [final report](docs/final-project-report.md)
and [checkpoint](docs/implementation-checkpoint.md) for evidence, provenance and
remaining GitHub-only work. Backend deployment, Firebase push, production signing
and advanced synchronization are outside this completed demo.

## Preserved full-stack mode

Omit APP_MODE (or set `APP_MODE=fullstack`) for the existing Express/PostgreSQL/MinIO
application, with optional Firebase and foreground synchronization. Its application
ID and data remain unchanged. Original infrastructure recovery, production release
signing and Firebase delivery are outside this demo task. The historical full-stack
report is [preserved here](docs/checkpoints/fullstack-report-pre-demo-2026-12-22.md).
The following sections describe that retained full-stack setup.

## Full-stack features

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

## Full-stack technology and architecture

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

These full-stack build commands are for future development and write the same
APK output path. Do not run them over the accepted demo APK during closure. APKs
remain ignored by Git; the accepted binary and checksum are recorded above. [CI](docs/ci-cd.md) packages version/commit/checksum artifacts without public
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
foreground sync without continuous-background guarantees; full-stack hardware/real
FCM acceptance outside the completed standalone demo; original Docker storage recovery; HTTPS and authorized signing
required before release. Do not uninstall or clear storage with pending work.
Historical [Day 1](docs/day1-report.md), [Day 2](docs/day2-report.md) and
[Day 3](docs/day3-report.md) reports retain historical results and scope.
