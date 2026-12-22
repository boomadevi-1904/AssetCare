# AssetCare completion report — candidate verification checkpoint

Date: 2026-12-22. This is the current continuation report; historical Day 1–3
reports retain historical measurements. Git/CI/APK fields below will be updated
only after actual remote verification.

## A — Project status (items 1–6)

The existing application has been extended directly, preserving Day 3 source,
identity models, migrations, sample assets and local settings. The working tree
was clean at audit, on main at 9cb055d; Day 3 was already committed. Current
software is an **MVP candidate**, not physically accepted or production-ready.

Implemented: ADMIN/technician auth and management, asset CRUD/QR, native capture,
complete inspection form/review, idempotent authenticated submission, private
image validation/storage access, own history/ADMIN review, maintenance workflow,
user-scoped SQLite/private evidence, foreground sync/reconciliation, transactional
notifications/outbox, optional real FCM adapters, aggregated dashboards, role
navigation, profile/settings/privacy, test expansion and CI/container definitions.

External/local blockers: original Docker PostgreSQL reports a file I/O error;
authenticated MinIO operations fail and Docker ps stalls; available disk began
at 237 MiB and remains constrained; Android phone is disconnected; legitimate
Firebase configuration is absent. No reset, volume deletion, unrelated-service
restart, account duplication, plaintext password recovery or public deployment
was performed. Local settings generators preserved actual secrets, modes and
existing root credentials. Original ADMIN access/data were not modified by this
continuation, but live access cannot currently be revalidated.

Manual actions: restore host/Docker storage health with verified backups and no
volume reset; apply the additive migration only after health is restored; perform
real MinIO/SQL end-to-end acceptance; attach V2225 for hardware/update/offline
acceptance; supply legitimate Firebase configuration privately and test delivery.
Release additionally requires supported secure storage, HTTPS, resolved security
blockers and authorized signing. iOS remains deferred.

## B — Technical implementation (items 7–23)

| Area | WHAT / WHY / HOW |
| --- | --- |
| Architecture/folders | Existing Provider/Dio and route/controller/service architecture retained; new database/storage, inspection, maintenance, sync, notification/settings and jobs modules. See architecture.md and final-files.txt. |
| Database | Existing ten models preserved; additive fields plus MaintenanceRequest, ObjectCleanup and NotificationOutbox. Restrictive historical FKs, UUID uniqueness, state/time checks and indexed role/owner queries. ER diagram in database.md. |
| Migrations | Three migrations applied successfully to NEW isolated PostgreSQL 18.3; original Docker database migration/status blocked before changes. Original migration history remains preserved. |
| API inventory | 49 operations across 40 OpenAPI paths, including all health/auth/technician/device/asset/business endpoints. docs/api.md and openapi.json document fields, roles, validation, responses and failures. |
| Authentication | HS256 claims and current DB user/role/session/device checks retained; sensitive technician changes require recent password reauthentication. New mutations recheck under a user lock compatible with FK checks. |
| Onboarding | ADMIN-created normalized identity, expiring single-use code/grant, device-scoped six-digit PIN and random secure device credential. No public registration, SMS fiction or local PIN hash. |
| Inspection | Complete form, incomplete draft, real camera/GPS, final evidence review, stable UUID, original-byte checksums, owner-bound payload fingerprint, global duplicate protection and lost-response reconciliation. |
| MinIO | Private server-generated keys, bounded multipart/MIME/signature/full decode/EXIF removal, authenticated API photo bytes. Durable pre-upload reservations and reference-checked delayed compensation preserve uncertain commits. Real original MinIO acceptance is blocked. |
| Review | ADMIN-only pending compare-and-set; rejection reason, reviewer/time and one event; immutable original evidence. |
| Maintenance | Active eligible assignee, linked inspection uniqueness, open-only reassignment, owned OPEN -> IN_PROGRESS -> COMPLETED, ADMIN cancellation and meaningful terminal remarks. |
| SQLite | Version 1 owner-keyed pending documents/caches; photos in a separate private persistent tree. No ordinary-SQLite credentials; database/photos are unencrypted. |
| Sync | Single foreground worker; current online auth/readiness, durable SYNCING uncertainty, UUID reconciliation, checksum validation, bounded jittered retry, permanent-attention states and restart recovery. Logout/revocation retains owner-isolated pending work. |
| Offline access | Existing securely saved server-validated session plus successful enabled OS biometrics, at most four hours and never beyond JWT expiry. No offline PIN login or local JWT minting; sync requires online authorization. |
| Notifications | Business transaction creates unique in-app event and durable outbox. Owner read/list/count endpoints, lease-based at-least-once generic push, invalid-target cleanup, retry and deadlines. |
| Firebase | Real FlutterFire/Admin SDK adapters, FID registration/refresh/replacement, permission/channel/foreground/background/tap handling and session generation guards. Non-Firebase build is supported. Actual configuration/delivery pending. |
| ADMIN screens | Preserved technician/assets plus inspections, private evidence, approve/reject, maintenance, notifications, actual aggregate charts/recent inspections, profile/settings/diagnostics. |
| Technician screens | Activation/PIN/lock, asset browse/scan/capture/form/review, own history, sync center, assigned work, notifications and scoped profile/settings. |
| UI | Green/white Material 3 retained; accessible labels, scrollable forms, state feedback, confirmation dialogs, honest cached/offline/sync messages, vector AssetCare icon and splash mark. |

