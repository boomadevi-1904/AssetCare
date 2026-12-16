# Day 3 implementation and verification report

Date: 2026-12-16. The requested Day 3 software acceptance continuation is
implemented: crash-orphan cleanup, confirmed-revocation/local-removal UX,
independent-transaction races and additional mocked UI/native/security coverage.
Physical Android acceptance remains pending because V2225 is disconnected.
No commit or push made. The acceptance-continuation section below supersedes
historical test/build numbers retained elsewhere in this report.

## 1. Completion summary

Implemented additive onboarding/device/session schema, ADMIN technician APIs,
activation grants, device-scoped PIN authentication, persisted lockout, immediate
session revocation, interactive admin bootstrap/recovery, Flutter role selection,
technician activation/PIN screens, management screens, optional local biometric
unlock, native permission/camera/location services, QR scanning and private
inspection preparation. Existing ADMIN access, assets, health/readiness and
private MinIO operations were checked and preserved.

## 2. Completed and incomplete scope

| Phase | Implemented and checked | Remaining acceptance work |
| --- | --- | --- |
| A | Additive migration, technician service/API, bootstrap/recovery, env-account removal | Interactive bootstrap/recovery password UX on a fresh installation not manually exercised |
| B | Activation/PIN/device/session services, lockout/reset/revoke, live API workflow | Independent-transaction challenge/setup/replacement/PIN races completed; deployment review remains outside localhost learning scope |
| C | Role selection, activation/PIN/registered login, technician list/forms/details/actions, real overview | Requested mocked management/authentication/action coverage completed; real device workflow pending |
| D | Native dependencies/config, scanner/manual lookup, camera/private storage, GPS, biometric gate | Actual Android hardware/lifecycle/permission acceptance pending; requested mocked error paths covered |
| E | User/scope-owned preparation, regression tests, audit/review/docs/builds | Crash-orphan reconciliation completed and tested; physical process-death acceptance pending |

Confirmed terminal device/account responses now remove local credentials and
obsolete biometric preferences, retire known owned pending-camera state, drop
protected caches and require fresh ADMIN activation. The PIN screen also offers
confirmed local-only removal with an explicit remote-revocation warning. Secure
cleanup failures block reactivation until retry succeeds. Network failures and
ordinary expiry/incorrect PIN do not erase the registration.

Remaining manual acceptance: Android camera/QR/GPS/biometrics, Settings/lifecycle
and process-death behavior; interactive bootstrap/recovery on a fresh installation
was not exercised. Enrollment remains available from Profile rather than an
automatic post-PIN offer. Advanced server-authenticated biometric login remains
intentionally deferred; local_auth never mints tokens.

## 3–4. Structure and files

Full changed/new file inventory: [day3-files.txt](day3-files.txt).

```text
backend/
  prisma/schema.prisma
  prisma/migrations/20261216000100_technician_onboarding/migration.sql
  src/controllers/technician.controller.js
  src/routes/technician.routes.js
  src/services/{auth,session,technician,technician-auth}.service.js
  src/utils/technician-validation.js
  scripts/{admin,terminal,verify-day3}.js
  test/technician-validation.test.js
  test/integration/day3.test.js
mobile/lib/
  core/native/{native_services,draft_storage,draft_storage_io,draft_storage_stub}.dart
  features/auth/screens/role_screen.dart
  features/auth/services/registration_store.dart
  features/technicians/{technicians_screen,technician_overview}.dart
  features/scanner/{qr_parser,scanner_screen}.dart
  features/preparation/{preparation_provider,preparation_screen}.dart
mobile/test/{day3_test,day3_widget_test}.dart
docs/{authentication,native-features,day3-report}.md
```

Existing auth/provider/profile/dashboard/asset-detail/API wiring, Android manifest,
activity/themes/Gradle, pubspec/lockfile, templates, provisioning helper, README,
AGENTS and active architecture/API/database/security/setup docs were updated.
Historical Day 1/2 reports remain historical; current Day 3 sections supersede
old provisioning and stateless-session descriptions.

## 5. Database and migration

