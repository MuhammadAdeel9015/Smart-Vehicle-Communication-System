const express = require('express');
const { createAuthController } = require('../controllers/auth-controller');
const { requireAuthentication } = require('../middleware/auth');
const { createRateLimiter } = require('../middleware/rate-limit');
const { validateBody } = require('../middleware/validate');
const { schemas } = require('../validators/schemas');

function createAuthRoutes(authService) {
  const router = express.Router();
  const controller = createAuthController(authService);
  const authRateLimit = createRateLimiter({ windowMs: 60_000, max: 10 });
  router.post('/register', authRateLimit, validateBody(schemas.register), controller.register);
  router.post('/login', authRateLimit, validateBody(schemas.login), controller.login);
  router.get('/me', requireAuthentication(authService), controller.me);
  return router;
}

module.exports = { createAuthRoutes };
