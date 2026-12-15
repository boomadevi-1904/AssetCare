# Day 1 implementation and verification report

Historical completion record. Day 1 was subsequently committed as a0f4245;
[day2-report.md](day2-report.md) documents the current development phase.

Date: 2026-12-15. Day 1 implementation is complete for local learning, with
explicit security warnings below. This report supersedes the earlier phase
checkpoints. No Git commit or push has been made.

## Completion and remaining boundary

Completed: existing-project inspection; pinned ARM64 MinIO source build; Compose
storage/health/persistence; private bucket initialization and live object checks;
six Prisma models and initial migration; repeatable asset seed; reusable database
and storage services; graceful shutdown; liveness/readiness APIs; Provider/Dio
mobile dashboard; automated tests; ARM64 APK build; actual V2225 installation,
launch, and live visual verification; documentation and Git/secret review.

Incomplete Day 1 tasks: none at the functional/local-learning scope. Security
findings prevent treating this work as production-ready. Authentication, CRUD,
inspection/upload APIs, QR/camera/GPS, biometrics, SQLite/offline synchronization,
and FCM were deliberately not implemented.

## Files and final structure

Created backend Prisma config/schema/migration/seed, database/storage config and
services, readiness/shutdown services, verification scripts, and tests. Modified
backend app assembly, routes/controller, error handling, server lifecycle, scripts,
dependency manifest/lockfile, and the environment template. Existing actual root
and backend credentials were reused without disclosure or rotation.

Created the MinIO Dockerfile, Go health probe, request-mitigation patch, and build
helper; extended Compose and ignore rules. Added Flutter configuration/network/
models/API service/theme, feature Provider/screen, shared status widget, mocked
unit/widget tests, live host smoke tool, and debug-only HTTP host config. Retained
the earlier screen path as a compatibility export. Updated root/mobile README,
AGENTS, setup/architecture and historical-report notices; added database/API/security
explanations and this report. See [day1-files.txt](day1-files.txt) for the complete
Git-eligible file inventory. Dependencies, env files, and generated APK are ignored.

```text
AssetCare/
  docker-compose.yml
  .env.example / .gitignore / AGENTS.md / README.md
  scripts/
    setup-env.py / build-minio.py
  infra/minio/
    Dockerfile / .dockerignore / healthcheck.go / unsigned-trailer.patch
  backend/
    package.json / package-lock.json / .env.example / prisma.config.js
    prisma/
      schema.prisma / seed.js
      migrations/20261215000100_initial/migration.sql / migration_lock.toml
    src/
      app.js / server.js
      config/ controllers/ routes/ middleware/ services/
    scripts/
      check-syntax.js / verify-database.js / storage-init.js / verify-storage.js
    test/
      health.test.js / storage.test.js / integration/database.test.js
  mobile/
    android/ (main permission + release cleartext default; debug local HTTP config)
    lib/
      main.dart
      core/config/ network/ services/ theme/
      features/dashboard/
      shared/widgets/
      screens/welcome_screen.dart (compatibility export)
    test/ (Provider, Dio, responsive dashboard, mocked network helpers)
    tool/verify_api.dart
    pubspec.yaml / pubspec.lock
  docs/
    architecture.md / database.md / api.md / setup.md / security.md
    day1-report.md / day1-files.txt / historical phase reports
```

## Containers, images, ports, and persistence

| Service | Image/version | Observed status and mapping |
| --- | --- | --- |
| assetcare-postgres-1 | Official postgres:17.12-bookworm, digest pinned | healthy; 127.0.0.1:5433 -> 5432 |
| assetcare-minio-1 | assetcare-minio:2025-10-15-local1, official source plus local mitigation | healthy; 127.0.0.1:9000 -> 9000 and 127.0.0.1:9001 -> 9001 |
| Existing n8n | unchanged | running on 5678, original start timestamp and zero restarts |
| Existing local PostgreSQL | unchanged | original PID 584 still listening on 5432 |

