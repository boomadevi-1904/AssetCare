import { applicationDefault, getApps, initializeApp } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';
import { getPrisma } from '../config/database.js';
import { getInspectionService } from '../services/inspection.service.js';

let messaging;
function getSender() {
  if (process.env.FIREBASE_ENABLED !== 'true') return null;
  if (!messaging) {
    const app = getApps()[0] ?? initializeApp({ credential: applicationDefault() });
    messaging = getMessaging(app);
  }
  return messaging;
}
export async function deliverOutbox(db = getPrisma(), sender = getSender(), { sendTimeoutMs = 10000 } = {}) {
  if (!sender) return { enabled: false, delivered: 0 };
  const now = new Date();
  const rows = await db.notificationOutbox.findMany({ where: { deliveredAt: null, availableAt: { lte: now }, OR: [{ leaseUntil: null }, { leaseUntil: { lte: now } }] }, take: 20, orderBy: { availableAt: 'asc' } });
  let delivered = 0;
  for (const row of rows) {
    const lease = new Date(Date.now() + 120000);
    const claim = await db.notificationOutbox.updateMany({ where: { id: row.id, deliveredAt: null, OR: [{ leaseUntil: null }, { leaseUntil: { lte: now } }] }, data: { leaseUntil: lease, attempts: { increment: 1 } } });
    if (!claim.count) continue;
    try {
      const notification = await db.notification.findUnique({ where: { id: row.notificationId }, select: { id: true, userId: true } });
      const tokens = await db.deviceToken.findMany({ where: { userId: notification.userId, isActive: true, user: { isActive: true }, OR: [{ deviceId: null }, { device: { isActive: true, revokedAt: null } }] }, select: { id: true, token: true } });
      // Generic content: no names, asset identifiers, remarks, photos or coordinates.
      for (const token of tokens) {
        let deadline;
        try {
          await Promise.race([
            sender.send({ fid: token.token, notification: { title: 'AssetCare update', body: 'Open AssetCare to view your notifications.' }, data: { notificationId: notification.id }, android: { notification: { channelId: 'assetcare_updates', tag: notification.id }, ttl: 3600000 } }),
            new Promise((_, reject) => { deadline = setTimeout(() => reject(new Error('Delivery deadline reached.')), sendTimeoutMs); }),
          ]);
        } catch (error) {
          if (['messaging/installation-id-not-registered', 'messaging/invalid-installation-id', 'messaging/registration-token-not-registered', 'messaging/invalid-registration-token'].includes(error.code)) await db.deviceToken.updateMany({ where: { id: token.id }, data: { isActive: false } });
          else throw error;
        } finally { clearTimeout(deadline); }
      }
      await db.notificationOutbox.updateMany({ where: { id: row.id, leaseUntil: lease }, data: { deliveredAt: new Date(), leaseUntil: null } });
      delivered++;
    } catch {
      // At-least-once push. The in-app event remains exactly once and durable.
      const delay = Math.min(3600000, 5000 * 2 ** Math.min(row.attempts, 10)) + Math.floor(Math.random() * 2000);
      await db.notificationOutbox.updateMany({ where: { id: row.id, leaseUntil: lease }, data: { leaseUntil: null, availableAt: new Date(Date.now() + delay) } });
    }
  }
  return { enabled: true, delivered };
}
export function startJobs() {
  let running = false, stopped = false;
  let activeWork = Promise.resolve();
  const tick = () => {
    if (running || stopped) return activeWork;
    running = true;
    activeWork = (async () => {
      try { await getInspectionService().reconcileObjects(); } catch { console.warn('Object reconciliation deferred; details withheld.'); }
      try { await deliverOutbox(); } catch { console.warn('Push delivery deferred; details withheld.'); }
    })().finally(() => { running = false; });
    return activeWork;
  };
  const timer = setInterval(tick, 30000); timer.unref();
  return () => { stopped = true; clearInterval(timer); return activeWork; };
}
