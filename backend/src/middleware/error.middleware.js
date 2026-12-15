export function notFound(req, res) {
  res.status(404).json({ error: 'Route not found' });
}

// Express recognizes error middleware by its four parameters.
export function errorHandler(error, req, res, next) {
  if (res.headersSent) {
    return next(error);
  }

  // Database and SDK error objects may contain connection details. Never log them.
  console.error('Request failed; internal details withheld.');
  const status = error.status === 400 ? 400 : 500;
  res.status(status).json({
    error: status === 400 ? 'Invalid request' : 'Internal server error',
  });
}
