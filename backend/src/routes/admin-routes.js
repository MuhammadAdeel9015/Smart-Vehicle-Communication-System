const express = require('express');
const { createAdminController } = require('../controllers/admin-controller');
const { requireAuthentication, requireRoles } = require('../middleware/auth');
const { validateBody, validateIdParam } = require('../middleware/validate');
const { schemas } = require('../validators/schemas');

function createAdminRoutes(authService, adminService) {
  const router = express.Router();
  const controller = createAdminController(adminService);
  router.use(requireAuthentication(authService), requireRoles('admin'));
  router.get('/dashboard', controller.dashboard);
  router.get('/users', controller.users);
  router.get('/vehicles', controller.vehicles);
  router.get('/messages', controller.messages);
  router.get('/complaints', controller.complaints);
  router.patch('/complaints/:id', validateIdParam(), validateBody(schemas.complaintStatus), controller.updateComplaint);
  return router;
}

module.exports = { createAdminRoutes };
