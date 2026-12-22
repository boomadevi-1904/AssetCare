# AssetCare standalone demo

Version 0.3.0+3. Android demo mode is selected explicitly with
`--dart-define=APP_MODE=demo`. The existing accepted APK needs no rebuild;
future reproduction commands are documented below.

No phone, emulator, USB debugging, ADB reverse, backend, Docker, PostgreSQL,
MinIO, Firebase configuration or internet connection is needed to use the installed
application. A development build still requires the existing Flutter/Android/Gradle
toolchain and a host that allows normal Gradle IPC. Do not confuse the build host
requirement with application connectivity.

**Delivery status: complete for the standalone demo.** The user built and installed
version 0.3.0+3 on a Vivo phone and reports **28/28 physical checks passed**, including
a complete airplane-mode workflow. Analysis passed; standard tests were **101
passed, 1 skipped** (user-reported). Codex verified the existing APK metadata,
checksum and debug signature without rebuilding or independently retesting the
phone. See the [28-item acceptance report](physical-device-testing.md) and
[final report](final-project-report.md). Only GitHub source publication/current
Actions verification remains blocked by the closure environment.

## Demo login and onboarding

| Account | Credentials |
| --- | --- |
| Administrator | `admin@assetcare.demo` / `DemoAdmin@123` |
| Technician | Create locally as ADMIN, issue an activation code, activate with the same international phone number and code, then choose and confirm six PIN digits. There is no pre-provisioned technician or default PIN. |

These public administrator credentials belong only to this learning demo. They
are unrelated to the existing full-stack administrator. The login screen also
shows them when built in demo mode.

1. Choose Admin Login. Open Technicians, Add Technician; enter a name and phone
   such as `+919876543210` (sample identity, no SMS is sent).
2. Open the technician, Generate Activation Code, confirm with `DemoAdmin@123`.
   Record the displayed six digits before closing the dialog. Codes expire after
   24 hours and are single use. Issuing a new code invalidates the old device/PIN.
3. Logout via Profile. Choose Technician Login, enter the phone and code, Verify,
   then set and confirm your own six-digit PIN. No environment provisioning exists.
4. Later logins use that PIN on the registered app installation. Optional biometric
   unlock is offered in Profile only after successful real device authentication.
5. Forgot PIN: ADMIN uses Reset PIN and communicates the new code. In Technician
   Login choose Enter activation/reset code, verify and choose a new PIN.
6. Deactivation invalidates access. Reactivation requires a newly generated code.
   Five incorrect PIN attempts cause a persistent five-minute local lockout;
   ADMIN can Unlock Account after confirming the demo administrator password.

One current technician registration is retained by the shared app, matching the
existing onboarding UI. ADMIN and that technician can switch roles without losing
business data. Activating another technician replaces the current local login
registration; switching back then needs a newly issued activation code. This is a
single-installation learning demo, not account synchronization between phones.

## Implemented features

- Green/white Material UI and a persistent Demo Mode banner.
- Actual SQLite-backed ADMIN/technician dashboard counts.
- Technician creation/editing, activation codes, PIN setup/login/reset, lockout,
  local device registration, activation/deactivation and optional real biometrics.
- Three one-time seeded assets: AC-DEMO-001, AC-DEMO-002 and AC-DEMO-003.
  Add/edit/deactivate/reactivate assets; immutable codes and QR previews.
- Existing real camera QR scanner resolves codes from SQLite. Asset browsing also
  starts inspections without scanning. No simulated native success is introduced.
- Capture 1–3 private JPEG/PNG photos; condition, remarks, maintenance flag,
  incomplete drafts, review and local submission with stable identifiers.
- Request actual foreground GPS on demand. When unavailable or denied, the UI
  displays its status and allows demo submission with null/absent GPS fields.
  Partial or invalid coordinates are rejected. Coordinates are never fabricated.
- ADMIN lists submitted inspections/photos and approves or rejects pending
  inspections. Rejection needs at least 10 characters. Original evidence is retained.
- Technician history and persistent approval/rejection notifications update from
  the same SQLite records. Refresh the list after returning to it if necessary.
- In-app notifications are persistent and owner-scoped, with read/read-all actions.
  They do not depend on Android notification permission or Firebase push.
- Logout, lock, restart and role changes retain business records and submitted
  photos. Submitted demo evidence cannot be discarded from the draft screen.

Advanced maintenance, server diagnostics, server synchronization, Firebase push
setup and enterprise reporting are hidden/deferred for demo. The maintenance flag
and related counts remain available without a maintenance workflow.

## Architecture and isolation

