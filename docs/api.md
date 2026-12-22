# AssetCare API contract — Day 2

Local base: http://127.0.0.1:5000. All JSON bodies have a 32 KB transport limit.
Authentication uses Authorization: Bearer <access-token>. Do not paste actual
passwords/JWTs into terminal arguments, logs or documentation. Examples below are
placeholders, not usable credentials. Use the app or npm run verify:day2 safely.

## Permission matrix

| Operation | ADMIN | TECHNICIAN |
| --- | --- | --- |
| GET /api/auth/me | Own profile | Own profile |
| GET /api/assets | Active/inactive | Active only |
| GET asset by ID/code | Active/inactive | Active only; inactive returns 404 |
| POST /api/assets | Allowed | 403 |
| PATCH /api/assets/:id | Allowed | 403 |
| DELETE /api/assets/:id | Soft deactivate | 403 |
| Public registration | Not implemented | Not implemented |

Missing/invalid authentication is 401 before protected operations. Valid identity
with insufficient permissions is 403. Authorization uses the current database
role, not a user-supplied role or Flutter controls.

## Authentication

POST /api/auth/login accepts exactly email/password:

```json
{"email":"assigned@example.invalid","password":"<local-password>"}
```

Success is HTTP 200:

```json
{"accessToken":"<access-token>","user":{"id":"<uuid>","name":"Assigned User","email":"assigned@example.invalid","role":"TECHNICIAN"}}
```

Email is trimmed/lowercased and validated. Passwords are not trimmed and must be
1–72 UTF-8 bytes; provisioning requires stronger minimums. Missing/invalid fields,
arrays and unknown fields (including role) are 400. Unknown email and incorrect
password have the same 401: Invalid email or password. Login is limited to ten
attempts per IP per fifteen minutes; excessive attempts return 429.

GET /api/auth/me returns HTTP 200 with the same safe user object wrapped in user.
No endpoint returns passwordHash. Invalid/expired JWT or missing user is 401;
database failure is 503. Authentication responses and authenticated data use
Cache-Control: no-store. There is no refresh-token or server logout endpoint.
See authentication.md for JWT/storage/lifecycle details.

## Asset list

GET /api/assets accepts these optional query fields:

| Field | Rules/default |
| --- | --- |
| search | Up to 100 characters; case-insensitive match across code/name/category/location |
| category | Up to 100 characters; case-insensitive exact category filter |
| page | Positive integer, default 1, maximum 100000 |
| pageSize | Positive integer, default 20, maximum 50 |
| status | all/active/inactive; ADMIN defaults all, TECHNICIAN defaults active |

TECHNICIAN explicitly requesting all/inactive gets 403. Category metadata contains
only categories visible to the role. Ordering is assetCode ascending, then ID.
Unknown query keys, arrays and malformed values are 400. Example:

```text
GET /api/assets?search=printer&category=Electronics&page=1&pageSize=20&status=active
```

HTTP 200 response shape:

```json
{
  "data":[{"id":"<uuid>","assetCode":"AST-001","name":"Office Printer","category":"Electronics","location":"Administration Office","description":null,"isActive":true,"createdAt":"<ISO timestamp>","updatedAt":"<ISO timestamp>"}],
  "pagination":{"page":1,"pageSize":20,"total":1,"totalPages":1,"hasNextPage":false},
  "filters":{"categories":["Electronics"]},
  "summary":null
}
```

For ADMIN, summary is an object with totalAssets/activeAssets/inactiveAssets. These
are real global asset counts, independent of the current list filter. TECHNICIAN
receives null, so inactive counts are not disclosed. Empty lists return data=[];
totalPages is zero when no rows match. Metadata is not fabricated in Flutter.

## Asset detail and lookup

GET /api/assets/:id requires a UUID. GET /api/assets/code/:assetCode accepts the
normalized uppercase code. Both return HTTP 200 as {"asset":<asset object above>}.
Invalid UUID/code is 400; missing asset is 404. TECHNICIAN receives the same 404
for an inactive asset and a nonexistent asset. Lookup-by-code is declared before
the ID route to avoid route ambiguity.

## Create, edit, deactivate, reactivate

POST /api/assets is ADMIN-only. Required strings: assetCode (1–64, uppercase
letters/digits/hyphens/underscores, starts alphanumeric), name (160 max), category
(100 max), location (255 max). Text is trimmed; blank required values are invalid.
Optional description is null or up to 5000 characters; blank becomes null.
Optional isActive is a Boolean and defaults true. Codes are normalized uppercase.

```json
{"assetCode":"AST-DEMO","name":"Demo Equipment","category":"Equipment","location":"Local Test Room","description":"Optional notes"}
```

Success: HTTP 201 and {"asset":<created asset>}. Duplicate code, including a code
belonging to an inactive row, returns 409. It cannot be reused for another asset.

PATCH /api/assets/:id is ADMIN-only. It accepts a nonempty subset of name,
category, location, description, isActive with the same validation. assetCode is
immutable: providing it, even unchanged, returns 400. Unknown fields are rejected.
Success: HTTP 200 and {"asset":<updated asset>}.

