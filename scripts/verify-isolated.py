#!/usr/bin/env python3
"""Verify against a NEW temporary native PostgreSQL cluster, never the dev DB."""
import os
from pathlib import Path
import secrets
import shutil
import socket
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
backend = ROOT / 'backend'

def main():
    binaries = {name: shutil.which(name) for name in ['initdb', 'pg_ctl', 'createdb']}
    if not all(binaries.values()):
        raise SystemExit('Existing native PostgreSQL binaries are required; nothing installed or changed.')
    root = Path(tempfile.mkdtemp(prefix='assetcare-isolated-'))
    data = root / 'postgres'
    password_file = root / 'password'
    password = secrets.token_hex(32)
    password_file.write_text(password + '\n')
    password_file.chmod(0o600)
    with socket.socket() as listener:
        listener.bind(('127.0.0.1', 0))
        port = listener.getsockname()[1]
    started = False
    try:
        init = subprocess.run([binaries['initdb'], '-D', str(data), '--locale=C', '--encoding=UTF8', '--no-sync', '--wal-segsize=1', '--username=assetcare_test', '--auth-local=trust', '--auth-host=scram-sha-256', '--pwfile=' + str(password_file)], capture_output=True)
        if init.returncode:
            for line in init.stderr.decode(errors='replace').splitlines():
                if 'error:' in line: print(line.replace(password, '[redacted]'))
            raise RuntimeError('Isolated database initialization failed; details withheld.')
        options = f'-h 127.0.0.1 -p {port} -k {root} -c shared_buffers=16MB -c max_connections=20 -c min_wal_size=2MB -c max_wal_size=16MB'
        start = subprocess.run([binaries['pg_ctl'], '-D', str(data), '-l', str(root / 'server.log'), '-o', options, '-w', 'start'], capture_output=True)
        if start.returncode:
            raise RuntimeError('Isolated database startup failed; details withheld.')
        started = True
        env = {**os.environ, 'DATABASE_URL': f'postgresql://assetcare_test:{password}@127.0.0.1:{port}/assetcare?schema=public', 'NODE_ENV': 'development'}
        create = subprocess.run([binaries['createdb'], '-h', '127.0.0.1', '-p', str(port), '-U', 'assetcare_test', 'assetcare'], env={**env, 'PGPASSWORD': password}, capture_output=True)
        if create.returncode:
            raise RuntimeError('Isolated database creation failed; details withheld.')
        print('Using a newly initialized, isolated PostgreSQL cluster. Original services are untouched.', flush=True)
        for args in [['run', 'db:migrate'], ['run', 'db:status'], ['run', 'db:seed'], ['run', 'test:integration'], ['run', 'test:concurrency'], ['run', 'db:verify']]:
            command = subprocess.run(['npm', *args], cwd=backend, env=env, capture_output=True, text=True, timeout=180)
            print('npm ' + ' '.join(args) + ': ' + ('PASS' if command.returncode == 0 else 'FAIL'), flush=True)
            for line in command.stdout.splitlines():
                if line.startswith(('ℹ tests', 'ℹ pass', 'ℹ fail', '✔ ', '✖ ', 'Workflow fixture cleanup failed')) or 'Workflow fixture cleanup failed (code=' in line:
                    print(line[:250], flush=True)
            if command.returncode:
                raise RuntimeError('Isolated check failed; raw database errors withheld. Diagnose using the relevant test assertions.')
    finally:
        safe_to_remove = True
        if started or (data / 'postmaster.pid').exists():
            stopped = subprocess.run([binaries['pg_ctl'], '-D', str(data), '-m', 'fast', '-w', 'stop'], capture_output=True)
            if stopped.returncode:
                print('Temporary PostgreSQL could not stop; directory retained for safe recovery.', flush=True)
                safe_to_remove = False
        # Only the exact directory created by this invocation, containing only its test data.
        if safe_to_remove:
            shutil.rmtree(root)
            print('Isolated test process stopped and its temporary fixture directory removed.', flush=True)

if __name__ == '__main__':
    try:
        main()
    except (RuntimeError, subprocess.TimeoutExpired) as error:
        raise SystemExit(str(error) if isinstance(error, RuntimeError) else 'Isolated verification timed out; temporary resources cleaned.')
