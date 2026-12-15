# Phase 1 verification

Historical phase report. See [day1-report.md](day1-report.md) for the final Day 1
implementation, live integration, and physical-device verification.

Executed on 2026-12-15 on macOS ARM64. These results describe this checkout, not a
CI run or a release build.

## Results

| Check | Actual result |
| --- | --- |
| Flutter dependencies | `flutter pub add provider dio` and `flutter pub get` succeeded |
| Dart formatting | `dart format lib test`: 3 files processed, 2 formatted |
| Flutter static analysis | `flutter analyze`: no issues found |
| Widget tests | `flutter test`: 4 tests passed |
| JavaScript syntax | `node --check` passed for all 7 backend source files |
| Production start script | `npm start` started the local API |
| Health endpoint | HTTP 200, JSON content type, exact `{"status":"ok","service":"AssetCare API"}` |
| Unknown route | `/api/missing`: HTTP 404 and `{"error":"Route not found"}` |
| Development start script | `npm run dev` started nodemon 3.1.11 and served health JSON |
| Listening interface | `lsof` confirmed `127.0.0.1:5000`, rather than all interfaces |
| Final dependency audit | `npm audit`: 0 vulnerabilities |
| Git ignore checks | Local environment, dependencies, caches, builds, signing key, and service account examples ignored; template and lockfiles eligible for Git |
| Temporary process cleanup | Both temporary API sessions stopped with Ctrl+C; a socket check received `ECONNREFUSED` on localhost:5000 afterward |
| Android tooling | Flutter doctor accepted the Android toolchain; Flutter and ADB detected the Android 15 phone |
| USB forwarding | ADB reported `tcp:5000 tcp:5000` |

The widget suite checks the required welcome text and layout at 320x568, 640x320,
and 1024x768 with twice-normal text scaling. The API checks used Node's strict
assertions to verify status codes, content type, and response bodies, in addition
to inspecting the `curl` output.

## Commands executed

Inspection used `pwd`, `rg --files --hidden`, `ls -la`, ancestor `AGENTS.md` checks,
`git status --short --branch`, `git log -1 --oneline`, `git remote -v`, `command -v`,
`uname -m`, and `lsof`. Tool and device checks used:

```sh
flutter --version
dart --version
node --version
npm --version
docker compose version
flutter doctor -v
flutter devices
/Users/grootan/Library/Android/sdk/platform-tools/adb devices -l
/Users/grootan/Library/Android/sdk/platform-tools/adb reverse --list
```

Creation and Flutter checks (Flutter package commands run in `mobile/`):

```sh
flutter create --project-name assetcare --org com.assetcare --platforms=android --empty --no-pub mobile
flutter pub add provider dio
flutter pub get
dart format lib test
flutter analyze
flutter test
```

The empty Flutter template did not generate a counter widget test; an app-specific
`test/widget_test.dart` was created instead.

Dependency commands run in `backend/` (registry inspection also ran from the root):

```sh
npm view express version engines --json
npm view dotenv version engines --json
npm view cors version engines --json
npm view helmet version engines --json
npm view nodemon version engines --json
npm install express@5.3.0 dotenv@18.0.10 cors@2.8.6 helmet@9.0.0
npm install --save-dev nodemon@3.1.14
npm audit --json
npm view nodemon@3.1.11 engines dependencies --json
npm install --save-dev --save-exact nodemon@3.1.11
npm audit
npm ls --depth=0
```

API validation used `node --check` on every source file, `npm start`,
`curl --fail-with-body -i http://127.0.0.1:5000/api/health`, Node `fetch` assertions,
`npm run dev`, another `curl` request, and
`lsof -nP -iTCP:5000 -sTCP:LISTEN`. Only the API sessions started for these checks
were stopped. A Node `net.connect` check then confirmed the port was closed.
`git check-ignore` verified the ignore rules and lockfile/template exceptions.

## Issues resolved and remaining limits

- The repository had no files or commits and was on `main`; `git log` correctly
  reported that there were no commits. No Git commit, staging, or push was done.
- Initial Flutter cache writes, ADB access, and npm registry DNS were blocked by
  the execution sandbox. The relevant commands succeeded with approved access.
  A restricted process listing was unavailable and was not needed for cleanup.
- ADB is installed but is not on the shell PATH; use the full path in the setup
  guide. The original forwarding was left unchanged. No existing ADB daemon was
  stopped or restarted by cleanup.
- nodemon 3.1.14 initially produced two moderate audit findings through minimatch.
  Pinning the audit-recommended 3.1.11 resolved them; the final audit is clean.
- npm noted an unapproved optional `fsevents` install script. No extra script
  approval was applied; nodemon started and served the API successfully.
- Flutter reported newer versions of three transitive packages outside current
  constraints. Dependency resolution, analysis, and all widget tests succeeded
  with the locked versions.
- Xcode and CocoaPods are incomplete/missing, which does not block this Android
  phase. No Android APK build, installation, manual visual check on the phone,
  or phone-to-API request was performed. Use the documented `flutter run` workflow
  for that next step; host health and existing ADB forwarding were verified
  separately.
- No database, MinIO, notifications, authentication, camera, GPS, QR scanning, or
  Docker infrastructure was configured. No unrelated files or containers were
  deleted.

## Files created or customized

- Root: `.gitignore`, `README.md`, `AGENTS.md`.
- Backend: `package.json`, `package-lock.json`, `.npmrc`, `.env.example`, local
  ignored `.env`, `src/app.js`, `src/server.js`, `src/config/env.js`,
  `src/routes/health.routes.js`, `src/controllers/health.controller.js`,
  `src/services/health.service.js`, `src/middleware/error.middleware.js`.
- Mobile: Flutter Android scaffold (Gradle configuration, manifest, activity,
  launcher and launch resources, metadata, lint rules, and ignore files),
  customized `README.md`, `pubspec.yaml`, `pubspec.lock`, `lib/main.dart`,
  `lib/screens/welcome_screen.dart`, and `test/widget_test.dart`.
- Documentation: `docs/architecture.md`, `docs/setup.md`, this verification record.

Both dependency lockfiles and `.env.example` are present and eligible to be added
to Git. Generated caches, dependencies, build artifacts, and the local `.env` are
ignored.
