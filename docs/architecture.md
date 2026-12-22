# Architecture and component responsibilities

Day 2 adds authentication, role-based assets and QR display to the Day 1 service
foundation. The first diagram documents the preserved diagnostics path; the final
section describes the full authenticated application.

## Diagnostics communication

```mermaid
flowchart LR
  UI[Flutter dashboard] --> Provider[DashboardProvider]
  Provider --> Dio[Dio health API service]
  Dio -->|HTTP over USB ADB reverse| API[Express 127.0.0.1:5000]
  API --> Live[Liveness: no dependency calls]
  API --> Ready[Readiness: concurrent bounded checks]
  Ready --> Prisma[Reusable Prisma client / pg pool]
  Ready --> Storage[Reusable MinIO SDK service]
  Prisma --> PG[(PostgreSQL 127.0.0.1:5433)]
  Storage --> MinIO[(Private MinIO 127.0.0.1:9000)]
  Compose[Docker Compose project assetcare] -. manages .-> PG
  Compose -. manages .-> MinIO
```

The app talks only to Express. Database passwords and object-storage credentials
remain on the backend. The Mac runs Node.js; Docker runs PostgreSQL and MinIO.
ADB reverse forwards the phone's localhost:5000 to the Mac's localhost:5000.
Existing PostgreSQL on 5432 and n8n on 5678 remain independent.

## Flutter

`main.dart` wires a health service into a Provider and applies the green-and-white
Material theme. `core/config` validates API_BASE_URL from dart-define;
`core/network` creates Dio with connection/response deadlines. `core/services`
contains health/readiness models and the HTTP service. `features/dashboard`
contains the screen and ChangeNotifier state. `shared/widgets` renders reusable
service-status rows. The former screens/welcome_screen.dart is a compatibility
export of the feature screen, not a second screen implementation.

The Provider owns initial, loading, success, partial-failure, and network-error
states. It clears stale values on refresh, prevents duplicate in-flight refreshes,
and avoids notifying listeners after disposal. A successful liveness request
establishes API connectivity; readiness provides independent database/storage
statuses. A readiness 503 is valid service-status data, not an HTTP parsing error.
Unknown or malformed responses never manufacture connected indicators. Errors use
friendly fixed messages and Retry; Refresh checks the current state again.

SafeArea avoids system bars. A scroll view and constrained card support short
screens, large text, and tablets. Tests inject fake health services or an HTTP
adapter; the actual runtime uses Dio. See api.md for response contracts.

## Express

`server.js` validates configuration, opens the localhost listener, and handles
SIGINT/SIGTERM shutdown. `app.js` assembles Helmet, CORS, JSON parsing, routes,
not-found handling, and sanitized errors. It can be imported without opening a
port. Routes map URLs; controllers translate service results to HTTP responses.

Liveness returns API availability without touching other services. Readiness runs
a SQL SELECT 1 and an authenticated private-bucket check concurrently. Each check
has a two-second response deadline; underlying database and storage requests also
have finite timeouts. A dependency failure does not crash the server. Runtime
errors, URLs, credentials, and stack traces are not returned or logged by handlers.

`config/database.js` creates a single lazy Prisma client with a pool capped at five
connections. This avoids opening a new pool per HTTP request. The PostgreSQL driver
adapter is required by Prisma 7. Shutdown waits for HTTP requests and disconnects
Prisma under an overall deadline. CLI configuration is kept in prisma.config.js,
separate from runtime client construction.

## Data and objects

PostgreSQL contains six related models: User, Asset, Inspection, Attachment,
Notification, and DeviceToken. The checked-in initial migration creates tables,
enums, indexes, uniqueness, foreign keys, and coordinate/size checks. The seed
upserts sample assets by assetCode without creating users. Day 2 adds manual
local-user provisioning and authentication separately.
See database.md for the ER diagram, deletion rules, and offline submission IDs.

MinIO stores bytes; PostgreSQL stores object metadata and keys. A future photo
might have key `inspections/<inspection-uuid>/<random-uuid>.jpg`. Attachment will
store that key, original filename, MIME type, and byte size, not a permanent public
URL or the photo bytes. The backend will authorize access before issuing a short
presigned URL. There is no upload or download HTTP endpoint today.

The storage service validates configuration, uses one SDK instance, checks bucket
privacy, initializes privately, validates object keys, handles bounded object
buffers, and wraps internal errors. Presigned GET expiry defaults to 60 seconds
and is limited to 15 minutes. Current upload/retrieval helpers cap objects at 10 MB;
future upload endpoints must add authorization, content validation, and limits.

## Infrastructure and security boundary

Compose declares a fixed project name, distinct named volumes, health checks,
and restart policies. PostgreSQL data persists in assetcare_postgres_data and
MinIO objects in assetcare_minio_data across container recreation. Changing a
password in .env does not rotate credentials stored inside an existing database.
Root .env configures infrastructure; backend/.env configures host-side clients.
The setup helper synchronizes them without printing or rotating existing secrets.

PostgreSQL is an official digest-pinned ARM64 image. MinIO is a local non-root
build of official archived source, pinned by release, commit, archive checksum,
and compiler-image digest. A small tracked patch rejects the documented vulnerable
unsigned-trailer request type. Ports are localhost-only; MinIO also uses a separate
bridge from PostgreSQL and unrelated projects. This is for local test-data learning,
not a production deployment. Other archived-code vulnerabilities remain possible;
read security.md before changing exposure or storing real data.