Prisma remains CLI/client/adapter 7.10.1 with prisma-client-js and URL in config.
Validation/generation succeeded. Migration applied with migrate deploy; status:
two migrations, up to date. No reset/drop/volume deletion. All original models and
rows preserved. User gains nullable email/hash, unique nullable phone/employee ID,
active/onboarding/attempt/lockout state. ADMIN hashes are required by a SQL CHECK.
Legacy technicians remain pending without fabricated phones and cannot log in
with passwords. Four new tables: RegisteredDevice, ActivationChallenge, Session,
SecurityAudit. Restrictive FKs and a partial one-active-device unique index protect
history and registration consistency. See database.md for ER diagram and indexes.

## 6–7. Management and authentication APIs

All requested `/api/technicians` list/detail/create/edit/status/issue/reset/unlock/
devices/revoke endpoints exist and are ADMIN-only. Profile edits and sensitive
POST actions require session-specific password reauthentication within five
minutes. Search/pagination/status filters and overview counts query PostgreSQL.
No ordinary response includes credential hashes or activation codes.

ADMIN `/api/auth/login`, `/me`, `/logout`, `/reauthenticate` coexist with technician
`/verify-activation`, `/set-pin`, `/pin-login`, `/logout`, `/deregister` under
`/api/auth/technician`. Complete request/response/status contract: api.md.

## 8–11. Activation, PIN, device and session architecture

Random six-digit admin-issued code: five-minute expiry, five attempts, keyed
digest bound to ID/purpose, previous challenges revoked. This is not SMS delivery
or proof of phone ownership. Verification returns a random single-use grant,
maximum three minutes; it cannot access normal protected APIs. PIN setup locks
the user row, consumes the grant, replaces any device, revokes old sessions and
issues a new session transactionally.

PIN is six numeric characters preserving leading zeros. Confirmation is required;
weak repeats/sequences/common guesses rejected. Server hashes a keyed PIN digest
with bcrypt cost 12. Device secret: random 32 bytes, returned only at registration,
secure Android storage, keyed digest only in PostgreSQL. An installation UUID
alone never authorizes. Valid device secret is checked before PIN failures affect
persisted account/device counters. Five failures trigger 15-minute lockout. ADMIN
unlock clears counters; HTTP IP limits add another boundary.

JWTs restrict HS256/signature/issuer/audience/type/subject/jti/session/lifetime.
Technician did must match the active registration. Every protected request checks
current DB role/account/session/device. Logout, reset, phone change, deactivation
and revocation have immediate documented server effects. Reactivation never
revives revoked credentials. Existing Day 2 stateless JWTs require login again.

## 12–14. Biometrics and Flutter screens

local_auth is an optional local OS gate, enabled from Profile after authentication.
It unlocks only an existing JWT after online /me validation. Expiry/logout requires
PIN. No stored PIN/template/image and no custom cryptographic protocol. Native
operations coordinate with pause locking. Available screens: role selection,
ADMIN email/password, activation, PIN setup, registered PIN welcome, technician
list/form/detail/action/code dialogs, role dashboard/profile, Scan and Preparation.
Code display is issuance-only. Green/white theme and existing asset CRUD retained.

## 15–18. Scanner, camera, GPS and permissions

Strict ASSETCARE:V1 payload parser; bounded existing code grammar, no URL opening.
Scanner pauses during authenticated existing by-code lookup; busy guard prevents
simultaneous navigation. Active assets start preparation from Scan or details.
Camera requests permission on use, handles cancellation, copies JPEG/PNG up to
8 MiB into app-private user/scope-owned storage with random names, previews and
supports retake/remove. Metadata includes original name, MIME, bytes and time.
A secure owner marker gates image-picker lost-data recovery; actual process-death
recovery remains hardware-pending. No gallery save, upload or inspection record.

GPS is explicit foreground one-shot capture with services/permission checks,
bounded deadline and real accuracy/time display. Approximate fixes are accepted.
No background tracking/maps/geocoding. Android adds only camera, coarse/fine
foreground location and biometrics permissions; minSdk 24, FragmentActivity and
AppCompat launch themes. Release cleartext remains disabled. See native-features.md
for package purposes, permission behavior, ownership and manual checklist.