```json
{"location":"New Test Room","description":null}
```

DELETE /api/assets/:id is ADMIN-only and returns HTTP 200 with the asset after
setting isActive=false. It does not physically delete rows, change codes, or
remove inspection references. Repeating it keeps the asset inactive. Reactivate:

```text
PATCH /api/assets/<uuid>
```

```json
{"isActive":true}
```

## Errors and preserved diagnostics

Errors consistently return {"error":"<safe message>"}. Statuses: 400 validation,
401 authentication, 403 permissions, 404 unavailable asset/route, 409 duplicate,
413 oversized JSON, 429 login throttling, 503 database/service unavailability,
500 unexpected failure. Raw SQL/SDK errors, credentials and stack traces are not
exposed. ORM queries are parameterized; editable properties are whitelisted.

GET /api/health remains public HTTP 200 with the exact response:

```json
{"status":"ok","service":"AssetCare API"}
```

GET /api/health/ready remains public HTTP 200 when both dependencies are connected:

```json
{"status":"ready","services":{"database":"connected","storage":"connected"}}
```

Otherwise it returns 503 with status=not_ready and individual connected,
unavailable or timeout values. Checks run concurrently with two-second result
deadlines and underlying request limits. Liveness never queries dependencies.
Readiness checks the real database and private bucket; it does not create them.

Internal storage helpers remain private; no upload/download HTTP API, public
bucket, inspection API or camera-based QR scanning was added on Day 2.

## Day 3 current authentication and technician APIs

This section supersedes Day 2 technician password login and verify:day2 examples.
All protected endpoints validate a revocable session. No registration endpoint
exists. `/api/auth/login` is ADMIN email/password only. `/api/auth/me` returns safe
current profile fields; `/api/auth/logout` revokes the current session.

| Method/path | Input or behavior |
| --- | --- |
| POST /api/auth/reauthenticate | ADMIN password; confirms current session for five minutes |
| GET /api/technicians | ADMIN: search, status, page, pageSize; data/pagination/real summary |
| GET /api/technicians/:id | Safe technician profile |
| POST /api/technicians | name, phoneNumber, optional employeeId/email; server role TECHNICIAN |
| PATCH /api/technicians/:id | Same editable fields, recent ADMIN reauthentication |
| POST /api/technicians/:id/deactivate | Revoke access, preserve history |
| POST /api/technicians/:id/reactivate | Enable account without reviving credentials |
| POST /api/technicians/:id/activation-code | Issue one-time admin-handoff code |
| POST /api/technicians/:id/reset-pin | Revoke access and issue PIN_RESET code |
| POST /api/technicians/:id/unlock | Clear persisted PIN failure/lock state |
| GET /api/technicians/:id/devices | Safe registration metadata |
| POST /api/technicians/:id/devices/:deviceId/revoke | Revoke device/sessions |
| POST /api/auth/technician/verify-activation | phoneNumber, code; returns scoped onboardingCredential/purpose/expiresAt |
| POST /api/auth/technician/set-pin | onboardingCredential, pin, confirmation, deviceIdentifier UUID, deviceName, platform=android |
| POST /api/auth/technician/pin-login | phoneNumber, deviceId, deviceCredential, six-digit string pin |
| POST /api/auth/technician/logout | Revoke technician session, retain registration |
| POST /api/auth/technician/deregister | Revoke account's device access and sessions |

Technician management is ADMIN-only. All action POSTs and profile PATCH require
recent password reauthentication. Issuance alone returns code, technicianName,
phoneNumber, purpose, expiresAt and delivery=ADMIN_HANDOFF. Ordinary profiles never
return it. Setup returns accessToken, safe user, safe device and one-time
**deviceCredential**; treat the entire response as sensitive and do not log it.
PIN login returns accessToken/user. The onboarding credential is not an access JWT.

Validation rejects unknown fields, arbitrary roles, missing country codes, invalid
identities and weak/mismatched PINs. 400 invalid input; 401 invalid authentication;
403 role/recent-auth restriction; 404 unavailable record; 409 identity conflict or
missing active-phone prerequisite; 423 temporary PIN lock; 429 IP throttling;
503 database unavailable. Responses/logs never expose raw database errors.


### Terminal device-state responses

HTTP 401 may include an allowlisted `code`: DEVICE_REVOKED, ACCOUNT_DISABLED or
REACTIVATION_REQUIRED. Protected API responses require a valid signed JWT and its
matching stored session/device before disclosing that state. PIN login discloses
it only after validating the random device secret. Phone-only, missing-device,
wrong-secret and ordinary incorrect-PIN failures remain generic; network/503
responses never masquerade as revocation. Ordinary session logout/expiry is a
401 without a terminal device code, so local registration remains reusable.

Clients must accept these codes only as the documented protocol, never reflect
arbitrary server messages, and ignore stale-generation or external-origin errors.
Terminal responses trigger local registration cleanup and new ADMIN activation;
they grant no access. Ordinary list/detail responses remain credential-free.


## Current inspection, maintenance, notification and dashboard contract

