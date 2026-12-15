import { checkDatabase } from './database.service.js';
import { getStorageService } from './storage.service.js';

const defaultChecks = {
  database: () => checkDatabase(),
  storage: () => getStorageService().checkConnectivity(),
};

async function checkWithDeadline(check, timeoutMs) {
  let timer;
  try {
    return await Promise.race([
      Promise.resolve().then(check).then((ok) => ok ? 'connected' : 'unavailable', () => 'unavailable'),
      new Promise((resolve) => { timer = setTimeout(() => resolve('timeout'), timeoutMs); }),
    ]);
  } finally {
    clearTimeout(timer);
  }
}

export async function getReadiness({ checks = defaultChecks, timeoutMs = 2000 } = {}) {
  const [database, storage] = await Promise.all([
    checkWithDeadline(checks.database, timeoutMs), checkWithDeadline(checks.storage, timeoutMs),
  ]);
  const ready = database === 'connected' && storage === 'connected';
  return { status: ready ? 'ready' : 'not_ready', services: { database, storage } };
}