Named volumes: assetcare_postgres_data and assetcare_minio_data. No volume was
deleted. Both images are native ARM64. MinIO uses UID/GID 10001 with dropped
capabilities. Its dedicated bridge is separate from unrelated projects. All new
published infrastructure ports are loopback-only. The temporary API on 5000 was
stopped after verification; infrastructure remains running.

Official PostgreSQL manifest digest:
`sha256:1eff563f6c868b9b433566e9f3cf6e5c79fbd3b95bf70ec7277d376cdbfc50d7`.
MinIO release: RELEASE.2025-10-15T17-29-55Z; official source commit:
`9e49d5e7a648f00e26f2246f4dc28e6b07f8c84a`. Exact source/compiler/frontend pins are
in infra/minio/Dockerfile and security.md. Repeating the documented build helper
succeeded using cached pinned inputs; binaries/image config were reused, while
build provenance metadata can change. The bucket persisted when MinIO was
recreated using the final image, without rerunning initialization first.

## Database and Prisma results

Prisma CLI/Client/pg adapter 7.10.1 were installed together; MinIO SDK is 8.0.7.
Their declared engine ranges accept Node 26.6.0. Node/npm versions were not changed.
Prisma 8 is a release candidate and was not installed. The supported Prisma 7
JavaScript generator is used deliberately; no TypeScript app conversion occurred.

- Schema formatted and validated successfully.
- Prisma Client generation succeeded.
- Initial migration 20261215000100_initial applied successfully with migrate deploy.
- Final migration status: one migration, database schema up to date.
- Seed executed twice successfully; verification returned exactly the three
  requested unique asset codes with their requested names/categories/locations.
- No users/passwords were seeded. Existing sample-asset edits are preserved.
- Live database test passed: relationships across six models, submission/token
  uniqueness, invalid FK rejection, deletion restrictions, size/coordinate checks.
  Test writes were contained in a transaction and rolled back.
- No reset, drop, truncate, or destructive migration was executed.

User has many technician inspections and reviewer assignments, notifications, and
device tokens. Asset has many inspections; Inspection has many attachments and
optional related notifications. Historical references use RESTRICT, recipient/
device children use CASCADE, and optional notification-inspection links use SET
NULL. See database.md for the full ER diagram and rationale.

clientSubmissionId is a unique phone-generated UUID for future offline retries.
It prevents duplicate inspection rows; ownership and payload conflict handling
must still be implemented by the eventual submission API.

## MinIO live verification

Official image manifest checks still returned 401, so an approved local source
build was used instead of a mirror. The build checksum and ARM64 compiler digest
were verified. The source patch rejects the vulnerable unsigned-trailer request
type documented by upstream. This is a limited local mitigation, not a maintained
security release or proof that other archived-code vulnerabilities are fixed.

Verified against the running server:

- Container health, API ready endpoint HTTP 200, console HTTP 200.
- Private bucket assetcare-inspections created safely and initialized repeatedly.
- Authenticated upload and retrieval returned identical temporary-object bytes.
- A short-lived presigned GET returned the expected content.
- Anonymous bucket/object reads returned HTTP 403; no granting bucket policy.
- An unsigned-trailer PUT returned HTTP 403.
- Temporary-object deletion succeeded and retrieval afterward failed as expected;
  finally cleanup is included for failed verification runs.
- Bucket and privacy survived container recreation on its named volume.

Four storage unit tests also passed with injected mocks. Those tests are distinct
from the live operations above. Photos will live in MinIO; PostgreSQL Attachment
will store keys, filenames, MIME types, and byte sizes. No public upload endpoint
exists. Use only local sample/test data; see security.md.

## Backend verification

- JavaScript syntax checks: 22 files passed.
- Unit/API tests: 8 passed, 0 failed (injected dependency/storage failures and
  deadlines, exact liveness, successful/failed readiness, safe storage keys/errors,
  repeatable private initialization, and shutdown ordering).
