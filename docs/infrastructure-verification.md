# Phase 2 infrastructure verification

Historical checkpoint: the MinIO blocker below was resolved during the remaining
Day 1 work using an approved pinned official-source build. See
[day1-report.md](day1-report.md) for current results and [security.md](security.md)
for limitations. This page preserves the earlier inspection record.

Date: 2026-12-15. Status: PostgreSQL complete; MinIO blocked pending image choice.

## Verified results

- Localhost ports 5433, 9000, and 9001 were each bound and released successfully
  before configuration. Existing PostgreSQL listens on 5432; n8n runs on 5678.
- `postgres:17.12-bookworm` is an official image with a Linux ARM64 manifest. The
  Compose file pins manifest digest
  `sha256:1eff563f6c868b9b433566e9f3cf6e5c79fbd3b95bf70ec7277d376cdbfc50d7`.
- `docker compose config --quiet` succeeded.
- `assetcare-postgres-1` is running and healthy with mapping
  `127.0.0.1:5433->5432/tcp` and persistent volume `assetcare_postgres_data`.
- Password-authenticated host `psql` connectivity through localhost:5433 succeeded
  using the backend connection configuration. SQL returned database `assetcare`,
  server `17.12 (Debian 17.12-1.pgdg12+1)`, and internal port 5432.
- Environment setup was run twice; byte hashes confirmed neither local file nor
  credentials changed on the second run. Both files have mode 600. Actual values
  were not printed.
- Git ignore checks confirmed root/backend `.env` are ignored and both
  `.env.example` files are eligible to track. Existing backend host, port, and mode
  were preserved.
- Final credential-safe checks confirmed matching root/backend storage settings,
  two distinct generated 256-bit passwords, the localhost-only Compose mapping,
  native ARM64 architecture of the pulled image, and Python generator syntax.
- After database startup, n8n remained running with its existing start timestamp
  and zero restarts. The original local PostgreSQL still had PID 584 on port 5432.

## MinIO blocker

The pinned official server release `RELEASE.2025-09-07T16-13-09Z` returned HTTP 401
for anonymous authenticated registry manifest checks on both
`quay.io/minio/minio` and Docker Hub `minio/minio`. No suitable publicly pullable
official image could be verified. No third-party mirror or alternative object
store was selected. MinIO health, console, and bucket creation have not been
verified because the service has not been started.

The [official MinIO repository](https://github.com/minio/minio) is archived and
documents source-only distribution. The user was asked whether to build locally
from pinned official source, pause MinIO, or provide an approved image. That
decision is pending. Root/backend storage settings are prepared for the requested
endpoint and bucket but are not proof of a running storage service.

## Commands and operations executed

- Repository: `rg --files --hidden`, `git status --short --branch`, and reads of
  AGENTS, README, architecture/setup docs, package manifest, and ignore rules.
  Environment inspection displayed only safe server fields and redacted other
  values.
- Docker: `docker version`, `docker compose version`, `docker context show`,
  `docker ps -a`, `docker volume ls`, `docker compose ls --format json`, and
  `docker image ls`; formatting limited output to non-secret fields.
- Ports: `lsof` for 5432/5433/5678/9000/9001 and a Python socket bind check for
  5433/9000/9001.
- Image verification: Docker `buildx imagetools inspect`/`manifest inspect` were
  attempted but stalled. Direct public registry bearer-token/manifest requests
  verified PostgreSQL platforms/digest and the MinIO 401 results. No registry
  tokens or Docker credentials were printed.
- PostgreSQL image pull: `docker --config <temporary-anonymous-config> --host
  unix:///Users/grootan/.docker/run/docker.sock pull
  postgres:17.12-bookworm@sha256:1eff563f6c868b9b433566e9f3cf6e5c79fbd3b95bf70ec7277d376cdbfc50d7`.
  Global Docker configuration and logins were unchanged.
- Configuration: `python3 scripts/setup-env.py`, repeat-run hash/permission checks,
  `docker compose config --quiet`, and `git check-ignore` checks.
- Startup: `docker compose up -d --pull never --wait --wait-timeout 60 postgres`.
- Verification: host `psql` executed `SELECT current_database(),
  current_setting('server_version'), inet_server_port();` with password passed
  privately through process environment, then `docker compose ps postgres`,
  a status-only `docker inspect n8n`, and `lsof` for existing PostgreSQL.

No unrelated service or volume was changed, no prune was run, and no commit/push
was made. Prisma and upload APIs were not implemented. Flutter/backend source
was unchanged; Flutter tests were not rerun for this infrastructure-only work.

See [setup.md](setup.md) for manual verification and troubleshooting commands.
