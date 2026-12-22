#!/usr/bin/env python3
"""Package a debug artifact with version, source commit and SHA-256."""
from pathlib import Path
import hashlib
import json
import re
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
version = re.search(r'^version:\s*(\S+)', (root / 'pubspec.yaml').read_text(), re.M).group(1)
commit = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip()
source = root / 'build/app/outputs/flutter-apk/app-debug.apk'
if not source.is_file():
    raise SystemExit('Build the ARM64 debug APK first.')
target = root / 'build/distribution'
target.mkdir(parents=True, exist_ok=True)
artifact = target / f'AssetCare-{version}-{commit[:12]}-arm64-debug.apk'
shutil.copyfile(source, artifact)
checksum = hashlib.sha256()
with artifact.open('rb') as stream:
    for chunk in iter(lambda: stream.read(1024 * 1024), b''):
        checksum.update(chunk)
digest = checksum.hexdigest()
(target / 'SHA256SUMS.txt').write_text(f'{digest}  {artifact.name}\n')
(target / 'build-info.json').write_text(json.dumps({'applicationId': 'com.assetcare.assetcare', 'version': version, 'commit': commit, 'buildType': 'debug', 'abi': 'arm64-v8a', 'bytes': artifact.stat().st_size, 'sha256': digest, 'firebaseConfigurationPresent': (root / 'android/app/google-services.json').exists(), 'sourceDirty': bool(subprocess.check_output(['git', 'status', '--porcelain'], cwd=root, text=True).strip())}, indent=2) + '\n')
print(f'Packaged {artifact.name}: {artifact.stat().st_size} bytes; SHA-256 {digest}')
