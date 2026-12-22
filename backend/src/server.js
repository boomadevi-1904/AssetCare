import { env } from './config/env.js';
import app from './app.js';
import { disconnectDatabase, readDatabaseUrl } from './config/database.js';
import { readStorageConfig } from './config/storage.js';
import { closeResources } from './services/shutdown.service.js';
import { readAuthConfig } from './config/auth.js';
import { startJobs } from './jobs/delivery.js';

// Fail on invalid configuration, but remain live if a configured dependency is down.
try {
  readDatabaseUrl();
  readStorageConfig();
  readAuthConfig();
} catch {
  console.error('Invalid backend configuration. Check backend/.env; values are not logged.');
  process.exit(1);
}

// Keeping the listener separate lets app.js be imported without opening a port.
const server = app.listen(env.port, env.host, () => {
  console.log(`AssetCare API listening at http://${env.host}:${env.port}`);
});
server.requestTimeout = 60000;
server.headersTimeout = 10000;
const stopJobs = startJobs();

server.on('error', (error) => {
  console.error(`Unable to start AssetCare API: ${error.message}`);
  process.exitCode = 1;
});

let stopping = false;
async function shutdown(signal) {
  if (stopping) return;
  stopping = true;
  const jobsStopped = stopJobs();
  console.log(`Received ${signal}; closing AssetCare API.`);
  try {
    await closeResources(server, async () => { await jobsStopped; await disconnectDatabase(); });
    console.log('HTTP server and database pool closed.');
    process.exit(0);
  } catch {
    console.error('Graceful shutdown could not complete within its deadline.');
    process.exit(1);
  }
}

process.once('SIGINT', shutdown);
process.once('SIGTERM', shutdown);
