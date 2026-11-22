const { asyncHandler } = require('../utils/async-handler');

function createAdminController(adminService) {
  return {
    dashboard: asyncHandler(async (req, res) => {
      res.json({ data: await adminService.dashboard() });
    }),
    users: asyncHandler(async (req, res) => {
      res.json({ data: await adminService.users() });
    }),
    vehicles: asyncHandler(async (req, res) => {
      res.json({ data: await adminService.vehicles() });
    }),
    messages: asyncHandler(async (req, res) => {
      res.json({ data: await adminService.messages() });
    }),
    complaints: asyncHandler(async (req, res) => {
      res.json({ data: await adminService.complaints() });
    }),
    updateComplaint: asyncHandler(async (req, res) => {
      res.json({ data: await adminService.updateComplaint(req.params.id, req.body.status) });
    }),
  };
}

module.exports = { createAdminController };