OpenAPI inventory: [openapi.json](openapi.json). All new business endpoints require
Bearer access authentication and current active account/session/device validation.
TECHNICIAN reads are owner-scoped; ADMIN reads include all records. Client identity,
reviewer identity and object paths are never trusted. Responses set no-store and
include an X-Request-ID header. Errors remain `{error, code?}`; terminal device
codes retain their previous semantics. ASSET_INACTIVE is a safe 409 business code.

| Method and endpoint | Role | Request and response |
| --- | --- | --- |
| POST /api/inspections | TECHNICIAN | multipart metadata JSON + photos; 201 `{inspection,replayed:false}`, matching retry 200 with replayed:true |
| GET /api/inspections | Both | page/pageSize, assetId, condition, status, maintenanceRequired=true/false, from/to ISO dates, search; ADMIN also technicianId; `{data,pagination}` |
| GET /api/inspections/client/:clientSubmissionId | Both | UUID; owner-scoped `{inspection}` or 404; lost-response recovery |
| GET /api/inspections/:id | Both | UUID; owner-scoped `{inspection}` |
| POST /api/inspections/:id/approve | ADMIN | `{reviewRemarks?}`; pending-only `{inspection}` |
| POST /api/inspections/:id/reject | ADMIN | `{reviewRemarks}` 10–5000 characters; pending-only `{inspection}` |
| GET /api/inspections/:id/attachments/:attachmentId | Both | Both UUIDs; authorized private JPEG bytes, no-store/nosniff |
| GET /api/maintenance | Both | page/pageSize, status, assetId; technician assignment scope; `{data,pagination}` |
| POST /api/maintenance | ADMIN | assetId, optional inspectionId, assignedTechnicianId, title, description, optional priority/dueDate; 201 `{maintenance}` |
| GET /api/maintenance/:id | Both | ADMIN or current assignee; `{maintenance}` |
| PATCH /api/maintenance/:id | ADMIN | Open work only: title/description/priority/assignedTechnicianId/dueDate; `{maintenance}` |
| POST /api/maintenance/:id/start | TECHNICIAN | `{}`; own OPEN -> IN_PROGRESS; `{maintenance}` |
| POST /api/maintenance/:id/complete | TECHNICIAN | `{remarks}` 10–5000 chars; own IN_PROGRESS -> COMPLETED |
| POST /api/maintenance/:id/cancel | ADMIN | `{remarks}` 10–5000 chars; OPEN/IN_PROGRESS -> CANCELLED |
| GET /api/notifications | Both | Owner only; page/pageSize; `{data,pagination}` |
| GET /api/notifications/unread-count | Both | `{count}` |
| PATCH /api/notifications/:id/read | Both | Owner UUID; `{read:true}`; first readAt retained |
| POST /api/notifications/read-all | Both | `{updated:<count>}` for owner only |
| POST /api/devices/push-token | Both | `{token,platform:"android"}`; current SDK FID target, authenticated device/account association; `{registered:true}` |
| DELETE /api/devices/push-token | Both | `{token}`; removes only current owner's/device's target; `{removed:true}` |
| GET /api/dashboard | Both | Server aggregate summary, condition/review/maintenance groups, recent five inspections, generatedAt; technician counts scoped to self |

Inspection metadata fields (all required except remarks may be empty when no
maintenance is requested): clientSubmissionId UUID, assetId UUID, condition
GOOD/FAIR/DAMAGED, remarks <=5000 chars, maintenanceRequired boolean, latitude
number [-90,90], longitude [-180,180], locationAccuracy number [0,100000],
locationCapturedAt ISO timestamp and inspectedAt ISO timestamp. Capture timestamps
cannot exceed server time by more than five minutes. Normal submission requires
1–3 JPEG/PNG photos, each <=8 MiB; request <=25 MiB. Remarks need 10 characters
when maintenance is requested. Server strips EXIF and stores safe JPEG evidence.

Inspection responses include safe asset/technician/reviewer summaries and attachment
metadata without object keys or credential fields. Decimal coordinates serialize as
strings. The request fingerprint is an idempotency checksum, not an authentication
secret. See object-storage.md for compensation and offline-sync.md for reconciliation.

Maintenance title <=160 chars, description <=5000 chars, eligible activated active
assignee, active asset, optional ISO dueDate/null. Priority LOW/MEDIUM/HIGH defaults
MEDIUM. A linked inspection must match the asset and request maintenance. One
request per linked inspection, including cancelled history. Standalone asset work
is allowed. Reassignment is allowed only while OPEN; ownership is enforced again
at start/complete. Completed work needs a timestamp and meaningful resolution;
cancellation needs meaningful reason. Both terminal states preserve history.

Pagination defaults to page=1, pageSize=20; pageSize max50, page max100000.
Dates/filter enums/UUIDs and unknown request fields are validated. 400 invalid
input, 401 invalid/expired/revoked session, 403 role/ownership boundary, 404
unavailable record, 409 duplicate payload/transition/inactive asset, 413 attachment
limit, 415 multipart/format requirement, 429 rate/capacity limit, 503 dependency
failure. Unexpected internals are masked as 500. Treat uncertain submission
responses as reconciliation-required; never invent a new UUID automatically.