## 19–21. Executed verification

| Check | Actual result |
| --- | --- |
| npm ci | Passed; pinned Prisma client generated afterward |
| Prisma validate/generate/migrate/status | Passed; additive migration applied |
| npm run check | Passed: 48 JavaScript files at final operator-script check |
| npm test | 18 passed, 0 failed |
| npm run test:integration | 17 passed, 0 failed; intentional rollback |
| db seed/db verify | Passed; three original unique sample assets preserved |
| storage verify | Passed; private upload/read/presigned/delete, anonymous denial and mitigation; unique object removed |
| Live API verifier | Passed with original ADMIN and isolated temporary technician |
| flutter pub get/package resolution | Passed; lockfile updated |
| dart format/flutter analyze | Passed; no issues on final UI regression run |
| flutter test | 34 passed, 0 failed on final completed regression run |
| docker compose config --quiet / ps | Passed; both AssetCare containers healthy and loopback-bound |
| Git diff/ignore/static secret-pattern review | Passed; no eligible env/APK/photo artifacts or JWT/private-key/bcrypt-hash patterns |

Live API verification exercised health and readiness separately, existing ADMIN
login/reauthentication, technician creation, issuance, activation/PIN/device setup,
active assets and role restrictions, logout/revoked JWT, subsequent PIN login,
reset, old session/credential rejection, new registration, device revocation,
deactivation rejection, and original ADMIN/assets availability. It used a temporary
loopback listener and cleaned only its uniquely identified technician and security
children. No API server was left running by this verifier. It did not test Flutter
UI or actual native hardware. The reusable verify:day3 CLI now prompts privately.

The acceptance continuation adds the requested independent-transaction races and
mocked management/native/biometric paths. Tests do not substitute for physical
scanner/native lifecycle and process-death acceptance.
A pg warning about overlapping queries on a transaction client remains in the
preserved database integration path; tests passed but this should be resolved
before a future pg major upgrade.

## 22–23. Builds and physical device

ARM64 debug APK build succeeded after pinning permission_handler to 12.0.3
(Android implementation 13.0.1), avoiding the newest plugin's SDK 37 requirement.
The first SDK-incompatible attempt failed; that failure was corrected, not counted
as a pass. Web build passed, including Wasm dry-run. Final APK refresh status is
recorded in the final verification note below. Builds are not installation tests.
`flutter devices` found macOS and Chrome only: V2225 was disconnected. All actual
biometric/scanner/camera/GPS/secure-storage/device/lifecycle acceptance is pending.

## 24–26. Security, vulnerabilities and disk

Existing ADMIN password/hash verified privately before removal of ignored obsolete
local account settings. Actual env files remain ignored; no account credentials
are a startup requirement. Static review found no serialized JWT/private key/
bcrypt hash in eligible text. This pattern review is not a proof of absence of all
secret types. No credentials, photos or actual precise locations are in this report.
No commit, push, database reset, unrelated-service change or volume prune occurred.

npm audit: 4 unresolved findings, three high and one moderate, in MinIO dependency
path. No forced fix; scoped Effect override preserved. Archived MinIO remains
localhost learning/test-data-only storage, not production safe. Low-entropy PINs
and application-level biometric gating retain the documented limitations.

Disk started around 5.1 GiB and briefly fell near 224 MiB. Removed only this
project's generated test cache, merged-native-library intermediates and Dart build
cache to allow verification. Sources, user data, lockfiles, APK outputs and Docker
volumes were preserved. Disk remains constrained; avoid broad cleanup commands.

## 27–29. Run, fresh ADMIN and Android manual checks

Exact commands are in setup.md. Existing setup: start AssetCare Compose services,
`cd backend && npm run dev`; attach phone, ADB reverse port 5000, then run Flutter
with `--dart-define=API_BASE_URL=http://127.0.0.1:5000`. Detach using `d`.
Fresh installation only: migrate, then `npm run admin:bootstrap`, enter name/email
and hidden strong password twice. Existing ADMIN: skip bootstrap. Controlled
operator recovery: `npm run admin:recover` with explicit RECOVER confirmation.
The full Android acceptance checklist is in native-features.md.

