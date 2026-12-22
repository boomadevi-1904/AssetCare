# Local setup and operation

Use the existing repository; do not recreate infrastructure or reset PostgreSQL.
Root/backend env files are ignored and contain infrastructure/security settings
only. Account credentials belong in PostgreSQL. Existing accounts survive setup.

```sh
python3 scripts/setup-env.py
python3 scripts/setup-auth-env.py
docker compose config --quiet
docker compose up -d --no-build --pull never --wait postgres minio
docker compose ps
cd backend
npm ci
npm run db:generate
npm run db:validate
npm run db:migrate
npm run db:status
npm run db:seed
npm run storage:init
# Fresh database ONLY (refuses when an ADMIN already exists):
npm run admin:bootstrap
npm run dev
```

The pinned local MinIO image must already exist; on a fresh machine build it with
`python3 scripts/build-minio.py` from root. Archived MinIO is local learning/test
storage only. Preserve existing root secrets/volumes. Ports: API 5000, PostgreSQL
5433, MinIO 9000/9001, all loopback. Do not modify PostgreSQL 5432 or n8n 5678.

Fresh administrator bootstrap asks name/email and hidden strong password twice;
no password is written to `.env`. Existing installation: skip bootstrap and use
the same ADMIN login as Day 2. Recovery is the deliberate local operator command
`npm run admin:recover`; see authentication.md. No public registration exists.
Create technicians from ADMIN > Technicians. Existing technicians without phones
need an ADMIN profile edit before an activation code can be issued.

Android, in a second terminal from the repository root:

```sh
"$HOME/Library/Android/sdk/platform-tools/adb" -s 10BD3Z0X2H000BZ reverse tcp:5000 tcp:5000
cd mobile
flutter pub get
flutter run -d 10BD3Z0X2H000BZ --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

Check `flutter devices` first. Detach Flutter with `d` after verification. Chrome
is for ADMIN development, sessions in memory only:

```sh
cd mobile
flutter run -d chrome --web-port=5173 --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

Backend verification (from backend):

```sh
npm run check
npm test
npm run test:integration
npm run test:concurrency
npm run db:verify
npm run storage:verify
npm run verify:day3
npm audit
```

verify:day3 privately prompts for the existing ADMIN, opens its own temporary
localhost API listener, checks live health/readiness and onboarding/reset/revoke
flows, then removes only its unique test technician. Other integration tests use
intentional rollback. The separate test:concurrency suite uses independent real
transactions: it temporarily commits uniquely identified fixtures so competing
connections can see and lock the same rows, then removes only those exact test
accounts and their security children in finally. It never clears original data.
It refuses outside NODE_ENV=development. Automated UI/native tests use fakes;
none of these commands prove native hardware operation.

```sh
cd mobile
flutter pub get
dart format lib test tool
flutter analyze
flutter test
df -h .
flutter build apk --debug --target-platform android-arm64 --dart-define=API_BASE_URL=http://127.0.0.1:5000
flutter build web --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

If disk space is inadequate, remove only this project's generated build outputs
after review. Never remove Docker volumes, global caches or unrelated files.
Do not print env files, raw database errors or expanded Compose settings.

## Day 3 acceptance continuation

Preparation state stays in memory during normal navigation. Opening a preparation
scope first cleans only the authenticated user's abandoned photo scopes. Live
scopes, captures, other users, symlinks and unknown files are preserved. A process
crash makes the old in-memory scope abandoned; the next authenticated preparation
scope for that same user cleans its generated JPEG/PNG/partial files. Do not use
broad filesystem deletion to simulate cleanup.

A confirmed DEVICE_REVOKED, ACCOUNT_DISABLED or REACTIVATION_REQUIRED response
clears the local token, registration/device secret and biometric preference, drops
protected caches, cleans recognized owned orphans and retires the pending-camera
owner marker. The app offers technician reactivation with a new ADMIN-issued
code. Ordinary expiry and incorrect PIN retain the device credential; network
failures never claim revocation. Secure cleanup failures block reactivation and
show Retry. From the PIN welcome screen, Remove local registration provides a
confirmed local-only escape when the device cannot authenticate; its warning
explicitly says remote revocation was not confirmed. ADMIN should revoke that
registration before issuing a replacement code.

Native acceptance is pending until V2225 is connected and authorized. Use the
expanded checklist in native-features.md, including Android force-stop during a
photo capture and independent ADMIN revocation while the technician is locked.


## Current continuation run and build commands

First read final-project-report.md for current Docker/storage and disk blockers.
After the existing local infrastructure is healthy, run from backend/:

```sh
npm ci
npm run db:generate
npm run db:validate
npm run db:migrate
npm run db:status
npm run db:seed
npm run storage:init
npm run dev
```

Do not bootstrap an existing ADMIN. For private recovery only:
`cd backend` then `npm run admin:recover`. ADMIN login email is
admin@assetcare.local; enter the existing password privately in the application.
No account credential belongs in .env or chat. API_BASE_URL is a Flutter build
setting, never an infrastructure secret.

From mobile/:

```sh
flutter pub get
dart format lib test tool
flutter analyze
flutter test --concurrency=1
flutter run -d chrome --web-port=5173 --dart-define=API_BASE_URL=http://127.0.0.1:5000
flutter build web --no-wasm-dry-run --dart-define=API_BASE_URL=http://127.0.0.1:5000
flutter build apk --debug --target-platform android-arm64 --dart-define=API_BASE_URL=http://127.0.0.1:5000
python3 tool/package_apk.py
```

Check free disk before builds. SDK 37 is required by the current notification
plugin; install it through the authorized Android SDK workflow. Physical launch
and USB forwarding are in android-testing.md. Version 0.2.0+2 deliberately marks
an MVP candidate rather than claiming accepted 1.0.0. Application ID is preserved.
No release build should be attempted without authorized signing and HTTPS.
See firebase-setup.md for the optional real push configuration and deployment.md
for the opt-in container overlay, backups and recovery boundaries.