- Live database integration test: 1 passed, 0 failed; every test write rolled back.
- Live GET /api/health: 200 and exact unchanged status/service JSON.
- Live GET /api/health/ready: 200 with database=connected and storage=connected.
- Unavailable and hung dependencies were tested with safe mocks/isolated checks;
  real PostgreSQL/n8n were not stopped for failure tests.
- A singleton Prisma pool is capped at five connections. HTTP shutdown calls the
  database disconnect function under a deadline. The temporary server was stopped
  after all live checks; no interactive backend test process remains. Cleanup
  confirmed localhost:5000 refused connections and PostgreSQL had zero other
  sessions for this database after excluding the verification query itself.

Liveness means the API responds. Readiness additionally means its dependencies
are usable. Readiness checks are concurrent and bounded; API errors contain no
raw internal messages or credentials. See api.md for exact contracts.

## Flutter and Android verification

- flutter pub get succeeded with existing locked Provider/Dio dependencies.
- Formatting completed; final formatter check processed 15 files with no changes.
- Final flutter analyze: no issues found.
- flutter test: 13 passed, 0 failed. Tests cover initial/loading/success, real status
  interpretation, partial failures, timeouts/error handling, retry/refresh,
  disposal, and portrait/landscape/tablet layouts with enlarged text.
- Automated unit/widget tests used fake services or a mocked Dio HTTP adapter.
- `dart run tool/verify_api.dart` passed against the real API and dependencies
  from the Mac using the actual app HTTP service; this was not a phone test.
- The first generic debug APK build failed during packaging with no disk space.
  Only this project's generated Flutter output was cleaned; the ARM64 debug build
  then succeeded. No Docker prune or volume deletion occurred.
- The built debug manifest included INTERNET permission and debug-only HTTP host
  configuration; release source cleartext remained disabled.
- The V2225 phone was initially disconnected but later connected/authorized.
  ADB reverse tcp:5000 tcp:5000 was verified/restored.
- The requested flutter run command built, installed, and launched AssetCare on
  device 10BD3Z0X2H000BZ (Android 15/API 35). The app process and focused activity
  were confirmed. A foreground-only screenshot was inspected: Application ready
  and three green Connected indicators were visible, with AssetCare branding and
  Refresh. This is actual live physical-device visual verification.
- The Flutter run session ended after a detach request/device connection loss;
  no resident Flutter tool session remains blocked. Device-wide logging included
  Firebase messages from another PID, not AssetCare's verified process; no FCM or
  unrelated application changes were made.

APK: mobile/build/app/outputs/flutter-apk/app-debug.apk (ignored by Git).
A temporary foreground screenshot was retained at
/private/tmp/assetcare-day1-device.png; it is outside the repository.

## Security checks and warnings

Actual local passwords/access identifier/connection URL were compared against
Git-eligible files and decompressed APK contents; no matches were found. Private-key
and AWS access-key pattern checks found no candidates. Ignore tests confirmed env,
JWT/key/service-account/signing files, dependencies, logs, temporary files, and
build artifacts are protected; templates, lockfiles, schema/migrations, source,
Compose, Dockerfiles, and tests remain eligible for Git. Env files remain mode 600.
This review is not a guarantee against every possible secret format.

The final reviewed Git-eligible inventory contains 90 files. All are unstaged;
the actual environment files and generated build artifacts are not in that inventory.

npm audit reported 7 findings: 6 high, 1 moderate, no critical. Paths involve
Prisma CLI/config/effect and MinIO SDK query-string/decode-uri-component/stream-json.
No automatic breaking upgrades or forced fixes were applied. See security.md for
scope, archived server advisories, and why local learning is not production safety.
There was also a pg deprecation warning in the successful savepoint test and npm
allow-scripts notices; explicit Prisma operations succeeded without broad script
approval. The multi-architecture disk failure was resolved by the ARM64 build,
but local disk headroom remains limited.

