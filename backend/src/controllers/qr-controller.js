const { asyncHandler } = require('../utils/async-handler');

function createQrController(qrService) {
  return {
    validate: asyncHandler(async (req, res) => {
      res.json({ data: await qrService.validate(req.body.token) });
    }),
  };
}

module.exports = { createQrController };
