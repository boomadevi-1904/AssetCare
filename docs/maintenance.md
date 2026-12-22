# Maintenance workflow

WHAT: a lightweight asset-linked work request, optionally linked once to an
inspection, assigned to an active activated technician.
WHY: a damaged-asset inspection should lead to accountable progress without
introducing inventory, billing or ERP complexity.
HOW: ADMIN creates work from inspection details or the Maintenance screen, chooses
asset/eligible technician, priority, description and optional due date. Open work
can be edited/reassigned. The current assignee alone can start and complete work;
completion requires meaningful resolution remarks. ADMIN can cancel open or
in-progress work with a reason. Conditional updates prevent stale concurrent
transitions; unique inspectionId prevents duplicate linked work. All states retain
historical asset/inspection/creator/assignee references. Relevant user/admin
notifications commit with the change.

```mermaid
stateDiagram-v2
  [*] --> OPEN: ADMIN assigns eligible technician
  OPEN --> OPEN: ADMIN edits or reassigns
  OPEN --> IN_PROGRESS: Current assignee starts
  IN_PROGRESS --> COMPLETED: Current assignee adds resolution
  OPEN --> CANCELLED: ADMIN provides reason
  IN_PROGRESS --> CANCELLED: ADMIN provides reason
  COMPLETED --> [*]
  CANCELLED --> [*]
```

Offline maintenance mutation is not queued in this MVP. Cached lists are clearly
identified; progress changes require current server authorization and connectivity.
