# Private evidence storage

WHAT: MinIO holds photo bytes; Attachment rows hold server-generated keys, safe
filenames, MIME, stored byte size and SHA-256 of the original upload.

WHY: relational transactions cannot roll back an object-storage upload. A failed
request, process crash or lost commit response must not destroy valid evidence.

HOW: POST /api/inspections accepts one multipart `metadata` JSON field and 1–3
`photos` fields. Authentication precedes parsing. Limits: 8 MiB per photo, 25 MiB
request, three files, one metadata field (32 KiB), four parts, two active upload
requests process-wide, 30 submissions/minute per IP. Oversized chunked bodies are
terminated once the aggregate limit is crossed. MIME and signature must match
JPEG/PNG. Sharp fully decodes under a 24-megapixel/single-frame limit, resizes to
at most 2400×2400, re-encodes JPEG and removes EXIF. Stored bytes may differ from
original bytes; checksum is explicitly the original-byte checksum for retries.
Original filenames are replaced with evidence.jpg.

Each attempt receives a random server inspection UUID and random attachment IDs:
`inspections/<serverInspectionId>/<attachmentId>.jpg`. Clients cannot supply keys.
ObjectCleanup reservations are committed BEFORE uploads. The inspection
transaction commits attachment references and deletes its reservations. A crash
or failure leaves reservations eligible after one hour, longer than the bounded
transaction lifetime. The server worker examines 30 eligible reservations per tick,
checks committed Attachment references, removes only unreferenced reserved keys,
and deletes completed reservations. Referenced keys are preserved, including
uncertain commits and duplicate retries. Failures retain durable reservations.
Cleanup is delayed compensation, not a distributed transaction. It cannot discover
objects manually uploaded outside this workflow and never sweeps arbitrary keys.

All SDK requests have the existing 2.5-second transport deadline and no automatic
SDK retry. The main submission transaction is bounded at 45 seconds. Database
locking may return a retryable availability error during contention.

GET /api/inspections/:id/attachments/:attachmentId verifies ADMIN or the submitting
technician, then reads bounded bytes and returns private/no-store, nosniff image
content. No MinIO keys, access credentials or internal-host presigned URLs reach
Flutter. USB ADB forwarding to API port 5000 is sufficient for photos.

The existing bucket remains private. Use `npm run storage:verify` for unique
checks that remove only their own temporary objects. Current Docker storage
operation failures are an acceptance blocker; a health HTTP 200 alone does not
prove authenticated object operations. Archived MinIO remains localhost learning
and test data only. See security.md and final-project-report.md.
