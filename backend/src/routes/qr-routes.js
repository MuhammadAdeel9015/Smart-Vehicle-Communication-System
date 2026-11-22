const express = require('express');
const { createQrController } = require('../controllers/qr-controller');
const { createRateLimiter } = require('../middleware/rate-limit');
const { validateBody } = require('../middleware/validate');
const { schemas } = require('../validators/schemas');

function createQrRoutes(qrService) {
  const router = express.Router();
  const controller = createQrController(qrService);
  router.post(
    '/validate',
    createRateLimiter({ windowMs: 60_000, max: 30 }),
    validateBody(schemas.qrValidate),
    controller.validate,
  );
  return router;
}

module.exports = { createQrRoutes };
