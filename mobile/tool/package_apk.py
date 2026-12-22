#!/usr/bin/env python3
"""Verify and package the existing ARM64 debug APK; never builds or signs it."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument('--mode', choices=['demo', 'fullstack'], default='fullstack')
mode = parser.parse_args().mode
root = Path(__file__).resolve().parents[1]
version = re.search(r'^version:\s*(\S+)', (root / 'pubspec.yaml').read_text(), re.M).group(1)
commit = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip()
source = root / 'build/app/outputs/flutter-apk/app-debug.apk'
if not source.is_file():
    raise SystemExit('Build the ARM64 debug APK first. No artifact was packaged.')

sdk = os.environ.get('ANDROID_HOME') or os.environ.get('ANDROID_SDK_ROOT')
if not sdk:
    local = root / 'android/local.properties'
    match = re.search(r'^sdk.dir=(.+)$', local.read_text() if local.exists() else '', re.M)
    sdk = match.group(1) if match else ''
tools = sorted((Path(sdk) / 'build-tools').glob('*'), reverse=True)
tools = next((p for p in tools if (p / 'aapt').is_file() and (p / 'apksigner').is_file()), None)
if tools is None:
    raise SystemExit('Existing Android build-tools (aapt/apksigner) are required for verification.')
metadata = subprocess.check_output([str(tools / 'aapt'), 'dump', 'badging', str(source)], text=True)
signing = subprocess.check_output([str(tools / 'apksigner'), 'verify', '--verbose', '--print-certs', str(source)], text=True)
package = re.search(r"package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'", metadata)
min_sdk = re.search(r"^sdkVersion:'(\d+)'", metadata, re.M)
target_sdk = re.search(r"^targetSdkVersion:'(\d+)'", metadata, re.M)
abi = re.search(r'^native-code:(.+)$', metadata, re.M)
expected_id = 'com.assetcare.assetcare.demo' if mode == 'demo' else 'com.assetcare.assetcare'
expected_version, expected_code = version.split('+')
checks = [
    package and package.group(1) == expected_id,
    package and package.group(2) == expected_code and package.group(3) == expected_version,
    min_sdk and int(min_sdk.group(1)) >= 24,
    target_sdk,
    abi and abi.group(1).strip() == "'arm64-v8a'",
    'application-debuggable' in metadata,
    'CN=Android Debug' in signing,
]
if not all(checks):
    raise SystemExit('APK identity/version/ARM64/debug-signing checks failed; no artifact was packaged.')

target = root / 'build/distribution'
target.mkdir(parents=True, exist_ok=True)
artifact = target / f'AssetCare-{mode}-{version}-{commit[:12]}-arm64-debug.apk'
# A hard link avoids storing a duplicate APK locally. Cross-filesystem fallback is safe.
if artifact.exists():
    artifact.unlink()
try:
    os.link(source, artifact)
except OSError:
    shutil.copyfile(source, artifact)
checksum = hashlib.sha256()
with artifact.open('rb') as stream:
    for chunk in iter(lambda: stream.read(1024 * 1024), b''):
        checksum.update(chunk)
digest = checksum.hexdigest()
(target / 'SHA256SUMS.txt').write_text(f'{digest}  {artifact.name}\n')
(target / 'apk-metadata.txt').write_text(metadata)
(target / 'signing-info.txt').write_text(signing)
(target / 'build-info.json').write_text(json.dumps({
    'applicationId': package.group(1), 'appMode': mode, 'version': version,
    'commit': commit, 'buildType': 'debug', 'abi': 'arm64-v8a',
    'minSdk': int(min_sdk.group(1)), 'targetSdk': int(target_sdk.group(1)),
    'bytes': artifact.stat().st_size, 'sha256': digest,
    'signingVerified': True,
    'firebaseConfigurationPresent': (root / 'android/app/google-services.json').exists(),
    'sourceDirty': bool(subprocess.check_output(['git', 'status', '--porcelain'], cwd=root, text=True).strip()),
}, indent=2) + '\n')
print(f'Packaged {artifact.name}: {artifact.stat().st_size} bytes; SHA-256 {digest}')