## C — Verification (items 24–33)

| Check | Actual result |
| --- | --- |
| Node/npm/Flutter/Dart | 26.6.0 / 11.18.0 / 3.50.2 / 3.14.2 |
| Docker/Compose | 29.4.2 / 5.1.3; config --quiet passed for original and API overlay; ps timed out |
| Backend clean npm ci/generate/validate | Passed with final lockfile; standard allow-scripts/deprecation notices retained |
| JavaScript syntax | 66 files passed |
| Backend unit/API | 31 passed, zero failed |
| SQL integration | 23 passed, intentional rollback, real isolated PostgreSQL 18.3 |
| Concurrency | 14 passed with independent committed marker-checked fixtures; includes duplicate/review/push-logout races |
| Isolated migrations/status/seed/db verify | Passed; temporary cluster stopped and removed; original 5432 untouched |
| Flutter | 83 tests passed in GitHub Actions on the final candidate; mocked network/native, real temporary SQLite reopen and private filesystem isolation |
| Final Flutter analysis/format | Clean after mechanical style fixes; no lint suppression |
| Live isolated HTTP | Real login/reauth/onboarding/PIN, multipart submissions, one record/object under duplicate race, private image access, review race, history, maintenance/notifications and revocation; object storage injected in memory |
| Original /api/health | HTTP 200; independent liveness verified with a temporary listener |
| Original /api/health/ready | HTTP 503 with database=unavailable and storage=unavailable; temporary listener stopped gracefully |
| Original PostgreSQL | Migration/status/integration blocked by global/pg_filenode.map input/output error; no repair/reset attempted |
| Original MinIO | Health HTTP 200 alone; authenticated storage:verify failed, safe temporary-object cleanup attempted but not confirmed |
| Physical Android | flutter devices/ADB found no phone; all actual hardware acceptance pending |
| Secret/ignore review | No candidates in eligible files or committed text using actual-local-setting comparison and key/JWT/hash patterns; actual env remains ignored/mode600; not an exhaustive guarantee |
| Dependency audit | Four findings: three high, one moderate, all preserved MinIO path. Scoped Effect 3.22.1 and mysql2 3.27.0 keep Prisma 7.10.1 pinned. No forced upgrades. |
| Disk | Started 237 MiB; only AssetCare generated outputs/dependencies reclaimed. Below 1 GiB at local build checkpoint. No prune or unrelated-cache deletion. |

Expected failures were diagnosed rather than counted as passes: initial Prisma
cache permission/generation, portable PostgreSQL locale/database-name setup,
fixture employee-ID normalization, a PostgreSQL void advisory-lock return type,
a dialog controller disposed during its exit animation, and format-induced style
findings. Serial Flutter execution resolved a stalled parallel compiler run.

## D — Build and deployment (items 34–42)

Docker: pinned Node build/runtime stages, locked dependencies, explicit Prisma
generation, non-root runtime, health check and graceful shutdown. Optional Compose
API/migration overlay keeps loopback ports and original host workflow. Local Docker
build/run is blocked by daemon/storage health; remote validation remains pending.

CI: three pinned-action workflows cover backend/PostgreSQL17, Flutter/web and
ARM64 debug APK packaging/version/source/checksum. They are definitions until real
GitHub runs succeed. No release publishing or public deployment is configured.

Application ID com.assetcare.assetcare is unchanged. Version **0.2.0+2** increases
both prior 0.1.0+1 fields and deliberately avoids claiming accepted 1.0.0.
Local checkpoint web build passed in 22.7 seconds before the last two queue-edge changes at mobile/build/web. Android local
build is deferred to candidate-branch CI because local disk headroom is below
1 GiB. No new APK/path/size/checksum/signing success is claimed yet. Intended local
APK path remains mobile/build/app/outputs/flutter-apk/app-debug.apk. Production
signing is intentionally unconfigured; release no longer silently uses debug keys.

## E — GitHub (items 43–56)

Repository: https://github.com/boomadevi-1904/AssetCare.git (public), target main.
Origin/author configured correctly; owner GitHub CLI authentication is available.
Initial local and remote commit: 9cb055dc26f9b6e0b3961983fecfd0b8737ae542.
Remote fetch showed no additional commits at audit. Existing work was preserved.