```mermaid
flowchart LR
    UI[Existing Flutter screens and Provider] --> Mode{APP_MODE}
    Mode -->|demo| Local[DemoGateway and local submission adapter]
    Local --> DB[(assetcare-demo-v1.db)]
    Local --> Photos[Application-private demo-inspections files]
    Local --> Auth[Android secure storage: demo keys]
    Mode -->|fullstack default| API[Existing Dio / Express API]
    API --> Servers[Existing PostgreSQL and MinIO]
```

`DemoGateway` adapts the existing screen/API contracts locally. None of its requests
are delegated to Dio. Demo composition also installs a defensive network rejection
interceptor. Local-only submission commits the inspection and ADMIN notification
in one SQLite transaction; review and technician notification are also atomic.
Retries reconcile by submission identifier; changed evidence or another owner
cannot reuse a committed identifier. Photos are persisted before submission, then
referenced by their validated filename and SHA-256 checksum.

`DemoDatabase` creates its own schema and seeds three assets in SQLite's initial
creation transaction. Reopening the database never reseeds deleted/deactivated
sample data. No credentials are stored in ordinary SQLite. Salted demo PIN
verifiers, activation/grant/device credentials and opaque local sessions live in
Android `flutter_secure_storage`; PINs are not persisted in plaintext and no JWT
is minted or required. This local demo authentication is deliberately separate
from the existing server authentication/security model.

| Data | Demo | Full-stack |
| --- | --- | --- |
| Android application ID | `com.assetcare.assetcare.demo` | `com.assetcare.assetcare` |
| SQLite database | `assetcare-demo-v1.db` | Existing `assetcare-v1.db` |
| Persistent photos | `demo-inspections/<owner>/<submission>/` | Existing `inspections/<owner>/<submission>/` |
| Secure keys | `assetcare.demo.*` | Existing session/registration keys |
| Network and Firebase | Not initialized; native Firebase initializer disabled | Existing optional services preserved |

Demo ADMIN and technician share business records but data access checks use the
current locally authenticated role and inspection/notification owner. Caches and
drafts retain their existing owner/role scope. SQLite and photo files are not
application-encrypted; Android private storage and disabled backups provide the
usual app isolation. Uninstalling or clearing application storage removes demo data.

The Android Gradle configuration reads the same encoded `APP_MODE=demo` define
that Flutter compiles, selects the separate package ID/label and disables native
Firebase initialization. There is no flavor argument. Full-stack remains the
default when APP_MODE is omitted. Existing backend code, schemas, migrations and
native integrations are preserved.

## Automated checks and building

The accepted APK already exists and must be preserved. The following commands
are for a future intentional rebuild only; a build writes the same APK path.
No tests or builds were repeated during documentation closure. With the existing
toolchain on a normal development host:

```sh
cd mobile
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze
flutter test --concurrency=1
flutter test --concurrency=1 --dart-define=APP_MODE=demo test/demo_startup_test.dart
# Check free storage before the build; pause below 5 GiB and warn below 8 GiB.
df -h .
flutter build apk --debug --target-platform android-arm64 --dart-define=APP_MODE=demo
```

The existing accepted APK is:

```text
/Users/grootan/Documents/Flutter/AssetCare/mobile/build/app/outputs/flutter-apk/app-debug.apk
```

| Independently verified binary metadata | Value |
| --- | --- |
| Label / application ID | AssetCare Demo / `com.assetcare.assetcare.demo` |
| Version | `0.3.0+3` (version name 0.3.0, code 3) |
| Size | 122,021,853 bytes; 116.369 MiB; 122.022 decimal MB |
| Minimum / target / compile SDK | 24 / 36 / 37 |
| Build and signature | Debuggable; Android Debug certificate; signature scheme v2 valid |
| Flutter runtime | `lib/arm64-v8a/libflutter.so` |
| Other native directories | `armeabi-v7a` and `x86_64` contain plugin libraries, not Flutter engines |
| Native Firebase initializer | `FirebaseInitProvider` has `android:enabled=false` in the compiled manifest |

The runtime targets ARM64 Android API 24/Android 7.0 or later. The APK archive
contains additional ABI plugin libraries, so it is not accurate to call it an
ARM64-only archive or promise it runs on all listed ABIs.

SHA-256 of the preserved APK:

```text
965f001dd8c024567eb79d756494243571d8b4be034c2d13edc5378c1085e617
```

The user reported a 116 MB rounded size and 159.2-second build duration. The exact
byte count/checksum above were independently measured; build duration was not.
Open the folder or verify the existing file without rebuilding:

```sh
open /Users/grootan/Documents/Flutter/AssetCare/mobile/build/app/outputs/flutter-apk
shasum -a 256 /Users/grootan/Documents/Flutter/AssetCare/mobile/build/app/outputs/flutter-apk/app-debug.apk
"$HOME/Library/Android/sdk/build-tools/36.0.0/aapt" dump badging /Users/grootan/Documents/Flutter/AssetCare/mobile/build/app/outputs/flutter-apk/app-debug.apk
"$HOME/Library/Android/sdk/build-tools/36.0.0/apksigner" verify --verbose --print-certs /Users/grootan/Documents/Flutter/AssetCare/mobile/build/app/outputs/flutter-apk/app-debug.apk
```

