# Notifications and delivery

WHAT: PostgreSQL notifications are the durable user-visible record. Optional FCM
is a generic reminder to open that record.

WHY: push can be denied, delayed, duplicated or unavailable; business history must
remain available independently of Firebase.

HOW: submission, review and maintenance transactions create Notification plus one
NotificationOutbox row. A unique eventKey prevents duplicate business events;
matching submission retries never recreate them. Notifications belong to one user,
with type, optional inspection/maintenance link, isRead/readAt and timestamps.
Pagination, unread count, individual read and read-all operate on the current user.
The first read timestamp is preserved. Related detail endpoints independently
reauthorize the record; a notification is never an access grant.

```mermaid
sequenceDiagram
  participant B as Business transaction
  participant P as PostgreSQL
  participant W as Delivery worker
  participant F as Firebase
  participant A as Authenticated app
  B->>P: Notification and outbox in same transaction
  A->>P: API lists persistent notifications
  W->>P: Claim due outbox with lease
  W->>F: Generic reminder and notification ID
  F-->>A: Best-effort push
  A->>A: Open notification center after session unlock
  A->>P: Authorized related-record API request
  W->>P: Mark delivered or retain for backoff
```

The worker runs every 30 seconds, claims rows conditionally with a lease, removes
invalid delivery targets and retries transient errors with bounded jittered
backoff. Crash recovery retries expired leases. Delivery is at least once; in-app
event creation is exactly once for each business transition. FCM acceptance is
not phone delivery proof. If Firebase is disabled, outbox records remain durable
for later configuration; in-app reads are fully independent.

The installed FlutterFire 17.2 / Admin SDK 14.7 use **FID registration**:
`register/onRegistered/unregister` on Android and `send({fid: ...})` on the server.
The existing DeviceToken.token field and /push-token API retain their names but
store the SDK's FID, not a credential. It is not used for PIN authentication.
Token registration binds to the authenticated account and registered technician
device. Replacement disables previous targets. Logout, reset, deactivation and
revocation disable associated targets; client logout also unregisters locally.
Registration serializes target ownership and rejects claiming an active target
from another owner. ADMIN Android registration is account-scoped.

Foreground reminders use flutter_local_notifications and channel
assetcare_updates. Background reminders use Android FCM notification delivery.
Notification/launch taps open the protected notification center after login or
unlock. Payloads exclude names, asset identifiers, photos, remarks and coordinates.
