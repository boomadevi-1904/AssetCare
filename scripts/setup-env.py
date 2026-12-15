#!/usr/bin/env python3
"""Create local development settings without printing secrets or rotating them."""

import os
from pathlib import Path
import re
import secrets
from urllib.parse import quote

ROOT = Path(__file__).resolve().parent.parent


def read_env(path):
    values = {}
    if path.exists():
        for line in path.read_text().splitlines():
            match = re.match(r"^([A-Za-z_][A-Za-z_0-9]*)=(.*)$", line)
            if match:
                value = match.group(2).strip()
                if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
                    value = value[1:-1]
                values[match.group(1)] = value
    return values


def write_env(path, updates):
    """Preserve comments and unrelated settings; update only managed keys."""
    lines = path.read_text().splitlines() if path.exists() else []
    pending = dict(updates)
    output = []
    for line in lines:
        match = re.match(r"^([A-Za-z_][A-Za-z_0-9]*)=", line)
        if match and match.group(1) in updates:
            key = match.group(1)
            if key in pending:
                output.append(f"{key}={pending.pop(key)}")
        else:
            output.append(line)
    output.extend(f"{key}={value}" for key, value in pending.items())
    # Set restrictive permissions before writing secrets, including on first creation.
    fd = os.open(path, os.O_WRONLY | os.O_CREAT, 0o600)
    with os.fdopen(fd, "w") as stream:
        os.fchmod(stream.fileno(), 0o600)
        stream.truncate(0)
        stream.write("\n".join(output) + "\n")


def main():
    root_path = ROOT / ".env"
    values = read_env(root_path)
    defaults = {
        "POSTGRES_DB": "assetcare",
        "POSTGRES_USER": "assetcare_dev",
        "POSTGRES_PASSWORD": secrets.token_hex(32),
        "MINIO_ROOT_USER": "assetcare-" + secrets.token_hex(8),
        "MINIO_ROOT_PASSWORD": secrets.token_hex(32),
        "MINIO_BUCKET": "assetcare-inspections",
    }
    for key, default in defaults.items():
        if key not in values:
            values[key] = default
        if not values[key] or "replace" in values[key].lower() or "change_me" in values[key].lower():
            raise SystemExit(f"{key} is empty or a template placeholder. Remove that line to generate a value.")
    if values["POSTGRES_DB"] != "assetcare" or values["MINIO_BUCKET"] != "assetcare-inspections":
        raise SystemExit("Database and bucket names must match the AssetCare development configuration.")
    write_env(root_path, {key: values[key] for key in defaults})

    backend_path = ROOT / "backend/.env"
    backend = read_env(backend_path)
    settings = {
        key: backend.get(key, default)
        for key, default in {"HOST": "127.0.0.1", "PORT": "5000", "NODE_ENV": "development"}.items()
    }
    settings.update({
        "DATABASE_URL": "postgresql://{}:{}@127.0.0.1:5433/assetcare?schema=public".format(
            quote(values["POSTGRES_USER"], safe=""),
            quote(values["POSTGRES_PASSWORD"], safe=""),
        ),
        "MINIO_ENDPOINT": "127.0.0.1",
        "MINIO_PORT": "9000",
        "MINIO_USE_SSL": "false",
        "MINIO_ACCESS_KEY": values["MINIO_ROOT_USER"],
        "MINIO_SECRET_KEY": values["MINIO_ROOT_PASSWORD"],
        "MINIO_BUCKET": values["MINIO_BUCKET"],
    })
    write_env(backend_path, settings)
    print("Local environment files prepared with mode 600. Existing root credentials were preserved.")
    print("Backend database/storage settings synchronized; existing server settings preserved.")


if __name__ == "__main__":
    main()