The Android workflow defines analysis/tests, a demo build and a commit-specific
artifact retained for 14 days. It now also runs ten Python packaging regressions.
The packager verifies `arm64-v8a` is advertised and a nonempty ARM64 Flutter engine
exists in the ZIP, while allowing native plugin libraries for other ABIs. It
records both `nativeAbis` and `flutterEngineAbis` in build-info.json; this avoids
mistaking extra plugin ABIs for a missing ARM64-compatible runtime.

Local verification during the CI continuation succeeded using the existing APK:

```sh
python3 -m unittest discover -s tool/tests -v
python3 tool/package_apk.py --mode demo
```

Ten tests passed, and packaging verified the actual identity/version/SDK/signature
and SHA-256 without rebuilding or changing the original APK. Local packaged output
is ignored under build/distribution. It is not a GitHub Actions artifact, and its
metadata honestly records the source commit/dirty state at packaging time.
Current remote logs/status and a downloadable Actions artifact still require a
working GitHub tool connection or permitted network/authentication route.

## Transfer and install on Vivo

The user has already downloaded, installed and accepted this APK. For another
installation, transfer that same verified file through your private Google Drive
or another trusted route. A future GitHub artifact must first have a verified
successful run and matching commit. On the phone, download the
APK, open it in the file manager and follow Android's installation prompts. If
Android asks to permit installation from that source, grant it only to the app you
are using for this verified transfer. The demo package can coexist with the old
full-stack package; do not uninstall or clear the old application to test it.
No USB debugging, USB cable or Mac connection is required.

## Physical acceptance and further checks

**28/28 passed on the user's Vivo phone**, as reported by the user. The exact list
is in [physical-device-testing.md](physical-device-testing.md); Codex did not
independently operate the phone. The whole workflow passed in airplane mode.
The test includes GPS capture **or unavailable handling**, so it does not claim
both branches were separately exercised. No extra reset, permission-denial,
lockout, multiple-device or full-stack live-server physical passes are inferred.

For a later regression check, repeat the same 28 items with sample data. Optional
negative cases (permission denial, invalid/expired code, wrong PIN/lockout,
biometric cancellation and resetting a PIN) can be tested separately if desired;
they are not prerequisites newly added to this accepted demo.

## Automated results and evidence attribution

| Check | Result | Evidence |
| --- | --- | --- |
| Flutter analysis | Passed | User's final Terminal result |
| Standard Flutter tests | 101 passed, 1 skipped | User's final Terminal summary |
| APK generation | Successful in 159.2 seconds | User report; existing APK independently inspected |
| Physical offline acceptance | 28/28 passed | User report, linked above |
| APK identity/checksum/signing/compiled Firebase disable flag | Verified | Codex read-only aapt, apksigner, SHA-256 and ZIP inspection |

The expected skipped test is
`demo starts offline, labels mode and opens local admin dashboard` in
`mobile/test/demo_startup_test.dart`. Source sets `skip: !AppMode.demo`; the default
standard test run uses fullstack mode, so this demo-specific widget test is
intentionally skipped. Its classification is confirmed from source; a new
per-test Terminal log was not supplied. The demo-defined command shown above runs
it explicitly. Earlier Codex headless evidence (100 serial tests and two
APP_MODE=demo startup checks) remains historical evidence, separate from the
user's final standard-runner results. No latest demo-defined rerun is fabricated.

## Limitations, screenshots and closure

This is a debug-signed, single-installation learning demo with public demo ADMIN
credentials, one current technician registration and app-private unencrypted
SQLite/photo files. It does not synchronize data between phones. Uninstalling or
clearing app storage removes its local records. Full-stack mode remains preserved;
backend deployment, production signing, Firebase delivery and advanced sync are
outside scope. The standalone APK and accepted workflows are complete.

For screenshots, follow the README instructions: use sample data, transfer only
sanitized UI screenshots into `docs/screenshots/`, and omit raw private photos,
PINs/codes and identifying/GPS/company information. No screenshot evidence was
created or independently reviewed during this closure.

The user reports pre-existing commits are pushed, Backend CI/Flutter CI passed
and Android CI failed. The new packaging fix is verified locally but not pushed
from this session: shell DNS fails and GitHub repository tools are not exposed,
even though its connection is installed. Remote failed-run logs, current checks,
PR/issue/branch state and Actions artifact URLs cannot yet be inspected. The
configured osxkeychain helper is not invoked or changed. The accepted APK and
local commits are preserved; no merge or branch deletion is attempted without
verified remote checks and ancestry.
