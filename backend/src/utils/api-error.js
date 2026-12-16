export class ApiError extends Error {
  constructor(status, message, code) { super(message); this.status = status; this.code = code; }
}

export const databaseUnavailable = () => new ApiError(503, 'Database service is temporarily unavailable.');
