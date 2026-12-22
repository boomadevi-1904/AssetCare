# AssetCare final standalone demo closure report

**Standalone demo: complete and user-accepted. GitHub delivery: blocked.**
Version **0.3.0+3**, application **com.assetcare.assetcare.demo**. The existing APK
was built, installed and manually tested by the user. The user reports **28/28
physical checks passed**, including the complete workflow in airplane mode.
Codex independently inspected the APK file and signature; it did not independently
perform the phone tests. No feature, dependency or application source was changed
and no APK was rebuilt during this documentation-only closure.

## Final acceptance and attribution

| Check | Final result | Evidence source |
| --- | --- | --- |
| Flutter analysis | Passed | User's final normal-Terminal result |
| Standard Flutter tests | 101 passed, 1 skipped | User's final normal-Terminal summary |
| Android demo APK build | Successful; 159.2 seconds | User report; existing APK independently verified |
| APK downloaded / installed | Passed | User-performed Vivo acceptance |
| Physical standalone workflow | 28/28 passed | Complete user report in physical-device-testing.md |
| Airplane-mode workflow | Passed without backend | User-performed acceptance |
| Existing APK metadata/checksum/debug signature | Independently verified | Codex read-only local Android tools and SHA-256 |
| GitHub remote HEAD / latest Actions | Unverified | Connectivity failures described below |

The full 28-item acceptance report is
[physical-device-testing.md](physical-device-testing.md). It is neither a new
Codex hardware test run nor evidence of unlisted physical negative-case tests.
Exact Vivo model/OS and a separate test timestamp were not provided.

The skipped standard-suite test is the source-gated demo widget test
`demo starts offline, labels mode and opens local admin dashboard` in
`mobile/test/demo_startup_test.dart` (`skip: !AppMode.demo`). It is expected to be
skipped when the suite uses default fullstack mode. Source confirms this explicit
skip; the final per-test Terminal log was not supplied. Its explicit future test
command is `flutter test --concurrency=1 --dart-define=APP_MODE=demo test/demo_startup_test.dart`.
No new run of that command is claimed. Historical Codex verification of 100 serial
headless tests and two demo-defined startup checks remains separate evidence.

## Preserved and verified final APK

```text
/Users/grootan/Documents/Flutter/AssetCare/mobile/build/app/outputs/flutter-apk/app-debug.apk
```

| Field | Verified value |
| --- | --- |
| Filename | app-debug.apk |
| Label | AssetCare Demo |
| Application ID | com.assetcare.assetcare.demo |
| Version name / code | 0.3.0 / 3 |
| Exact size | 122,021,853 bytes |
| Binary / decimal size | 116.369 MiB / 122.022 MB |
| User-reported rounded size | 116 MB |
| Minimum / target / compile API | 24 / 36 / 37 |
| Build mode | Debuggable |
| Flutter runtime ABI | arm64-v8a; lib/arm64-v8a/libflutter.so exists |
| Additional native directories | armeabi-v7a and x86_64 plugin libraries; no Flutter engine there |
| Signature | Valid APK signature scheme v2; one signer |
| Signer DN | C=US, O=Android, CN=Android Debug |
| Native Firebase initializer | FirebaseInitProvider android:enabled=false in compiled manifest |

APK SHA-256:

```text
965f001dd8c024567eb79d756494243571d8b4be034c2d13edc5378c1085e617
```

Signer certificate SHA-256 (public certificate fingerprint, not a private key):

```text
94d21b77e1689c3b3bcc0750b3f3579a745693cc1d99c7146055f2588818a8e9
```

Codex used the existing Android build-tools 36.0.0 `aapt dump badging`, `aapt dump
xmltree`, `apksigner verify --verbose --print-certs`, Python SHA-256 and ZIP listing.
No signing/key-generation operation occurred. The accepted file remains at its
original path; no duplicate binary, cache cleanup or rebuild was needed. ARM64
Android API 24/7.0 or later is the runtime requirement; success on every device is
not implied by minimum SDK or bundled plugin ABI directories. Actual device
acceptance is the user's reported Vivo result.

The last implementation commit before this closure is
`3c4895744e631d76b393b7e05e50978f9fa5c930` (Base64 Gradle script correction).
The tree was clean at closure start. No binary-embedded Git commit stamp was
asserted; the artifact was supplied/identified by the user and its final checksum
was measured independently. Documentation commits do not change that executable.

## Completed application scope

ADMIN can log in, view real local dashboard statistics, create/manage technicians,
issue activation/reset codes, manage assets/QR codes, view inspection photos and
approve or reject inspections. Technicians activate with phone/code, set a
six-digit PIN, log in with PIN, optionally unlock an existing session with real
biometrics, browse/scan assets, capture photos/GPS when available, submit locally,
view history/status and read persistent in-app notifications. Missing GPS is
explicitly represented and does not prevent a demo inspection. Records/photos
persist through restart and role switching. The listed physical checks are all
accepted by the user; remaining lifecycle controls also retain their automated
implementation evidence without inventing extra physical passes.

The installed demo needs no server, PostgreSQL, MinIO, Docker, Firebase, internet,
USB connection or Mac. The green/white Material UI and existing native integrations
are retained, with a visible Demo Mode label and hidden server-only actions.

## Architecture and data

