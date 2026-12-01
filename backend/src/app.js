const express = require('express');
const helmet = require('helmet');
const { loadConfig } = require('./config');
const { createFirestore } = require('./firebase/admin');
const { FirestoreRepository } = require('./repositories/firestore-repository');
const { AuthService } = require('./services/auth-service');
const { VehicleService } = require('./services/vehicle-service');
const { QrService } = require('./services/qr-service');
const { CommunicationService } = require('./services/communication-service');
const { NotificationService } = require('./services/notification-service');
const { AdminService } = require('./services/admin-service');
const { createRateLimiter } = require('./middleware/rate-limit');
const { notFoundHandler, errorHandler } = require('./middleware/error-handler');
const { createAuthRoutes } = require('./routes/auth-routes');
const { createUserRoutes } = require('./routes/user-routes');
const { createVehicleRoutes } = require('./routes/vehicle-routes');
const { createQrRoutes } = require('./routes/qr-routes');
const { createMessageRoutes } = require('./routes/message-routes');
const { createNotificationRoutes } = require('./routes/notification-routes');
const { createAdminRoutes } = require('./routes/admin-routes');

function createApp(options = {}) {
  const config = options.config || loadConfig();
  const repository = options.repository || new FirestoreRepository({
    firestore: createFirestore(config),
  });
  const authService = new AuthService(repository, config);
  const vehicleService = new VehicleService(repository);
  const qrService = new QrService(repository, config.qrTokenSecret);
  const communicationService = new CommunicationService(repository, qrService);
  const notificationService = new NotificationService(repository);
  const adminService = new AdminService(repository);
  const app = express();

  app.set('trust proxy', 1);
  app.disable('x-powered-by');
  app.use(helmet());
  app.use((req, res, next) => {
    const origin = req.get('origin');
    if (origin && !config.corsOrigins.includes(origin)) {
      return res.status(403).json({
        error: { code: 'ORIGIN_NOT_ALLOWED', message: 'This origin is not allowed' },
      });
    }
    if (origin) {
      res.set('Access-Control-Allow-Origin', origin);
      res.set('Vary', 'Origin');
      res.set('Access-Control-Allow-Methods', 'GET,POST,PATCH,DELETE,OPTIONS');
      res.set('Access-Control-Allow-Headers', 'Authorization,Content-Type');
    }
    if (req.method === 'OPTIONS') return res.status(204).end();
    return next();
  });
  app.use(express.json({ limit: '16kb', strict: true }));
  app.use('/api', createRateLimiter({
    windowMs: config.rateLimitWindowMs,
    max: config.rateLimitMax,
  }));
  app.get('/', (req, res) => {
    res.json({ data: { status: 'ok' } });
  });
  app.use((req, res, next) => {
    Promise.resolve(app.locals.ready).then(() => next(), next);
  });

  app.get('/api/health', (req, res) => {
    res.json({
      data: {
        status: 'ok',
        storage: repository.storageName,
        timestamp: new Date().toISOString(),
      },
    });
  });
  app.use('/api/auth', createAuthRoutes(authService));
  app.use('/api/users', createUserRoutes(authService));
  app.use('/api/vehicles', createVehicleRoutes(authService, vehicleService, qrService));
  app.use('/api/qr', createQrRoutes(qrService));
  app.use('/api/messages', createMessageRoutes(authService, communicationService));
  app.use('/api/notifications', createNotificationRoutes(authService, notificationService));
  app.use('/api/admin', createAdminRoutes(authService, adminService));
  app.use(notFoundHandler);
  app.use(errorHandler);

  app.locals.ready = Promise.all([
    repository.healthCheck(),
    authService.bootstrapAdmin(),
  ]);
  app.locals.repository = repository;
  app.locals.services = { authService, vehicleService, qrService, communicationService };
  return app;
}

module.exports = createApp;
module.exports.createApp = createApp;
