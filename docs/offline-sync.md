# Offline storage and synchronization

WHAT: Android persists local inspection documents and cached records in SQLite,
with photos in private files. A serialized foreground worker sends complete work.
Chrome uses a memory adapter and has no persistent offline evidence workflow.

WHY: connectivity changes, process termination and uncertain server responses must
not cause data loss, cross-user access or duplicate server records.

HOW: `assetcare-v1.db` schema version 1 creates pending_submissions and
cached_records. Both use composite owner UUID keys; all reads, writes and deletes
are owner-scoped. Documents contain payload, stable UUID, asset snapshot, photo
references/checksums, attempts, error category, uncertainty, next retry time and
updated time. Caches contain assets, history, dashboard, notifications and sync
metadata/settings. An index supports owner/state/time lookup. Compatible updates
preserve the database; future schema versions require additive onUpgrade steps.
No passwords, PINs, JWTs or device credentials are stored here. Credentials and
the validated offline-session snapshot remain in flutter_secure_storage.

Private evidence is separate from transient Day 3 preparation:
`<application support>/inspections/<owner UUID>/<submission UUID>/<photo UUID>`.
Writes use a .part file followed by rename; files are flushed before references
are committed. Directory components, references and entity types are validated.
Reads/deletes reject traversal, symlinks and foreign owner paths. Cleanup touches
explicit record references only; unknown/orphan files are preserved. There is no
blanket directory sweep. Deliberately discarded records may leave an orphan if
filesystem cleanup fails; do not manually clear storage containing pending work.

SQLite and photos are **not encrypted**. Android app isolation and disabled backup
are the current boundary; rooted-device or forensic protection is not claimed.
Sensitive/production deployments need a reviewed encrypted database/file design,
key lifecycle, retention policy and supported infrastructure before real data use.

States are DRAFT, QUEUED, SYNCING, SYNCED, RETRYABLE_FAILURE and ACTION_REQUIRED.
These are device states, independent of PENDING/APPROVED/REJECTED server review.
Only drafts are editable. Uncertain server commits prohibit edit/discard. Explicit
confirmation is required to discard eligible local work. Files remain after
successful sync until the owner explicitly discards the local copy.

```mermaid
flowchart TD
  A[Authenticated startup, resume, connectivity signal or Sync Now] --> B[One worker per session scope]
  B --> C[Validate account, session, device and actual backend readiness]
  C --> D[Load this owner's eligible queue]
  D --> E[Persist SYNCING and uncertain flag]
  E --> F[Lookup stable client UUID]
  F -->|Already committed and matches evidence| K[Persist SYNCED and cached history]
  F -->|Not found| G[Validate local payload and file checksums]
  G --> H[Send authenticated multipart with same UUID]
  H -->|Confirmed matching record| K
  H -->|Lost response or transient failure| I[Retain evidence and bounded jittered retry]
  G -->|Missing or invalid evidence| J[ACTION_REQUIRED]
  C -->|Expired or revoked| L[Stop until reauthentication]
  K --> D
```

An interrupted SYNCING record becomes retryable/uncertain on initialization and is
reconciled before upload. The worker uses connectivity_plus only as a signal;
/api/auth/me and /api/health/ready determine actual authorization/reachability.
It keeps one active Future, checks session ownership after awaits, and stops on
401/403. Backoff grows exponentially with jitter, capped at about 15 minutes.
Network/5xx remain retryable; invalid data, missing files and inactive assets need
attention. 409 conflicts stay protected until reconciliation. Foreground startup,
resume, reconnection, newly queued work and manual actions trigger sync; automatic
foreground sync can be disabled. No continuous background execution is promised.

Offline access is limited to a previously server-validated technician snapshot,
matching secure registration and an unexpired saved JWT, with enabled successful
OS biometrics. Maximum four hours after validation, never beyond token expiry
(default JWT lifetime is one hour). A future-dated snapshot fails closed. No local
PIN hash is created. Offline PIN login is unsupported. ADMIN restoration requires
online validation. App pause locks technicians except during coordinated native
capture. Offline revocation cannot be detected immediately. Online authorization
is mandatory before sync.

Logout clears session access and retains registration plus owner-isolated queued
work. Revocation/deregistration clears secure registration and obsolete transient
preparation, but persistent pending evidence remains. ADMIN can issue a new
activation for the **same user UUID** to recover work. A different account with the
same phone/name cannot access it. A server-inactive asset needs ADMIN assistance.
Do not uninstall or clear app storage while pending work exists. There is no
cross-owner export or administrator override in the client.


Cache kinds are additionally namespaced by ADMIN/TECHNICIAN, preventing previously
privileged cached dashboards/history from appearing after a role change. Pending
work stays keyed by the stable owner UUID, so role/cache cleanup cannot erase it.
Cached asset/details views show their origin and disable state-changing actions
until refreshed. A live form retains its UUID when reopened; after restart use
Continue Draft in Synchronization Center. Queuing retires only its matching
transient preparation, preserving unrelated in-progress work and persistent files.
Before a form camera capture, the incomplete draft is persisted. Recovered
owner-bound camera results can be explicitly attached to a chosen draft; selecting
an asset preserves an unassigned recovered photo instead of discarding it.
