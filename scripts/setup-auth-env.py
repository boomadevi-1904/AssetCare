#!/usr/bin/env python3
"""Prepare ignored development authentication values without printing them."""
from pathlib import Path
import runpy
import secrets

root = Path(__file__).resolve().parent.parent
helpers = runpy.run_path(str(root / 'scripts/setup-env.py'))
path = root / 'backend/.env'
existing = helpers['read_env'](path)
if existing.get('NODE_ENV', 'development') != 'development':
    raise SystemExit('Development auth setup is disabled outside NODE_ENV=development.')
defaults = {
    'JWT_SECRET': secrets.token_hex(32), 'AUTH_PEPPER': secrets.token_hex(32),
    'JWT_ACCESS_TTL_SECONDS': '3600', 'JWT_ISSUER': 'assetcare-api',
    'JWT_AUDIENCE': 'assetcare-mobile', 'BCRYPT_ROUNDS': '12',
    'CORS_ALLOWED_ORIGINS': 'http://localhost:5173,http://127.0.0.1:5173',

}
updates = {key: existing.get(key, value) for key, value in defaults.items()}
if any(not value or 'replace_with_' in value for value in updates.values()):
    raise SystemExit('Remove placeholder lines from backend/.env before generating missing values.')
helpers['write_env'](path, updates)
print('Ignored backend authentication settings prepared with mode 600; existing values preserved.')
print('No accounts are provisioned. Use the interactive administrator bootstrap for a fresh database.')