## 30–32. Git, learning and Day 4

Branch main, Day 2 baseline 27e6c6d. Work is uncommitted; changes are available for
review in the workspace. Recommended eventual message:
`feat: add technician onboarding and native mobile features`. Do not commit/push
until approval. Review remaining acceptance gaps before treating Day 3 as complete.

WHAT learned: account identity, device registration and session access have
separate lifecycles. WHY: revoking a phone/device/session must not destroy history
or let stale credentials regain access. HOW: transaction locks, database indexes,
safe response selections, keyed low-entropy challenge/PIN protection, and backend
session checks enforce the boundaries; Provider scopes and private directories
protect client state. Fakes validate logic, while hardware checks validate plugins.

Day 4 remains unimplemented. First complete physical Day 3 acceptance, then separately design authorized
inspection submission with idempotent clientSubmissionId, server-side validation,
authorized private photo upload/metadata, cleanup and retry semantics. Keep
approval/rejection, offline synchronization and FCM separately scoped; do not
silently add those during Day 3.

## Final verification note

Final APK refresh passed from the final Flutter authentication source. Final
Flutter analysis: no issues; final test run: 34 passed. Backend final regression:
18 unit/API and 17 database integration tests passed. Web build passed before the
last restoration-lock guard and dashboard placement adjustment; web compilation
of those final small changes was not repeated. Available disk at final check:
about 2.7 GiB. No running temporary verifier/API/test process was retained.
A broad draft-folder ignore was narrowed so all preparation Dart sources remain
Git-eligible. No staging, commit or push occurred.

