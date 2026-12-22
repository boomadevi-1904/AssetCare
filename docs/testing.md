# Testing and acceptance

WHAT: automated layers separate pure validation, mocked failures, real SQL
transactions, object storage and physical Android behavior.

WHY: a fake camera cannot prove a phone permission flow, and an HTTP health 200
cannot prove PostgreSQL or private uploads are usable.

Backend (from backend/): npm ci, npm run db:generate, npm run db:validate,
npm run check, npm test. With a healthy configured database: npm run db:migrate,
npm run db:status, npm run db:seed, npm run test:integration,
npm run test:concurrency, npm run db:verify. Migration deploy is additive; never
reset. Existing integration suites intentionally roll back. Concurrency tests use
independent connections and uniquely marker-checked committed fixtures, removing
only their exact security/business children in finally. Raw driver errors are
withheld by the suite runner. Never point tests at production.

When Docker is unhealthy, `python3 scripts/verify-isolated.py` can use already
installed native initdb/pg_ctl/createdb. It creates a NEW temporary cluster on a
random loopback port, random authentication, portable locale, additive migrations,
seed and suites; then stops/removes only that cluster. It never touches the
existing PostgreSQL on 5432 or Docker volumes. Local fallback is PostgreSQL 18.3;
CI explicitly runs pinned PostgreSQL 17.12. This does not validate or repair the
original Docker database or MinIO.

`npm run storage:verify` uses unique temporary MinIO objects, verifies private
operations and cleans only those objects. Business HTTP race tests use real
PostgreSQL and an injected in-memory storage service; they are not MinIO acceptance.
`npm audit` remains nonzero for documented archived-MinIO dependencies. CI's audit
gate accepts only the documented packages/severities/advisory IDs and fails new
findings. Scoped Effect and mysql2 compatibility overrides are deliberate.

Mobile (from mobile/): flutter pub get; dart format lib test tool;
flutter analyze; flutter test --concurrency=1. Tests mock networking and native
services. SQLite tests use a real temporary native SQLite database and reopen it;
filesystem tests exercise actual isolated directories/symlinks. UI tests cover
validation, review confirmation, role visibility, notification routing and honest
offline results. Use a single worker on this constrained Mac; a parallel final
run stalled in the compiler and was stopped before the successful serial run.

Build ARM64 debug and web separately after checking `df -h .`. See setup.md and
android-testing.md. Builds do not verify installation or hardware. No tests may
reset the original DB, clear tables, remove volumes or stop unrelated services.

The authoritative current results and blocked checks are in final-project-report.md.
Historical Day 1–3 counts remain historical. Acceptance must include all scenarios
in android-testing.md, plus real configured MinIO and FCM delivery where applicable.
