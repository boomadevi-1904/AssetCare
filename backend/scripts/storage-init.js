import { getStorageService } from '../src/services/storage.service.js';

try {
  const storage = getStorageService();
  await storage.ensureBucket();
  await storage.checkConnectivity();
  console.log('Private inspection bucket is ready; anonymous bucket policy is absent.');
} catch {
  console.error('Storage initialization failed. Check local configuration and container health.');
  process.exitCode = 1;
}
