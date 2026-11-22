const { asyncHandler } = require('../utils/async-handler');

function createNotificationController(notificationService) {
  return {
    list: asyncHandler(async (req, res) => {
      res.json({ data: await notificationService.list(req.user.id) });
    }),
    markRead: asyncHandler(async (req, res) => {
      res.json({ data: await notificationService.markRead(req.user.id, req.params.id) });
    }),
    markAllRead: asyncHandler(async (req, res) => {
      res.json({ data: await notificationService.markAllRead(req.user.id) });
    }),
  };
}

module.exports = { createNotificationController };
