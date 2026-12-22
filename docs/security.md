# Current security status — Day 2

Day 1 details below are historical where marked. The compatible scoped override
of Effect from 3.20.0 to 3.22.1 resolved the Prisma/config advisory path without
upgrading Prisma 7.10.1. Existing unit/integration tests, Prisma validation/status,
and live private storage checks passed after that change. No audit fix --force or
major upgrade was performed.

The final all-dependency and --omit=dev audits both report **4 findings: 3 high,
1 moderate**, all in the production MinIO SDK path: direct minio@8.0.7 (high),
transitive query-string/decode-uri-component (high), and stream-json (moderate).
There is no compatible in-range fix for those remaining paths; the proposed major
SDK/dependency changes were not forced. They remain a blocker to claiming a clean
production deployment, not a discovered bcrypt/JWT authentication-path vulnerability.

The initial seven findings were not exclusively development-only: Prisma Client's
optional Prisma peer causes the CLI/config path to appear in npm's production
resolution as well. Day 1's earlier development-only characterization is corrected
here. The remaining parsers are not used to parse login bodies, sign/verify JWTs,
or hash/compare passwords. MinIO remains localhost learning/test-data storage with
no public upload API; limiting reachability is not the same as fixing vulnerabilities.

New authentication dependencies bcrypt 6.0.0, jsonwebtoken 9.0.3, and express-rate-limit
8.7.6 introduced no audit findings in the executed audit. Authentication uses cost
12 hashes, byte-limited passwords, explicit JWT claims/algorithm checks, throttling,
and current-database-role authorization. No plaintext passwords are stored in DB
or client persistence. Strong local provisioning inputs live only in ignored mode
600 env files and are never printed.

CORS now permits only configured local browser origins, with no production wildcard.
Tokens are sent only to the configured API, redirects are disabled, and errors are
sanitized. Native secure storage excludes app backup; browser sessions use memory
only. Logout removes the session/provider/Navigator scope; stateless JWT revocation
is deliberately not implemented. See authentication.md and day2-report.md.

The archived-server limitations below still apply. JWT lifetime/revocation, shared
rate limiting, least-privilege infrastructure accounts, TLS deployment and maintained
storage/dependency choices need review before public or real-data use.

---

# Historical Day 1 local security review and limitations

This is a localhost learning environment using sample/test data. It is not an
approved production deployment. No authentication, upload endpoint, public bucket,
or mobile storage/database credential distribution was added.

## MinIO provenance and maintenance

