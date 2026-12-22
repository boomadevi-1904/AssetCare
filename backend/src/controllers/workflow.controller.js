import { getInspectionService } from '../services/inspection.service.js';
import { getMaintenanceService } from '../services/maintenance.service.js';
import { getNotificationService } from '../services/notification.service.js';
import { getDashboardService } from '../services/dashboard.service.js';
import { bodyFields, invalid, text, uuid } from '../utils/validation.js';
import { inspectionBody, inspectionQuery, maintenanceBody, maintenanceStatuses, oneOf, pageQuery, reviewBody } from '../utils/workflow-validation.js';
import { validatePhotos } from '../middleware/photos.middleware.js';

export function workflowControllers(options = {}) {
  const inspections = () => options.inspectionService ?? getInspectionService();
  const maintenance = () => options.maintenanceService ?? getMaintenanceService();
  const notifications = () => options.notificationService ?? getNotificationService();
  return {
    submit: async (req, res) => {
      let metadata;
      try { metadata = JSON.parse(req.body.metadata); } catch { invalid('Metadata must be JSON.'); }
      const data = inspectionBody(metadata);
      const photos = await validatePhotos(req.files);
      const result = await inspections().submit(req.user, data, photos);
      res.status(result.replayed ? 200 : 201).json(result);
    },
    inspections: async (req, res) => res.json(await inspections().list(req.user, inspectionQuery(req.query, req.user.role))),
    inspection: async (req, res) => res.json({ inspection: await inspections().get(req.user, uuid(req.params.id)) }),
    client: async (req, res) => res.json({ inspection: await inspections().byClient(req.user, uuid(req.params.clientId)) }),
    review: (status) => async (req, res) => res.json({ inspection: await inspections().review(req.user, uuid(req.params.id), status, reviewBody(req.body, status)) }),
    attachment: async (req, res) => {
      const data = await inspections().attachment(req.user, uuid(req.params.id), uuid(req.params.attachmentId));
      res.set({ 'Content-Type': data.mimeType, 'Content-Disposition': 'inline; filename="evidence.jpg"', 'X-Content-Type-Options': 'nosniff', 'Cache-Control': 'private, no-store' }).send(data.bytes);
    },
    maintenance: async (req, res) => {
      const query = pageQuery(req.query, ['status', 'assetId']);
      if (req.query.status) query.status = oneOf(req.query.status, maintenanceStatuses, 'status');
      if (req.query.assetId) query.assetId = uuid(req.query.assetId);
      res.json(await maintenance().list(req.user, query));
    },
    maintenanceDetail: async (req, res) => res.json({ maintenance: await maintenance().get(req.user, uuid(req.params.id)) }),
    createMaintenance: async (req, res) => res.status(201).json({ maintenance: await maintenance().create(req.user, maintenanceBody(req.body)) }),
    updateMaintenance: async (req, res) => res.json({ maintenance: await maintenance().update(req.user, uuid(req.params.id), maintenanceBody(req.body, true)) }),
    transition: (action) => async (req, res) => {
      bodyFields(req.body, action === 'start' ? [] : ['remarks']);
      const remarks = action === 'start' ? null : text(req.body.remarks, 5000, 'remarks');
      if (remarks !== null && remarks.length < 10) invalid('Use at least 10 characters of remarks.');
      res.json({ maintenance: await maintenance().transition(req.user, uuid(req.params.id), action, remarks) });
    },
    notifications: async (req, res) => res.json(await notifications().list(req.user, pageQuery(req.query))),
    unread: async (req, res) => res.json(await notifications().unread(req.user)),
    read: async (req, res) => res.json(await notifications().read(req.user, uuid(req.params.id))),
    readAll: async (req, res) => res.json(await notifications().readAll(req.user)),
    push: (remove = false) => async (req, res) => {
      bodyFields(req.body, remove ? ['token'] : ['token', 'platform']);
      const token = text(req.body.token, 4096, 'push token');
      if (token.length < 20 || /\s/.test(token)) invalid('Invalid push token.');
      res.json(remove ? await notifications().unregister(req.user, token) : await notifications().register(req.user, token, oneOf(req.body.platform, ['android'], 'platform')));
    },
    dashboard: async (req, res) => res.json(await (options.dashboardService ?? getDashboardService()).get(req.user)),
  };
}
