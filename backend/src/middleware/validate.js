const { badRequest } = require('../utils/errors');

function validateBody(schema) {
  return (req, res, next) => {
    const body = req.body;
    if (!body || typeof body !== 'object' || Array.isArray(body)) {
      return next(badRequest('Request body must be a JSON object'));
    }

    const issues = [];
    if (Object.keys(body).length === 0) issues.push('At least one field is required');
    for (const key of Object.keys(body)) {
      if (!Object.hasOwn(schema, key)) issues.push(`${key} is not allowed`);
    }
    for (const [key, rule] of Object.entries(schema)) {
      const present = Object.hasOwn(body, key);
      if (rule.required && !present) issues.push(`${key} is required`);
      if (present && !rule.validate(body[key])) issues.push(`${key} is invalid`);
    }

    if (issues.length) return next(badRequest('Request validation failed', issues));
    return next();
  };
}

function validateIdParam(param = 'id') {
  return (req, res, next) => {
    const id = req.params[param];
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(id)) {
      return next(badRequest(`${param} must be a valid identifier`));
    }
    return next();
  };
}

module.exports = { validateBody, validateIdParam };
