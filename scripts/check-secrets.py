#!/usr/bin/env python3
"""Local review: report only paths/categories, never matched values."""
from pathlib import Path
import re
import subprocess

root = Path(__file__).resolve().parents[1]
def git(*args):
    return subprocess.check_output(['git', *args], cwd=root)

actual = []
for name in ['.env', 'backend/.env']:
    path = root / name
    if not path.exists():
        continue
    for line in path.read_text().splitlines():
        key, separator, value = line.partition('=')
        if separator and re.search(r'PASSWORD|SECRET|PEPPER|ACCESS_KEY|DATABASE_URL', key):
            value = value.strip().strip('\"\'')
            if len(value) >= 12 and not value.startswith('replace_'):
                actual.append(value.encode())

patterns = {
    'private key': re.compile(rb'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----'),
    'AWS access identifier': re.compile(rb'\b(?:AKIA|ASIA)[A-Z0-9]{16}\b'),
    'literal bcrypt credential': re.compile(rb'\$2[aby]\$\d{2}\$[./A-Za-z0-9]{53}'),
    'literal JWT': re.compile(rb'\beyJ[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{32,}\b'),
}
paths = set(git('ls-files', '-z').split(b'\0')) | set(git('ls-files', '--others', '--exclude-standard', '-z').split(b'\0'))
failures = []
for raw in sorted(paths):
    if not raw: continue
    relative = raw.decode()
    path = root / relative
    if not path.is_file(): continue
    data = path.read_bytes()
    if any(secret in data for secret in actual): failures.append((relative, 'actual local setting'))
    for category, pattern in patterns.items():
        if pattern.search(data): failures.append((relative, category))
    if re.search(r'(^|/)(\.env|google-services\.json|key\.properties)$|\.(apk|aab|jks|keystore|sqlite3?|db)$', relative):
        failures.append((relative, 'sensitive/generated file eligible for Git'))

# Search committed text in memory; do not relay historical patch contents.
history = git('log', '--all', '-p', '--format=')
if any(secret in history for secret in actual) or any(pattern.search(history) for pattern in patterns.values()):
    failures.append(('Git history', 'credential candidate; stop affected push and rotate/review privately'))

if failures:
    for path, category in failures: print(f'REVIEW REQUIRED: {path} ({category}); value withheld.')
    raise SystemExit(1)
print(f'PASS: {len(paths) - (b"" in paths)} eligible files and committed text reviewed; no candidate values printed.')
print('This targeted scan is not proof of absence of every secret format.')
