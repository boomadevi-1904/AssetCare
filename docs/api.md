# Day 1 API contract

Base URL locally: `http://127.0.0.1:5000`. The API is a host process bound to
loopback. There are no authentication, CRUD, inspection, or upload endpoints yet.

## GET /api/health — liveness

HTTP 200:

```json
{"status":"ok","service":"AssetCare API"}
```

This existing response is unchanged. Liveness proves the HTTP application can
respond. A database or storage outage does not make liveness fail: restarting a
healthy API does not repair an unavailable dependency.

## GET /api/health/ready — readiness

When both dependency checks succeed, HTTP 200:

```json
{"status":"ready","services":{"database":"connected","storage":"connected"}}
```

For example, if storage is unavailable, HTTP 503:

```json
{"status":"not_ready","services":{"database":"connected","storage":"unavailable"}}
```

Each service value is connected, unavailable, or timeout. Database readiness runs
SELECT 1 with Prisma. Storage readiness authenticates to the configured bucket and
checks that it has no granting bucket policy; a missing bucket or privacy failure
also returns unavailable. Readiness does not create infrastructure as a side effect.

The checks run concurrently, each with a two-second result deadline. The database
pool has connection/statement/query limits; the SDK uses per-request abort signals
(2.5 seconds) and no retries. A readiness timeout can be returned before its
underlying request aborts; it does not imply cancellation of arbitrary injected
mock promises. Late failures are handled, avoiding unhandled rejections.

Only statuses are exposed. Raw database/SDK errors, credentials, connection URLs,
and internal stack traces are omitted. Unknown routes return JSON 404. Malformed
JSON requests return generic JSON 400. Unexpected middleware failures use a generic
500 message and sanitized logging.

## Flutter interpretation

Dio first validates liveness, then fetches readiness. HTTP 503 is accepted for
readiness so partial failure can be displayed accurately. The UI shows API
connectivity from liveness, and database/storage connectivity from readiness. If
liveness succeeds but the readiness request fails entirely, the API remains shown
as connected while dependency statuses are unknown. A failed refresh clears stale
results instead of implying services remain connected.

The service validates response shapes, maps network/timeout failures to fixed
friendly messages, and never displays raw server error content. Widget and Provider
tests use injected fake services; Dio tests mock its adapter. The host smoke check
and physical-device check use the actual API and actual dependency results.

## Reusable storage functions (internal only)

`getStorageService()` exposes checkConnectivity, bucketExists, ensureBucket,
uploadObject, retrieveObject, deleteObject, and presignedAccessUrl. Object keys
reject absolute paths, traversal, empty components, query strings, and backslashes.
Uploads/retrievals currently support buffers up to 10 MB. Presigned GETs default
to 60 seconds and are capped at 900. The private bucket is initialized explicitly
with `npm run storage:init`; no public policy is ever enabled.

There is deliberately no HTTP file API today. Future photo endpoints must authorize
users, validate image contents/size, generate random object keys, and record keys
and metadata in PostgreSQL. Never return MinIO secret credentials to a client.