`APP_MODE=demo` selects the existing screens/Provider state with `DemoGateway` and
a local submission adapter. SQLite `assetcare-demo-v1.db` stores the shared local
business records, seeded once. Photos are persisted in the application-private
`demo-inspections/<owner>/<submission>/` tree. Android secure storage uses separate
`assetcare.demo.*` keys for local authentication/device data. Local sessions are
opaque credentials, not server-issued JWTs. No environment-provisioned technician
or fake native success is introduced.

Role/owner checks protect local mutations and access to history/photos/notifications.
Submission plus ADMIN notification, and review plus technician notification, use
SQLite transactions. Stable identifiers and private-photo checksums preserve
retry identity. Full-stack mode remains the default separate package
`com.assetcare.assetcare`, with its original SQLite/cache/photo/secure-key scope.
Existing Express/PostgreSQL/MinIO/Firebase/sync implementations remain preserved.
See [demo-mode.md](demo-mode.md) and the README architecture diagram.

## Credentials, transfer and screenshots

Demo-only ADMIN: **admin@assetcare.demo / DemoAdmin@123**. These are intentionally
public learning credentials and are not the original server administrator's
password. ADMIN creates technicians inside the app; the technician uses a local
activation code and chooses a PIN. No default technician PIN is documented.

Transfer the accepted APK through a trusted private Google Drive/file transfer;
on the Vivo open it and follow Android's normal installation prompts. No USB
or Mac connection is needed. A future GitHub artifact must first be verified as
belonging to a successful matching run and commit. Open the local folder with:

```sh
open /Users/grootan/Documents/Flutter/AssetCare/mobile/build/app/outputs/flutter-apk
```

Screenshot instructions are in [README.md](../README.md#screenshots). No screenshots
were generated or submitted as acceptance evidence during closure. Use sample
records and sanitized UI images only; raw private inspection photos, identifiers,
activation codes, PINs and exact GPS/company information do not belong in Git.

## GitHub delivery and remaining blocker

- Repository: https://github.com/boomadevi-1904/AssetCare.git
- Branch: feat/complete-assetcare-mvp; no main merge or force push.
- Closure-start HEAD: 3c4895744e631d76b393b7e05e50978f9fa5c930.
- Cached upstream: 7e70e2695cd26d3ccbab97a8014dd92a7bfc4bd4; seven local commits
  ahead at closure start. This cached ref is not a freshly verified remote HEAD.
- Connectivity probe: `curl --head --max-time 15 --silent --show-error https://github.com`
  returned `curl: (6) Could not resolve host: github.com`.
- Read-only public GitHub API/branch/Actions lookups were inaccessible through the
  available web tool. Remote commit and latest Actions status cannot be verified.
- Git reports credential helper osxkeychain. That setting was read, not changed;
  the helper was not invoked and no Keychain/credential files were accessed.
  GH_TOKEN/GITHUB_TOKEN were not set (presence only checked, no values printed).
- No push or authentication was attempted during this closure because connectivity
  failed and the available credential helper conflicts with the no-Keychain rule.
  This is not a new authentication failure or a successful publication claim.
- All local implementation and final documentation commits are preserved. Use
  `git log -1 --oneline` for the final closure commit; the final user-facing report
  includes its actual hash after committing. No automatic main merge is allowed.

Existing Actions definitions remain preserved, not newly verified. One known
optional CI packaging limitation was found by reading `mobile/tool/package_apk.py`:
it asserts the entire archive has exactly arm64-v8a native code. This valid APK
also has other-ABI plugin libraries, so that helper would reject it. The helper
was not run, the accepted APK was verified directly, and no source/workflow change
was made under documentation-only scope. Future artifact CI must verify/fix that
packaging assumption separately if it produces the same library layout; a current
green demo artifact is not claimed. This does not affect the installed APK.

Remaining work is external GitHub publication/remote status verification and any
separately scoped CI packaging adjustment. It is not unfinished demo application
implementation or physical acceptance. No time estimate is asserted for restoring
connectivity/authentication under these safety constraints.

## Closure checks and limitations

Documentation changes are reviewed with Git diff checks and local link checks;
secret/ignore review excludes APKs, databases/sidecars, captured/private photos,
keys and local credentials. No code/tests/dependencies/workflows are changed.
Existing APK checksum, byte count and modification time are checked again after
closure to confirm preservation. Free storage was approximately 15 GiB at start and 16 GiB at final check;
no cleanup is needed or performed. No Keychain/security commands, helper changes,
sudo, system/proxy/DNS/certificate changes, global tool installs, Docker/database
operations or device/emulator sessions were performed by Codex.

The demo is debug-signed with public ADMIN credentials, one current technician
registration, and app-private but application-unencrypted SQLite/photo data.
Clearing app storage or uninstalling removes demo data; multi-phone data sync is
not provided. Production release signing, backend deployment/recovery, real
Firebase push and advanced background sync remain outside the agreed learning
scope, not pending acceptance criteria. The existing full-stack report is archived
at [checkpoints/fullstack-report-pre-demo-2026-12-22.md](checkpoints/fullstack-report-pre-demo-2026-12-22.md).

**Final scope status: standalone demo software, APK delivery and the supplied
28-item physical acceptance are complete. Local documentation closure is complete;
GitHub source publication and current remote CI verification remain blocked.**
