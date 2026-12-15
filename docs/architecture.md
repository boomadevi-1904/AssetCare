# Architecture and component responsibilities

## Communication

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
upserts sample assets by assetCode. No users or authentication exist yet.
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

Authentication/role checks, asset APIs, inspection submission/review, upload
endpoints, QR/camera/GPS, offline synchronization, and FCM have not been
implemented. Table definitions prepare those features without pretending they
already work. dependency and account hardening is required before broader exposure.
