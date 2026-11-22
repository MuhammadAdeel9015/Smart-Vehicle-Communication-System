const express = require('express');
const { createAuthController } = require('../controllers/auth-controller');
const { requireAuthentication } = require('../middleware/auth');
const { validateBody } = require('../middleware/validate');
const { schemas } = require('../validators/schemas');

function createUserRoutes(authService) {
  const router = express.Router();
  const controller = createAuthController(authService);
  router.use(requireAuthentication(authService));
  router.get('/me', controller.me);
  router.patch('/me', validateBody(schemas.profile), controller.updateProfile);
  return router;
}

module.exports = { createUserRoutes };
