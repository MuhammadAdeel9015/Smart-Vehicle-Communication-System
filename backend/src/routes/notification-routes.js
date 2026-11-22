const express = require('express');
const { createNotificationController } = require('../controllers/notification-controller');
const { requireAuthentication } = require('../middleware/auth');
const { validateIdParam } = require('../middleware/validate');

function createNotificationRoutes(authService, notificationService) {
  const router = express.Router();
  const controller = createNotificationController(notificationService);
  router.use(requireAuthentication(authService));
  router.get('/', controller.list);
  router.patch('/read-all', controller.markAllRead);
  router.patch('/:id/read', validateIdParam(), controller.markRead);
  return router;
}

module.exports = { createNotificationRoutes };
