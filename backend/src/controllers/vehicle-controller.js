const { asyncHandler } = require('../utils/async-handler');

function createVehicleController(vehicleService, qrService) {
  return {
    list: asyncHandler(async (req, res) => {
      res.json({ data: await vehicleService.list(req.user.id) });
    }),
    create: asyncHandler(async (req, res) => {
      res.status(201).json({ data: await vehicleService.create(req.user.id, req.body) });
    }),
    get: asyncHandler(async (req, res) => {
      res.json({ data: await vehicleService.get(req.params.id, req.user) });
    }),
    update: asyncHandler(async (req, res) => {
      res.json({ data: await vehicleService.update(req.params.id, req.user, req.body) });
    }),
    remove: asyncHandler(async (req, res) => {
      await vehicleService.remove(req.params.id, req.user);
      res.status(204).end();
    }),
    issueQr: asyncHandler(async (req, res) => {
      const ownerId = req.user.role === 'admin' ? 'admin' : req.user.id;
      res.status(201).json({ data: await qrService.issue(req.params.id, ownerId) });
    }),
  };
}

module.exports = { createVehicleController };
