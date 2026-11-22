const { AppError } = require('../utils/errors');

function notFoundHandler(req, res, next) {
  next(new AppError(404, 'NOT_FOUND', 'The requested endpoint was not found'));
}

function errorHandler(error, req, res, next) {
  if (res.headersSent) return next(error);
  if (error instanceof SyntaxError && error.status === 400 && 'body' in error) {
    return res.status(400).json({
      error: { code: 'INVALID_JSON', message: 'Request body contains invalid JSON' },
    });
  }
  if (error.type === 'entity.too.large') {
    return res.status(413).json({
      error: { code: 'PAYLOAD_TOO_LARGE', message: 'Request body exceeds the 16 KB limit' },
    });
  }
  if (error instanceof AppError) {
    const response = {
      error: { code: error.code, message: error.message },
    };
    if (error.details) response.error.details = error.details;
    return res.status(error.status).json(response);
  }
  console.error('Unhandled API error:', error);
  return res.status(500).json({
    error: { code: 'INTERNAL_ERROR', message: 'An unexpected server error occurred' },
  });
}

module.exports = { notFoundHandler, errorHandler };
