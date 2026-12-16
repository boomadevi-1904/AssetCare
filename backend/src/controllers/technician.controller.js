import { getTechnicianService } from '../services/technician.service.js';
import { getTechnicianAuthService } from '../services/technician-auth.service.js';
import { technicianBody, technicianQuery } from '../utils/technician-validation.js';
import { uuid } from '../utils/validation.js';
export function technicianAction(action, options = {}) {
  return async (req, res) => {
    const service = options.technicianService ?? getTechnicianService();
    const actor = req.user;
    const id = req.params.id ? uuid(req.params.id) : null;
    let result;
    switch (action) {
      case 'list': return res.json(await service.list(technicianQuery(req.query)));
      case 'get': return res.json({ technician: await service.get(id) });
      case 'create': return res.status(201).json({ technician: await service.create(actor, technicianBody(req.body)) });
      case 'update': return res.json({ technician: await service.update(actor, id, technicianBody(req.body, true)) });
      case 'devices': return res.json({ devices: await service.devices(id) });
      case 'revokeDevice': return res.json(await service.revokeDevice(actor, id, uuid(req.params.deviceId)));
      case 'activation-code': case 'reset-pin':
        result = await (options.technicianAuthService ?? getTechnicianAuthService()).issue(actor, id, action === 'reset-pin'); return res.json(result);
      default: return res.json({ technician: await service[action](actor, id) });
    }
  };
}