## Day 2 boundary

Day 2 extends the Day 1 boundary with authentication and asset management.
Inspection submission/review, uploads, QR scanning, camera/GPS, offline sync and
FCM remain unimplemented. Table definitions prepare those features without pretending they
already work. Dependency and account hardening is required before broader exposure.


## Day 2 authentication and assets

```mermaid
flowchart LR
  Login[Login screen] --> Auth[AuthProvider]
  Auth --> Tokens[TokenStore: Android secure / web memory]
  Auth --> Dio[Dio + scoped auth interceptor]
  Shell[Role dashboard / Assets / Profile] --> Assets[AssetsProvider]
  Assets --> Dio
  Dio --> Express[Express validation + rate limiting]
  Express --> Identity[JWT verification + current DB user]
  Identity --> Roles[Backend role authorization]
  Roles --> Service[Asset service / Prisma]
  Service --> PostgreSQL[(Existing assetcare database)]
  Shell --> QR[qr_flutter: versioned asset identity]
  Shell --> Diagnostics[Preserved Day 1 status screen]
```

The main app restores a session before selecting a role dashboard. Authenticated
Navigator/provider scopes include the session generation, so logout/relogin also
discards old protected routes and cached assets for the same user. Dio strips
credentials from external destinations, avoids redirects and centralizes current
session 401 handling. Passwords remain transient form inputs; native tokens are
encrypted by the secure-storage plugin, while browser tokens are deliberately
nonpersistent. Temporary restoration failures do not erase a valid saved session.

Backend authentication determines identity; authorization loads the current User
role for every protected request and applies administrator-only mutations. Both
roles browse active assets. ADMIN can also view inactive assets and gets real
aggregate statistics. Services use the existing shared Prisma pool. No migration,
public registration, refresh tokens, upload API or inspection submission was needed.

CRUD stands for create/read/update/delete. Here DELETE means soft deletion:
isActive=false. Historical references and immutable asset codes survive, preserving
printed QR identities. Flutter generates ASSETCARE:V1:<assetCode> dynamically, and
the future scanner will call the authenticated lookup-by-code API. No camera or
scanner is implemented. See authentication.md, api.md and qr-payload.md for the
contracts and security boundaries; day2-report.md records actual verification.

## Day 3 current architecture (supersedes future-native/Day 2 provisioning notes)

A single Flutter app selects ADMIN or TECHNICIAN authentication and role-based
navigation. AuthProvider owns token lifecycle, secure registration, lock and local
biometric gate. Android uses secure storage; browser uses memory only. Protected
Navigator/Provider scopes are discarded on logout/lock/user change. Dio attaches
credentials only to the configured backend and excludes public technician login
requests from stale-session handling.

Express routes map URLs, controllers validate/shape HTTP, services implement
transactions and config validates infrastructure/security values. One shared
Prisma pool remains. Session service issues/validates JWTs; auth service verifies
ADMIN; technician auth service manages one-time challenges, PIN/device setup and
login; technician service manages safe ADMIN records and audit/revocation.
SecurityAudit stores identities/action/time only. Private storage and dependency
health/readiness remain separate from authentication.

Native services wrap camera, permissions, one-shot position and OS biometrics.
PreparationProvider owns a user-and-scope-specific private photo namespace and
in-memory draft. Scan and active asset detail reuse existing lookup APIs. No
inspection submission, upload, review, offline database or FCM implementation is
introduced. See authentication.md and native-features.md for limitations.


## Current business continuation

WHAT: the existing Provider/Dio and modular Express application now includes
inspection/review, maintenance, durable local work and optional delivery adapters.
WHY: each failure boundary needs its own durable state and authorization.
HOW: session-scoped providers own client state; repositories wrap network/cache;
SQLite documents and private files persist independently of transient preparation.
Express controllers validate HTTP, services enforce business state, Prisma owns
relational transactions, MinIO owns bytes, and an outbox bridges optional push.

```mermaid
flowchart TD
  A[Android Flutter app] --> S[AuthProvider and session-scoped services]
  C[Chrome development client] --> S
  S --> D[Dio: configured backend only, no redirects]
  S --> L[Owner-scoped SQLite and private files on Android]
  S --> K[OS secure storage and local biometric gate]
  D --> E[Express auth, validation and role middleware]
  E --> B[Inspection, maintenance, asset and notification services]
  B --> P[One Prisma PostgreSQL pool]
  B --> M[One private MinIO service]
  P --> O[Durable notification outbox and object cleanup intents]
  O --> J[Bounded foreground server jobs]
  J --> F[Optional Firebase Admin SDK]
  F --> N[Generic Android push reminder]
```

New folders: backend/src/jobs, workflow services/controllers/routes/validation;
mobile/lib/core/database and storage; features/inspections, maintenance,
notifications, synchronization and settings. Existing auth/assets/native services
and screen navigation remain in place. New protected screens live under the same
Navigator/provider identity and disappear on logout or user change. Push taps open
the notification center only after session access; related APIs recheck ownership.

The localhost system remains a learning candidate. Docker storage I/O, hardware,
real FCM, supported production storage, HTTPS and release signing must not be
confused with passing isolated software tests. See final-project-report.md.
