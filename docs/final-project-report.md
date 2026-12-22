# AssetCare standalone demo delivery report

Date: 2026-12-22. Version: **0.3.0+3**. Feature branch:
`feat/complete-assetcare-mvp`. This report replaces the current delivery summary;
the previous full-stack report is preserved at
[checkpoints/fullstack-report-pre-demo-2026-12-22.md](checkpoints/fullstack-report-pre-demo-2026-12-22.md).

## Delivery status

**Source implementation is available; APK delivery is blocked by the execution
sandbox. The demo is not yet accepted as an installable deliverable.** No phone or
emulator is required to complete development, but this sandbox forbids Gradle's
normal local IPC socket. A single final APK attempt failed before compilation.

| Acceptance item | Actual status |
| --- | --- |
| Offline demo startup and ADMIN login | Passed in demo-defined headless widget test with a real temporary SQLite database and memory secure-store substitute |
| Technician activation/PIN/reset/deactivation | Implemented; focused provider/SQLite tests passed |
| Assets, QR generation/local lookup and dashboard counts | Implemented; automated tests passed |
| Local inspections, private photos, persistence and role changes | Implemented; real temporary SQLite/filesystem tests passed |
| ADMIN approval/rejection visible to technician | Implemented; history/notification/restart tests passed |
| Camera/scanner/GPS/biometrics/Android secure storage on Vivo | Physical acceptance pending; no native success claimed |
| Flutter formatting and analysis | Passed on final candidate source; no lint suppressions |
| Standard flutter test | Command attempted; sandbox denied its 127.0.0.1:0 harness socket before assertions |
| Alternate headless verification | 100 tests passed in separate serial processes (86 existing + 14 demo); two APP_MODE=demo startup checks passed; final focused demo checks rerun after idempotency review |
| Android APK | Not generated; Gradle FileLockContentionHandler socket denied by sandbox |
| APK size/checksum/signature/target SDK | Not available until an APK exists; not inferred from source |
| Intended compatibility/package | ARM64, minimum Android API 24 by configuration, com.assetcare.assetcare.demo, debug signing; binary verification pending |
| GitHub | Shell DNS resolution failed with credential helpers/prompts disabled; connected route not yet confirmed |
| Existing full-stack implementation | Preserved; no backend, database, Docker, MinIO or Firebase recovery work performed |

## Implementation

The app reuses the existing Provider/Dio screen contracts through `DemoGateway`.
`APP_MODE=demo` selects local services before any Firebase initialization. It
opens `assetcare-demo-v1.db`, seeds three sample assets once in the initial schema
transaction and uses a private `demo-inspections` evidence tree. Normal full-stack
mode still selects the existing API, caches, native services and server workflows.

Demo sessions are opaque local credentials, not JWTs. Android secure storage
holds namespaced local session/device data, activation/grant secrets and salted
PIN verifiers. No technician is provisioned through an environment variable and
no plaintext PIN enters ordinary SQLite. Five wrong PIN attempts persist a
five-minute lockout; ADMIN can reset/unlock after demo-password confirmation.

Technicians and ADMIN share SQLite business records. Every local operation checks
the authenticated role; technicians see their own inspections and notifications,
active assets only, and cannot manage accounts/assets or review inspections.
Committed identifiers reject different evidence and foreign ownership. Submission
and ADMIN notification, and review and technician notification, each commit in one
SQLite transaction. Captured photos are copied privately before submission and
remain referenced after logout/restart/review. Submitted demo photos cannot be
discarded from the local drafts screen.

The existing real native integrations remain in use. GPS is optional only for
demo: absent location is clearly displayed; partial/invalid location is rejected.
No random coordinates, fake scan results, simulated camera capture or fake
biometric success were added. SQLite/files are not application-encrypted; Android
app isolation and disabled backups apply. Real device behavior is still pending.

The demo has its own Android package ID/label, database, secure keys and photo
namespace. The same Dart define selects the Android package, preventing a demo
installation from replacing the original full-stack app. A permanent Demo Mode
banner identifies local records. Server diagnostics/sync, Firebase setup,
maintenance workflow and push actions are hidden in demo. Local in-app events are
sufficient. The maintenance-required inspection flag remains available.

## Verification evidence and constraints

Installed Flutter 3.50.2 / Dart 3.14.2 and existing dependencies were reused. No
packages/global development tools were installed, upgraded or removed.

The restricted runner initially denied writes to the shared SDK cache. Ignored
APFS copy-on-write snapshots under `.tooling/flutter` and `.tooling/gradle` let
normal tooling use project-contained caches without changing shared SDK/Gradle
files. Per-command XDG_CONFIG_HOME and analytics suppression kept tool state in
the repository. No shell/global environment configuration was modified.