## Commands executed

Inspection included repository/docs/env-key reads, rg, git status, Docker/version/
context/container/volume/image status, lsof, ADB/Flutter device checks, authenticated
psql, public registry manifest/token checks, official source/tag metadata, and
source checksumming. Credentials/tokens were not printed.

Core executed commands/workflows:

```sh
# Root
python3 scripts/build-minio.py
docker compose config --quiet
docker compose up -d --no-deps --no-build --pull never --wait --wait-timeout 60 minio
docker compose ps
# A confirmed-empty AssetCare attempt network was removed; no volumes were removed.

# Backend
npm install --save-exact minio@8.0.7
npm install --save-exact @prisma/client@7.10.1 @prisma/adapter-pg@7.10.1
npm install --save-dev --save-exact prisma@7.10.1
npx prisma format
npx prisma validate
npx prisma generate
npx prisma migrate diff --from-empty --to-schema prisma/schema.prisma --script
npx prisma migrate deploy
npx prisma migrate status
npm run db:seed
npm run db:seed
npm run check
npm test
npm run test:integration
npm run db:verify
npm run storage:init
npm run storage:verify
npm audit --json
npm start
# Live Node fetch assertions and curl checks; temporary server later stopped.

# Mobile
flutter pub get
dart format lib test
dart format tool
flutter analyze
flutter test
dart run tool/verify_api.dart
flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:5000
# Packaging failed for disk space; then:
flutter clean
flutter pub get
flutter build apk --debug --target-platform android-arm64 --dart-define=API_BASE_URL=http://127.0.0.1:5000
flutter run -d 10BD3Z0X2H000BZ --dart-define=API_BASE_URL=http://127.0.0.1:5000
dart format --output=none --set-exit-if-changed lib test tool
```

The initial MinIO build attempt had a Compose flag/plugin-path issue, corrected
before a successful source build. An initial internal bridge prevented host port
publication; a dedicated ordinary bridge resolved it. The first Flutter analysis
reported four style findings; they were fixed before the clean final analysis and
test run. Expected failed attempts are recorded rather than counted as passes.

## Running and manual verification

Follow the exact root/backend/mobile commands in README.md or setup.md. Current
infrastructure can be reused without rebuilding. Start the backend again with
`cd backend && npm run dev`, then run/check the phone. A detached installed app
requires the API to remain running for Refresh to succeed.

Verify both curl endpoints, open the console locally using credentials privately
from .env, and inspect only sample assets/test objects. Never paste secrets into
chat/commands or change ports without checking conflicts. Do not run global prune,
reset/drop the database, or remove volumes.

## Git preparation

Branch main has no commits; source/configuration/docs are untracked and unstaged.
Actual env files/dependencies/build artifacts are ignored. Remote remains the
provided GitHub repository. No commit, push, staging, or remote alteration was done.
After user review/approval, recommended initial commit message:

`chore: initialize AssetCare application and infrastructure`

## What this teaches and Day 2 plan

A working screen is one layer: Dio communicates over HTTP, Provider turns responses
into UI state, Express separates routing/HTTP/application logic, Prisma maps models
to relational constraints, PostgreSQL persists structured records, and MinIO
persists object bytes. Docker Compose manages local infrastructure and volumes.
Tests distinguish mocked failures from live integration, and Git ignore/review
protects local secrets without hiding reproducible project configuration.

Day 2: review dependency advisories and deployment/account hardening; design
password hashing and role-based authentication without hardcoded accounts; add
validated asset listing/detail APIs and mobile screens; plan idempotent inspection
submission/review and authorized photo access. QR/camera/GPS, SQLite sync, and FCM
remain later scoped work. Before any public/real-data use, resolve the maintained
storage strategy and security findings rather than relying on localhost safeguards.