Reference MLCC documentation URLs were attempted but unavailable to the browsing
tool; the supplied workflow requirements guided the adaptation. Native setup
references: [local_auth Android](https://pub.dev/packages/local_auth_android),
[image_picker](https://pub.dev/packages/image_picker),
[mobile_scanner](https://pub.dev/packages/mobile_scanner).

## Acceptance continuation: fixes and actual verification

WHAT: completed the requested remaining software tasks without adding Day 4
submission, upload, review, offline synchronization or FCM.

WHY: abandoned photos need safe reclamation, confirmed revocation must not be
confused with offline/expired-session behavior, and security counters/single-use
grants must hold under real concurrent database transactions.

HOW:

- Photo storage reserves an owner/scope lease before recovery or capture. The
  process-wide lease table protects valid in-memory drafts and active captures.
  Operations share a queue; save writes a bounded validated image to a `.part`
  file then atomically renames it. Owner-specific reconciliation removes only
  recognizable unleased scope files and partial writes. UUID owner matching,
  safe filename checks, lease-checked preview reads and no symlink following
  protect other users. Unknown files are preserved. Drafts do not survive process
  restart; native lost data is recovered separately for its secure owner marker.
- Backend exposes only approved terminal-state codes after JWT/session binding
  or valid random device credential verification. Wrong PIN/secret, ordinary
  logout/expiry and network failures cannot masquerade as confirmed revocation.
  Flutter clears token/registration/biometric preference, protected provider and
  Navigator state, decoded image caches and recognized owned stale files only
  on terminal confirmation or deliberate local removal/deregistration.
- Reactivation requires a new ADMIN-issued code and PIN setup; there is no phone/
  device-ID/biometric bypass. The manual local-removal confirmation explicitly
  does not claim server revocation. Failed secure cleanup blocks sign-in and
  retries. Serialized credential writes/removals and generation checks prevent
  late PIN/biometric responses from restoring obsolete state.
- A valid technician JWT without a matching local registration now cannot bypass
  the lock screen. Stale biometric validation failures cannot sign out a newer
  session, and successful local biometrics still require current backend approval.
- Added a dedicated `npm run test:concurrency` suite using independent real
  PostgreSQL transactions. Existing integration tests still use rollback. Since
  different connections cannot see an outer transaction's uncommitted fixtures,
  the race suite commits only uniquely named temporary accounts and removes
  only their exact IDs plus marker-checked security children in finally. It
  never resets/clears original tables, assets or users.

Added/expanded coverage: owner/crash-partial cleanup, symlink and cross-user
read/delete isolation, live/capturing scope preservation, simultaneous challenge
verification and grant consumption, concurrent replacement, concurrent failed PIN
increments/lockout, replay and session rejection; trusted revocation transport,
network-versus-revocation handling, cleanup failure/retry, missing-registration
lock bypass, stale biometric/PIN setup responses, creation and issuance dialogs,
PIN setup/login/reset, device revoke confirmation, local removal, logout and
deregistration, camera denial/retry/cancel, QR malformed/unknown/success/duplicate
lookup, and GPS failure/retry. Native services/camera preview are injected fakes;
filesystem isolation tests use only their unique OS temporary directories.

Executed backend continuation results:

| Check | Actual result |
| --- | --- |
| npm run check | Passed, 50 JavaScript files |
| npm test | 19 passed, 0 failed |
| npm run test:integration | 17 passed, 0 failed; rollback fixtures |
| npm run test:concurrency | 6 passed, 0 failed, including five security race/lifecycle subtests |
| Live /api/health and /api/health/ready | Both HTTP 200 on temporary loopback listener |
| Existing database | Three original assets verified; one active ADMIN with database password hash verified |
| storage:verify | Passed private upload/read/presigned/delete/anonymous-denial checks; own temporary object removed |
| npm audit | Four unresolved findings: three high, one moderate, all MinIO dependency path |

Final Flutter/build numbers are recorded in the final continuation note below.
No actual ADMIN password login was repeated in this continuation: account runtime
.env values are absent and the current operator password was not requested or
exposed. The previous live full-account verifier remains available interactively
as `npm run verify:day3`; the new live database/session tests use isolated accounts.

Security review: root/backend env ignored; runtime account env keys absent;
Git-eligible text scan found no JWT/private-key/bcrypt-hash patterns. No eligible
.env/APK/captured-photo artifacts. Source logging paths contain no request/token/
PIN/device-secret logging. This review is not a proof against every secret type.
MinIO remains healthy on loopback 9000/9001, PostgreSQL on loopback 5433; no
unrelated services, volumes or account credentials were modified. Audit findings
and the preserved pg overlapping-query deprecation warning are documented; no
forced upgrade or broad cleanup was run in this continuation.

The phone was not connected (`flutter devices`: macOS and Chrome only). Hardware
acceptance remains the blocker to full native sign-off. Exact ADB/run/force-stop
commands and manual checks are in setup.md and native-features.md. Normal drafts
remain protected only while their process scope is live; a crash intentionally
abandons memory-only state. Unknown files and scopes with unestablished legacy
ownership are preserved until an authenticated owner can be established, rather
than risking cross-user deletion.

## Final continuation verification note

Final Flutter analysis: no issues. Final Flutter tests: **60 passed, zero failed**,
with fake native services/preview and temporary-directory filesystem tests.
Backend: **19 unit/API + 17 rollback integration + 6 concurrency tests passed**.
Live liveness/readiness returned HTTP 200 separately. Existing ADMIN availability
and all three original sample assets remained verified. Final artifact results are appended after completion below. No physical phone was connected or tested.

The final reset-flow regression also passes: a locked technician can verify an
ADMIN reset code and consume that onboarding grant to set a new PIN, replace the
device credential and clear the old biometric preference. Locked status alone
neither grants access nor bypasses the backend's single-use grant requirement.

Final tested-source artifact builds: **web passed** (including Wasm dry run) and
**Android ARM64 debug APK passed**. Source includes the locked reset-code/PIN
transition fix. Disk was checked before both builds: approximately 5.8 GiB before
web and 3.8 GiB before Android in the final build sequence. No build-output cleanup,
volume deletion or global cache pruning was needed in this continuation. The APK
is `mobile/build/app/outputs/flutter-apk/app-debug.apk`; web output is
`mobile/build/web`. Both are ignored. No temporary verification API server is
left running. Work remains uncommitted on main; no push performed.

Final available disk reading after all builds: approximately **4.8 GiB**.
