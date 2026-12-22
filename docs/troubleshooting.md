# Troubleshooting

| Symptom | Safe next step |
| --- | --- |
| PostgreSQL global/pg_filenode.map I/O error | Stop app writes, investigate host free space/Docker storage, preserve volumes and obtain verified backups. Do not reset, delete or recreate data. |
| Docker compose ps stalls | Use a bounded status check; start/unlock Docker Desktop privately. Do not restart unrelated services or prune volumes. |
| MinIO health returns 200 but uploads fail | Run authenticated storage:verify. Health alone does not prove object operations or data integrity. |
| Very low disk space | Remove only AssetCare generated outputs after preserving useful artifacts. Do not delete pending phone work, source, DB data, volumes or unrelated caches. |
| Prisma cache EPERM | Rerun the intended command with environment approval; do not change schema versions or bypass permissions. |
| Backend unit tests cannot import PrismaClient | Complete npm ci, then npm run db:generate before testing; avoid concurrent installs/generation. |
| Flutter test compiler stalls | Stop only that verification process, then run flutter test --concurrency=1. |
| Android plugin requires SDK 37 | Install legitimate Android platform 37; project compileSdk is at least 37 while targetSdk follows Flutter. |
| API unavailable on USB phone | Check backend listener, flutter devices and adb reverse tcp:5000 tcp:5000. |
| Chrome CORS failure | Run Chrome on port 5173 using an explicitly allowed localhost origin. |
| ADMIN password unknown | Run cd backend then npm run admin:recover privately; never send passwords in chat. |
| Activation expired/revoked | ADMIN issues a new code. No SMS simulation or public registration exists. |
| Offline session cannot unlock | Requires enabled successful biometrics, matching secure snapshot and unexpired JWT within four hours. Connect for PIN login if expired. |
| Pending work after logout/revocation | Reauthenticate the same existing user UUID. Do not clear storage or create a duplicate user for recovery. |
| Uncertain submission | Use Sync Now/reconcile before edit/discard. Keep stable clientSubmissionId. |
| Inactive asset/missing photo | Preserve ACTION_REQUIRED record and ask ADMIN for assistance. No fabricated evidence. |
| Private photo cannot load | Check current ownership/session, API readiness and USB forwarding; do not expose MinIO publicly. |
| Push unavailable | Use persistent notification center; follow firebase-setup.md with legitimate configuration. |

Current blockers and exact verification evidence live in final-project-report.md.
