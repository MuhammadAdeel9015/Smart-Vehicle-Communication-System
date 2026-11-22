const express = require('express');
const { createVehicleController } = require('../controllers/vehicle-controller');
const { requireAuthentication, requireRoles } = require('../middleware/auth');
const { validateBody, validateIdParam } = require('../middleware/validate');
const { schemas } = require('../validators/schemas');

function createVehicleRoutes(authService, vehicleService, qrService) {
  const router = express.Router();
  const controller = createVehicleController(vehicleService, qrService);
  router.use(requireAuthentication(authService));
  router.get('/', requireRoles('owner'), controller.list);
  router.post('/', requireRoles('owner'), validateBody(schemas.vehicle), controller.create);
  router.post('/:id/qr-token', requireRoles('owner', 'admin'), validateIdParam(), controller.issueQr);
  router.get('/:id', requireRoles('owner', 'admin'), validateIdParam(), controller.get);
  router.patch('/:id', requireRoles('owner', 'admin'), validateIdParam(), validateBody(schemas.vehiclePatch), controller.update);
  router.delete('/:id', requireRoles('owner', 'admin'), validateIdParam(), controller.remove);
  return router;
}

module.exports = { createVehicleRoutes };
