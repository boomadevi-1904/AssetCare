# Inspection workflow

WHAT: technicians collect an asset condition, remarks, private photos and a real
foreground GPS fix. ADMIN reviews immutable submitted evidence.

WHY: a visible success message must mean PostgreSQL has committed the inspection;
an offline save must remain recoverable and must never masquerade as submission.

HOW: Scan the exact `ASSETCARE:V1:<assetCode>` label or select an active asset.
Preparation reuses the existing camera/permission/location services. Select
**Complete inspection form**, choose GOOD/FAIR/DAMAGED, enter up to 5000 characters,
and request maintenance when needed. Maintenance remarks require 10 characters.
Capture 1–3 JPEG/PNG photos, each at most 8 MiB. GPS includes latitude [-90,90],
longitude [-180,180], accuracy [0,100000] metres and capture time. Neither client
nor server supplies fallback coordinates. Inspection time is captured when the
logical form starts. Incomplete drafts can be saved, but cannot be queued.

Review shows asset, technician, condition, maintenance, evidence, GPS, time and
last observed reachability. Edit returns to the same form and UUID. Save Offline
persists QUEUED without starting that action's worker. Submit persists first and
then attempts foreground sync. Repeated taps are disabled. Capture imports persist
an incomplete draft immediately; other field edits require Save Draft or Review.

The server derives technician/reviewer identities from current authenticated
sessions. `clientSubmissionId` is globally unique. A fingerprint binds normalized
metadata and ordered original-photo checksums. A matching retry returns 200 with
the original inspection; a first commit returns 201. A conflicting owner/payload
returns 409. GET by client ID reconciles a lost response. Local confirmation also
compares owner, metadata, timestamps and stored checksums.

```mermaid
sequenceDiagram
  actor T as Technician
  participant F as Flutter
  participant L as Private files and SQLite
  participant A as Express
  participant P as PostgreSQL
  participant S as Private MinIO
  T->>F: Select asset, condition, photo, GPS
  F->>L: Persist UUID, evidence references and QUEUED
  F->>A: Validate session and readiness
  F->>A: Lookup client submission UUID
  F->>A: Authenticated multipart metadata and photos
  A->>P: Commit cleanup reservations
  A->>P: Lock current user, UUID and active asset
  A->>S: Upload attempt-specific objects
  A->>P: Commit inspection, attachments, notifications, outbox
  A-->>F: Confirm persisted inspection
  F->>L: Mark SYNCED and cache history
```

ADMIN uses Inspections: search, review-status/condition/maintenance filters,
technician and asset UUID filters, date range, pagination and refresh. Details
stream authorized evidence through Express. Approve/reject uses a confirmation;
reject requires at least 10 characters. A conditional PENDING update gives one
concurrent reviewer the transition, records reviewer/time and creates one review
event. A second decision returns 409. Original evidence is never overwritten.

```mermaid
flowchart LR
  P[Pending inspection] --> C{ADMIN confirms decision}
  C -->|Approve| A[APPROVED]
  C -->|10 character rejection reason| R[REJECTED]
  A --> N[Transaction creates technician notification]
  R --> N
```

QR handling never opens arbitrary URLs or trusts client role information.

```mermaid
flowchart LR
  Q[Printed QR] --> V[Validate ASSETCARE V1 format]
  V --> L[Authenticated lookup or owner-scoped cached asset]
  L --> A{Active and known?}
  A -->|Yes| F[Inspection preparation and form]
  A -->|No| E[Explain online lookup or unavailable asset]
```


Asset details link directly to asset-filtered inspections and maintenance. The
Reports action reuses actual server aggregation. Cached asset/history details are
labelled explicitly; private server photos require connectivity, with retained
local copies available from Synchronization Center. Reopening the same live draft
retains its submission ID; once queued, its temporary preparation is retired.
