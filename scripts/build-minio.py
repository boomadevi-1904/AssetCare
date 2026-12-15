#!/usr/bin/env python3
"""Build public, pinned inputs without changing global Docker credentials."""

import json
import os
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parent.parent
host = subprocess.check_output(
    ["docker", "context", "inspect", "--format", "{{.Endpoints.docker.Host}}"],
    text=True,
).strip()
environment = os.environ.copy()
environment.pop("DOCKER_CONTEXT", None)
with tempfile.TemporaryDirectory(prefix="assetcare-docker-") as directory:
    config = Path(directory) / "config.json"
    config.write_text(json.dumps({"cliPluginsExtraDirs": [
        str(Path.home() / ".docker/cli-plugins"),
        "/Applications/Docker.app/Contents/Resources/cli-plugins",
    ]}))
    config.chmod(0o600)
    result = subprocess.run([
        "docker", "--config", directory, "--host", host,
        "compose", "--progress", "plain", "build", "minio",
    ], cwd=root, env=environment, timeout=1200)
    raise SystemExit(result.returncode)
