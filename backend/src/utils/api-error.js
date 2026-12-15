export class ApiError extends Error {
  constructor(status, message) { super(message); this.status = status; }
}

export const databaseUnavailable = () => new ApiError(503, 'Database service is temporarily unavailable.');
