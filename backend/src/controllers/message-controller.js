const { asyncHandler } = require('../utils/async-handler');

function createMessageController(communicationService) {
  return {
    send: asyncHandler(async (req, res) => {
      res.status(201).json({ data: await communicationService.sendMessage(req.user, req.body) });
    }),
    reply: asyncHandler(async (req, res) => {
      res.status(201).json({
        data: await communicationService.replyToMessage(
          req.user,
          req.params.id,
          req.body,
        ),
      });
    }),
    history: asyncHandler(async (req, res) => {
      res.json({ data: await communicationService.history(req.user) });
    }),
    markRead: asyncHandler(async (req, res) => {
      res.json({ data: await communicationService.markRead(req.user, req.params.id) });
    }),
    complain: asyncHandler(async (req, res) => {
      res.status(201).json({ data: await communicationService.createComplaint(req.user, req.body) });
    }),
  };
}

module.exports = { createMessageController };
