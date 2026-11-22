const { asyncHandler } = require('../utils/async-handler');

function createAuthController(authService) {
  return {
    register: asyncHandler(async (req, res) => {
      res.set('Cache-Control', 'no-store');
      res.status(201).json({ data: await authService.register(req.body) });
    }),
    login: asyncHandler(async (req, res) => {
      res.set('Cache-Control', 'no-store');
      res.json({ data: await authService.login(req.body) });
    }),
    me: (req, res) => res.json({ data: req.user }),
    updateProfile: asyncHandler(async (req, res) => {
      res.json({ data: await authService.updateProfile(req.user.id, req.body) });
    }),
  };
}

module.exports = { createAuthController };
