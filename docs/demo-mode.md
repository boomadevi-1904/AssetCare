# AssetCare standalone demo

Version 0.3.0+3. Android demo mode is selected explicitly:

```sh
cd mobile
flutter build apk --debug --target-platform android-arm64 --dart-define=APP_MODE=demo
```

No phone, emulator, USB debugging, ADB reverse, backend, Docker, PostgreSQL,
MinIO, Firebase configuration or internet connection is needed to use the installed
application. A development build still requires the existing Flutter/Android/Gradle
toolchain and a host that allows normal Gradle IPC. Do not confuse the build host
requirement with application connectivity.

**Current delivery status:** source and automated local workflow checks are
available; the APK has not been generated. This execution sandbox denies Gradle's
file-lock socket and the standard Flutter test harness's loopback socket.
See [current checkpoint](implementation-checkpoint.md) and
[final report](final-project-report.md) for actual verification and Git status.
Do not transfer an older full-stack APK as a standalone demo.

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

On an unrestricted development host with the installed dependencies:

```sh
cd mobile
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze
flutter test --concurrency=1
flutter test --concurrency=1 --dart-define=APP_MODE=demo test/demo_startup_test.dart
# Check free storage before the build; pause below 5 GiB and warn below 8 GiB.
df -h .
flutter build apk --debug --target-platform android-arm64 --dart-define=APP_MODE=demo
python3 tool/package_apk.py --mode demo
```

The package tool requires an existing APK, uses the installed aapt/apksigner to
verify actual package ID/version, min SDK, ARM64-only ABI, debuggable mode and debug
certificate, then writes metadata/checksum and a named artifact. No production
release signing is configured. It does not build or install anything.

Expected output **after a successful build**:

```text
/Users/grootan/Documents/Flutter/AssetCare/mobile/build/app/outputs/flutter-apk/app-debug.apk
```

Open the containing folder after it exists:

```sh
open /Users/grootan/Documents/Flutter/AssetCare/mobile/build/app/outputs/flutter-apk
```

The build/distribution directory then holds a named APK, SHA256SUMS.txt,
build-info.json, apk-metadata.txt and signing-info.txt. The APK is intended for
ARM64 Android phones with Android 7.0/API 24 or later. Exact APK target SDK, size,
signature and checksum must be read from the built artifact, not guessed.

The updated Android workflow builds the same demo on the feature branch/main,
a pull request to main, or workflow_dispatch. It runs standard checks before
building and uploads `AssetCare-demo-debug-arm64-<commit>` for 14 days. A workflow
definition is not evidence of a successful run. Verify the commit and green run,
download its artifact ZIP and extract the APK before transferring it.

## Transfer and install on Vivo

After a verified APK is available, upload that exact file to your private Google
Drive or download the verified GitHub Actions artifact. On the phone, download the
APK, open it in the file manager and follow Android's installation prompts. If
Android asks to permit installation from that source, grant it only to the app you
are using for this verified transfer. The demo package can coexist with the old
full-stack package; do not uninstall or clear the old application to test it.
No USB debugging, USB cable or Mac connection is required.

## Manual offline phone checklist — all physical acceptance pending

Use only sample/demo identities and photos. Start with Wi-Fi and mobile data off;
keep them off throughout the workflow. A fresh demo installation is separate from
any existing full-stack installation.

- [ ] Fresh installation opens in airplane mode with Demo Mode visible and no server/Firebase error.
- [ ] ADMIN logs in with the documented demo credential; dashboard shows three initial active assets.
- [ ] Create a technician and issue a code; invalid code and mismatched PIN show validation errors.
- [ ] Logout; activate with phone/code; set a PIN; logout and log in with that PIN.
- [ ] Enable biometrics only if the phone supports/enrolls them; verify real success and cancellation/PIN fallback.
- [ ] ADMIN adds/edits/deactivates/reactivates an asset and displays its QR. Technician cannot edit assets or manage technicians.
- [ ] Scan a displayed/printed AssetCare QR using the real phone camera; verify local lookup. Invalid/unavailable QR shows an error.
- [ ] Browse an asset and capture a real inspection photo; verify camera denial/cancellation produces an honest error.
- [ ] Capture actual GPS if available; separately deny/disable GPS, confirm unavailable status, and submit without invented coordinates.
- [ ] Choose condition, add remarks, toggle maintenance, save/reopen a draft, review evidence and submit locally.
- [ ] Force-close and reopen the app (do not clear data); PIN login shows history and the captured photo.
- [ ] Switch to ADMIN; see the same inspection/photo; approve one and reject a second with a reason.
- [ ] Return as technician; refresh History/Notifications and verify both decisions, reason, read/read-all and photo persistence.
- [ ] Reset PIN through ADMIN; confirm the old device/PIN is refused and the new code/PIN works. Test deactivate/reactivate.
- [ ] Restart the phone; confirm technicians, assets, inspection photos, reviews and notifications remain.
- [ ] Existing full-stack app data is unchanged, and demo data does not appear in that app.

## Actual evidence and limitations

As of this checkpoint: clean Flutter analysis and format checks; 100 automated
unit/widget/SQLite/filesystem tests passed serially through the installed headless
Flutter engine, plus two demo-defined startup checks. Temporary headless bootstraps
and logs are in ignored `mobile/build/headless/`. These are real assertions using
real temporary SQLite/files, with memory secure storage and mocked native/network
fixtures. An initial aggregate-process run was stopped because test files require
separate processes; the final per-file serial run passed. Standard `flutter test`
is still blocked by this sandbox's loopback socket restriction.

The APK attempt failed before compilation because Gradle cannot create its local
file-lock socket in this sandbox. No APK exists, and no APK checksum/signature or
physical-device success is claimed. Android Gradle/manifest changes therefore
still need an actual Android build. GitHub shell networking fails DNS resolution;
no stored credentials were accessed. Camera, scanner, GPS, biometrics, Android
secure-storage behavior and installation acceptance remain for the real Vivo phone.
