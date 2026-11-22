const crypto = require('node:crypto');

function secretFromEnv(name, production) {
  const configured = process.env[name];
  if (configured && configured.length >= 32) return configured;
  if (production) {
    throw new Error(`${name} must be configured with at least 32 characters`);
  }
  return crypto.randomBytes(48).toString('base64url');
}

function loadConfig() {
  const production = process.env.NODE_ENV === 'production';
  return {
    environment: process.env.NODE_ENV || 'development',
    jwtSecret: secretFromEnv('JWT_SECRET', production),
    qrTokenSecret: secretFromEnv('QR_TOKEN_SECRET', production),
    corsOrigins: (process.env.CORS_ORIGINS || '')
      .split(',')
      .map((origin) => origin.trim())
      .filter(Boolean),
    bootstrapAdminEmail: process.env.BOOTSTRAP_ADMIN_EMAIL || '',
    bootstrapAdminPassword: process.env.BOOTSTRAP_ADMIN_PASSWORD || '',
    firebaseProjectId: process.env.FIREBASE_PROJECT_ID || '',
    firebaseServiceAccountJson: process.env.FIREBASE_SERVICE_ACCOUNT_JSON || '',
    googleApplicationCredentials: process.env.GOOGLE_APPLICATION_CREDENTIALS || '',
    rateLimitWindowMs: 60_000,
    rateLimitMax: 100,
  };
}

module.exports = { loadConfig };