Official community images for the final release could not be pulled anonymously
from Docker Hub or Quay (HTTP 401). No untrusted mirror or alternative provider
was substituted. Upstream's official repository is archived and source-only:
[MinIO repository](https://github.com/minio/minio).

The local Dockerfile pins:

- Official source release `RELEASE.2025-10-15T17-29-55Z`.
- Official Git commit `9e49d5e7a648f00e26f2246f4dc28e6b07f8c84a`.
- Source archive SHA-256 `45521908307306e925c98d629e1c17d78c8b72b6ee242b1bfb1409f7d8ee5841`.
- Official ARM64-capable Go 1.26.10-bookworm image digest
  `sha256:5de7c99eb78ca5e515a4c340235d0955ec5964a5071c492c15503d7c267da473`.
- Dockerfile frontend digest; Go dependencies are constrained by upstream go.mod
  and go.sum and compiled with readonly modules, trimpath, and fixed version flags.

The runtime uses scratch plus the built binaries/certificates/license, UID 10001,
no Linux capabilities, no-new-privileges, persistent storage, and localhost-only
ports. The build helper does not change Docker logins or print credentials.
The AGPL-3.0 license and official source are retained/referenced. The local patch
is tracked; this is a modified local build, not an unmodified official image.

## Known server vulnerabilities

The final community release predates later published vulnerabilities. In
particular, upstream describes authentication bypasses affecting unsigned-trailer
uploads and Snowball extraction in all final community releases:
[GHSA-hv4r-mvr4-25vw](https://github.com/minio/minio/security/advisories/GHSA-hv4r-mvr4-25vw),
[GHSA-9c4q-hq6p-c237](https://github.com/minio/minio/security/advisories/GHSA-9c4q-hq6p-c237).
The upstream workaround is to reject STREAMING-UNSIGNED-PAYLOAD-TRAILER requests.
The tracked patch performs that rejection in request authentication middleware
before S3 handler dispatch. Live verification confirmed a request of that type
receives 403, while ordinary SDK operations continue working.

This mitigation is not a comprehensive security patch or an audit of archived
code. Other advisories include parsing/replication/identity-provider concerns; see
[upstream advisories](https://github.com/minio/minio/security/advisories). Do not
expose it publicly, enable extra integrations, ingest untrusted requests, or store
real inspection photos/customer data. Ordinary anonymous reads were denied and
the bucket has no public policy; that does not prove the server has no bypasses.
A maintained storage/deployment decision is required before real-world use.

## npm audit (executed after dependency installation)

The audit reported **7 findings: 6 high, 1 moderate, 0 critical**. These totals
include affected parent packages, not seven independent exploit scenarios.

| Reported package/path | Severity | Concern |
| --- | --- | --- |
| prisma -> @prisma/config -> effect | High (three reported nodes) | Effect template-literal schema regex denial of service; Prisma CLI is a development dependency |
| minio -> query-string -> decode-uri-component | High (three reported nodes including MinIO) | Malformed encoded-input decoding denial of service |
| minio -> stream-json | Moderate | Deep parsing/filtering/comment handling and prototype pollution advisories |

No `npm audit fix --force`, forced downgrade, release-candidate upgrade, or other
breaking update was applied. The SDK version is pinned and Day 1 has no public
upload/object endpoints; this limits exposure but does not remove the findings.
Read the fresh advisory output and assess compatible upgrades/overrides with tests
before adding untrusted traffic. `npm audit` should be rerun because advisory
status changes; do not treat this snapshot as a clean audit.

The install also noted optional fsevents and Prisma lifecycle scripts not yet
approved by npm's local allow-scripts policy. Explicit Prisma validation/generation
and the live migration succeeded. No broad script auto-approval was applied.
A pg driver deprecation warning occurred in rollback/savepoint integration testing;
checks passed, but the Prisma/pg path should be reviewed before a future pg 9 upgrade.

## Secrets and network controls

- Actual root/backend .env files are mode 600 and ignored. Templates/lockfiles,
  source, schema, migrations, Dockerfiles, and tests remain eligible for Git.
- Ignore rules protect env variants, credentials/service-account files, Firebase
  admin SDK JSON, JWT/private signing key files, Android keystores, dependencies,
  caches, logs, and build output. Future JWT_SECRET belongs in an ignored env file.
- A final scan compares actual locally generated secret values against every
  Git-eligible file and the built APK; it reports paths/counts only, never values.
  Such a scan supplements review and cannot prove the absence of all possible secrets.
- No connection strings, SDK error objects, or stack traces are returned or logged
  by application error handlers. Responses contain fixed messages/statuses.
- Database and storage remain host-loopback-only. Existing local PostgreSQL and
  n8n configuration was not changed.
- MinIO is private; initialization removes bucket policy grants. Presigned GETs
  are short-lived. No permanent public URL, anonymous policy, or upload HTTP API
  was created.
- Flutter has only an API base URL. Android debug permits HTTP only for the three
  documented local hosts; release cleartext is disabled. TLS validation stays on.
- Development bootstrap/root accounts must be replaced by least-privilege runtime
  accounts before broader deployment. Role checks and authentication are Day 2 work.

No commit, push, destructive database command, volume deletion, or system prune
was executed. The final repository review must still be approved by the user
before creating the initial Git commit.

## Day 3 current review

Day 3 supersedes environment-based account provisioning and stateless logout.
ADMIN uses the preserved database hash; technicians cannot use legacy passwords.
Interactive bootstrap/recovery are local operator commands, never public routes.
A separate backend-only AUTH_PEPPER protects code/device/PIN digests. Six-digit
PINs remain low entropy and depend on device credentials, online limits and
persisted lockouts. User row locking and the unique active-device index defend
activation replacement; replayed grants/codes are rejected.

Every protected request checks current user/role, account active status, session
revocation/expiry and technician device state. Sensitive ADMIN actions require
recent password confirmation and write credential-free audit records. No request
logging middleware captures authentication bodies. Keep crash reports/debuggers
from recording sensitive request/response objects. TLS remains mandatory beyond
debug localhost; no certificate verification bypass exists.

local_auth is a local gate only. Existing sessions must validate online; expiry
and explicit logout require PIN. No templates/images are collected. Camera files
are private and per-user/scope; GPS is explicit and foreground only. Native
hardware, process-death recovery and the full requested security test matrix
still require verification before calling this production-ready.

npm audit remains 4 findings (3 high, 1 moderate) in the MinIO SDK dependency path:
decode-uri-component/query-string/minio and stream-json. Preserve the scoped
Effect override; do not force/downgrade packages through npm audit fix --force.
Archived MinIO remains loopback learning storage with test data only. The live
private-bucket verifier cleans only unique temporary objects.


### Day 3 acceptance verification continuation

Added real concurrent transactions for challenge/grant consumption, replacement
and PIN counters, plus revocation-protocol, cross-owner filesystem and mocked UI/
biometric tests. Owner-bound cleanup skips live leases, other UUID owners, links
and unknown files; preview reads are lease-checked as well as writes/removals.
Final npm audit remains four findings (three high, one moderate), unchanged in
the archived MinIO SDK dependency path. No forced fix or dependency upgrade was
applied. Runtime environment inputs contain infrastructure/security configuration
only; account provisioning is still database/bootstrap/ADMIN managed. Actual
hardware validation remains a separate acceptance requirement.


## Current continuation security review (2026-12-22)

Current software adds complete server-side business authorization, strict multipart
limits/full image decoding/EXIF removal, current-session mutation checks, immutable
submission UUID/fingerprint, conditional review/maintenance transitions, private
backend image access, durable cleanup intents and transactional notification events.
Local persistent data is UUID-owner-scoped; the previous transient photo sweeper
cannot erase queued evidence. SQLite/photos are unencrypted and must not be
marketed as protected from root/forensic access. Offline access uses an existing
securely cached unexpired session with successful OS biometrics, never a PIN hash
or locally minted JWT. Server revocation is detected only when online.

Release cleartext remains disabled; the release template no longer uses debug
signing. No release APK/signing/public deployment is authorized by this continuation.
Push carries generic text and a notification ID only. Firebase keys remain external.

Audit after the scoped mysql2 3.27.0 patch: **four findings (three high, one
moderate)**, all in the preserved MinIO dependency path. Prisma 7.10.1 and Effect
3.22.1 remain pinned. New compatible multipart/image/Firebase libraries were
resolved and locked; no forced/major audit upgrade was applied. CI accepts only the
explicit existing package/severity/advisory exceptions and reports an audit artifact.
This remains a failing production audit. The archived source server's previously
documented limitations remain; do not expose it publicly or use real sensitive data.

The original Docker PostgreSQL reports a file I/O error and authenticated MinIO
operations fail in this environment. No repair/reset/volume deletion was attempted.
Isolated native SQL verification and mocked storage are not original data-integrity
acceptance. See final-project-report.md for exact outcomes and disk constraints.
