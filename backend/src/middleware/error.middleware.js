import { ApiError } from '../utils/api-error.js';

export function notFound(req, res) {
  res.status(404).json({ error: 'Route not found' });
}

// Express recognizes error middleware by its four parameters.
export function errorHandler(error, req, res, next) {
  if (res.headersSent) {
    return next(error);
  }

  // Database and SDK error objects may contain connection details. Never log them.
  const expected = error instanceof ApiError;
  const status = expected ? error.status : [400, 413, 415].includes(error.status) ? error.status : 500;
  if (!expected && status >= 500) console.error(JSON.stringify({ event: 'request_failed', requestId: req.requestId, status }));
  res.status(status).json({
    error: expected ? error.message : status < 500 ? 'Invalid request' : 'Internal server error',
    ...(expected && (['DEVICE_REVOKED', 'ACCOUNT_DISABLED', 'REACTIVATION_REQUIRED'].includes(error.code) || (error.status === 409 && error.code === 'ASSET_INACTIVE')) ? { code: error.code } : {}),
  });
}