Source commits, candidate PR/build runs, artifact availability, final main hashes,
push success and working-tree status are **pending** this checkpoint. A candidate
branch/PR may be used to obtain Android build evidence before updating main,
because local generated-output cleanup cannot provide adequate APK build space.
No forced push, history rewrite or branch-protection bypass is permitted.
The exact changed-file inventory is final-files.txt. Git ignores actual env,
service accounts/signing material, local DB/sidecars, photos, logs, dependencies and
APK/AAB/build outputs. Review precedes targeted staging/commit.

## F — User guide and learning (items 57–65)

Backend, after original infrastructure recovery:

```sh
python3 scripts/setup-env.py
python3 scripts/setup-auth-env.py
docker compose config --quiet
docker compose ps
cd backend
npm ci
npm run db:generate
npm run db:migrate
npm run db:status
npm run db:seed
npm run storage:init
npm run dev
```

In another terminal:

```sh
"$HOME/Library/Android/sdk/platform-tools/adb" -s 10BD3Z0X2H000BZ reverse tcp:5000 tcp:5000
cd mobile
flutter pub get
flutter run -d 10BD3Z0X2H000BZ --dart-define=API_BASE_URL=http://127.0.0.1:5000
# Secondary development client:
flutter run -d chrome --web-port=5173 --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

ADMIN uses admin@assetcare.local and the existing privately entered password.
If required, execute `cd backend` then `npm run admin:recover` privately. Never send
passwords in chat or create a duplicate ADMIN. ADMIN creates a technician, confirms
the password for issuance, privately hands over a code; the Android technician
activates, chooses a PIN and registers a device, then browses/scans assets.
Capture evidence, complete/review the form, save a draft/offline queue or submit.
Use History/Sync Center to distinguish local from server-confirmed records.
ADMIN reviews and assigns maintenance; technicians start/complete assigned work.

Firebase setup: firebase-setup.md. Physical checklist: android-testing.md.
Architecture/ER/auth/QR/online/sync/review/maintenance/notification/CI diagrams live
in architecture.md, database.md, authentication.md, inspection-workflow.md,
offline-sync.md, maintenance.md, notifications.md and ci-cd.md. API contract and
OpenAPI, storage/security, deployment/backups and troubleshooting are documented.

WHAT learned: account, device, session, local queue and server review are separate
lifecycles. WHY: revocation, retries, lost responses and process death cross
independent trust/durability boundaries. HOW: current server authorization, SQL
constraints/locks, stable UUIDs/fingerprints, durable cleanup/outbox intents,
owner-scoped persistent files/SQLite and generation-guarded Provider scopes make
those boundaries explicit. Mock tests prove logic; real SQL/storage/hardware and
remote CI each prove a different layer.

Future work: supported secure production object storage and HTTPS/signing,
reviewed local encryption/key lifecycle and retention, accepted physical workflows,
real FCM delivery, richer exports/report filters, and optional carefully justified
background scheduling/iOS. Do not promise continuous Android background sync.


Final local build checkpoint: a completed web build is preserved. The last local
full-test refresh hit OS error 28 while copying a compiler output; that attempt
was stopped and only its identified generated outputs/processes were cleaned.
The previous complete 81-test pass remains valid evidence for that checkpoint.
Two additional queue/message regressions and the updated source await remote CI;
no local 83-test pass is claimed. Main remains unchanged until candidate CI passes.


## Verified candidate CI checkpoint

At candidate commit 7e70e2695cd26d3ccbab97a8014dd92a7bfc4bd4, Backend CI
passed on pinned PostgreSQL 17.12 and built/checked the non-root runtime container.
Flutter CI passed all **83 tests**, clean analysis/format and final-source web
compilation. The last local refresh's disk failure is not counted as a pass; this
remote result now verifies the two final queue/message regressions.

- Backend: https://github.com/boomadevi-1904/AssetCare/actions/runs/51038568505
- Flutter: https://github.com/boomadevi-1904/AssetCare/actions/runs/51038568331
- Android build: https://github.com/boomadevi-1904/AssetCare/actions/runs/51038568442 (in progress at this checkpoint).

The Android setup failure was a runner PATH issue, fixed by invoking the explicit
SDK manager path and the legitimate android-37.0 package. Main is still unchanged
until Android CI succeeds. No original Docker repair or phone acceptance is implied.


The first candidate ARM64 APK completed successfully in run 51038568442, including
package/version/signature checks and artifact upload. Final integration review
then added explicit cached asset/detail labels, asset-linked history/maintenance,
Reports, stable live-draft reopening, matching-only transient retirement and
role-separated caches. The complete final suite now contains 86 tests and awaits
its final candidate run; the earlier 83-test and APK evidence is a checkpoint, not
a claim that those later source changes were already built.