`flutter analyze --no-pub` and Dart format checks run normally using that snapshot.
The standard test runner and Gradle both require local sockets forbidden by this
sandbox. The test command is therefore recorded as blocked, not passed. A
headless Flutter engine can execute tests with VM service/networking disabled.
Temporary bootstraps used the installed test framework and ran each test file in
a separate process, serially. SQLite and private-file assertions used real
repository-independent temporary directories. Native/session fixtures remained
mocked or in memory. The final per-file run passed 100 tests; demo startup also
passed two checks with `APP_MODE=demo`. An earlier aggregate-process attempt
caused shared static state between test files and was stopped; it is not a pass.

A fixture retaining a closed SQLite connection after reopening was fixed. A
subsequent role-isolation review added a foreign submission-ID regression; the
focused demo suite passed again. Temporary headless bootstraps/logs are ignored
under `mobile/build/headless/`. Android manifest XML parses and the packaging
script compiles, but those checks do not validate an Android binary.

The APK attempt used debug signing/ARM64/demo/no-pub and the existing Android
configuration. Gradle failed in approximately two seconds with:

```text
Could not create service of type FileLockContentionHandler
java.net.SocketException: Operation not permitted
```

No build retry, emulator, connected phone, ADB reverse, USB debugging, backend
server, Docker repair or storage cleanup was attempted. Free space started at
23 GiB and is approximately 21 GiB after project-contained test/tool artifacts.
No Keychain files or credential stores were accessed, no security commands were
executed, and no system settings or unrelated caches were modified. No authentication or system-permission prompt occurred.

## How to finish APK delivery

Use a host that permits normal Flutter/Gradle IPC, or connect GitHub so the
prepared workflow can verify and build remotely. This is the remaining external
execution prerequisite; the absence of a phone is not a blocker.

```sh
cd /Users/grootan/Documents/Flutter/AssetCare/mobile
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze
flutter test --concurrency=1
flutter test --concurrency=1 --dart-define=APP_MODE=demo test/demo_startup_test.dart
df -h .
flutter build apk --debug --target-platform android-arm64 --dart-define=APP_MODE=demo
python3 tool/package_apk.py --mode demo
open /Users/grootan/Documents/Flutter/AssetCare/mobile/build/app/outputs/flutter-apk
```

Expected APK after success:
`/Users/grootan/Documents/Flutter/AssetCare/mobile/build/app/outputs/flutter-apk/app-debug.apk`.
**That file does not exist at this checkpoint.** `package_apk.py` verifies actual
identity/version, ARM64 ABI, debug mode, compatibility and signing with installed
Android tools, then packages a named APK, metadata and SHA-256. No production
release signing is introduced. The workflow runs standard checks before the
build and uploads a commit-specific artifact retained for 14 days. Its source
configuration has not yet run remotely.

## Credentials, installation and phone acceptance

Demo ADMIN: **admin@assetcare.demo / DemoAdmin@123**. These intentionally public
learning credentials are displayed in demo login and are unrelated to the server
administrator. ADMIN creates technicians locally and issues their one-time codes;
technicians choose their own six-digit PIN. One current technician registration
is retained in the shared app; another technician activation replaces it, and
switching back requires a new ADMIN code. All business records remain intact.

Transfer only the verified new APK via Google Drive or a successful matching
GitHub Actions artifact. Extract artifact ZIPs before transferring. Install on the
Vivo with Android's normal install prompts; no Mac/USB/server connection is needed.
The complete airplane-mode workflow, role-switch/restart/photo/review checklist is
in [demo-mode.md](demo-mode.md). **Every physical checklist item remains pending**
until the user verifies it. A passing automated test is not physical acceptance.

## Git and progress

The original branch, commits, untracked pause checkpoint and full-stack report
were preserved. The old checkpoint is archived under docs/checkpoints. Source,
workflow and documentation changes are reviewed before targeted staging. APKs,
SQLite/sidecars, private photos, local settings, keys and tooling/build outputs are
ignored. A secret scan checks eligible source/history without printing values.
No main merge or force push is authorized or performed.

Source and workflow commits are `24db598` and `4af1a84`. A normal feature-branch
push failed with `Could not resolve host: github.com`; no credential helper or
prompt was used and no global Git configuration was changed. Documentation is
committed locally after recording that failure. No repeated push or main merge
was attempted.

Git delivery status is recorded in [implementation-checkpoint.md](implementation-checkpoint.md),
including local hashes and the latest normal push result. Shell GitHub DNS access
failed and no GitHub connection has been confirmed. Local source work does not
claim remote CI success.

Current milestone estimates (not checklist acceptance): full-stack implementation
86% (unchanged external acceptance gaps); standalone demo implementation about
90%; APK delivery 35% (configuration prepared, binary absent); GitHub readiness
about 65% (source/workflow ready, remote delivery blocked). Overall standalone
delivery is approximately 75%, with acceptance withheld for the APK and phone.
After host/remote execution is available, allow roughly 30–60 minutes for standard
verification, one successful build, artifact checks and delivery; phone acceptance
is a separate user step. No reliable completion time is possible while the host
restriction remains.
