const express = require('express');
const { createMessageController } = require('../controllers/message-controller');
const { requireAuthentication, requireRoles } = require('../middleware/auth');
const { validateBody, validateIdParam } = require('../middleware/validate');
const { schemas } = require('../validators/schemas');

function createMessageRoutes(authService, communicationService) {
  const router = express.Router();
  const controller = createMessageController(communicationService);
  router.use(requireAuthentication(authService));
  router.post('/', requireRoles('public'), validateBody(schemas.message), controller.send);
  router.post('/complaints', requireRoles('public'), validateBody(schemas.complaint), controller.complain);
  router.post(
    '/:id/reply',
    requireRoles('owner'),
    validateIdParam(),
    validateBody(schemas.messageReply),
    controller.reply,
  );
  router.get('/', requireRoles('owner', 'public'), controller.history);
  router.patch('/:id/read', requireRoles('owner'), validateIdParam(), controller.markRead);
  return router;
}

module.exports = { createMessageRoutes };
