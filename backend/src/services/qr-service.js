const crypto = require('node:crypto');
const { signToken, verifyToken } = require('../utils/crypto');
const { notFound, unauthorized } = require('../utils/errors');

const QR_PURPOSE = 'smart-vehicle-public';
const QR_LIFETIME_SECONDS = 60 * 60 * 24 * 30;

function tokenDigest(token) {
  return crypto.createHash('sha256').update(token).digest('hex');
}

function digestMatches(storedDigest, suppliedDigest) {
  if (
    typeof storedDigest !== 'string'
    || !/^[a-f0-9]{64}$/i.test(storedDigest)
    || storedDigest.length !== suppliedDigest.length
  ) {
    return false;
  }
  return crypto.timingSafeEqual(
    Buffer.from(storedDigest, 'hex'),
    Buffer.from(suppliedDigest, 'hex'),
  );
}

function publicVehicle(vehicle) {
  return {
    id: vehicle.id,
    make: vehicle.make,
    model: vehicle.model,
    year: vehicle.year,
    color: vehicle.color,
  };
}

class QrService {
  constructor(repository, secret) {
    this.repository = repository;
    this.secret = secret;
  }

  async issue(vehicleId, ownerId) {
    const vehicle = await this.repository.findVehicleById(vehicleId);
    if (!vehicle) throw notFound('Vehicle was not found');
    if (vehicle.ownerId !== ownerId && ownerId !== 'admin') throw notFound('Vehicle was not found');
    const issued = await this.repository.rotateQrToken(vehicleId, (current, version) => {
      const issuedAt = Math.floor(Date.now() / 1000);
      const expiresAt = new Date(
        (issuedAt + QR_LIFETIME_SECONDS) * 1000,
      ).toISOString();
      const token = signToken({
        purpose: QR_PURPOSE,
        vehicleId: current.id,
        version,
        iat: issuedAt,
        exp: issuedAt + QR_LIFETIME_SECONDS,
        nonce: crypto.randomBytes(12).toString('base64url'),
      }, this.secret);
      return {
        token,
        tokenHash: tokenDigest(token),
        version,
        issuedAt: new Date(issuedAt * 1000).toISOString(),
        expiresAt,
        revokedAt: null,
      };
    });
    if (!issued) throw notFound('Vehicle was not found');
    return { token: issued.token, expiresAt: issued.expiresAt };
  }

  async validate(token) {
    const payload = verifyToken(token, this.secret);
    if (
      !payload
      || payload.purpose !== QR_PURPOSE
      || typeof payload.vehicleId !== 'string'
      || !Number.isInteger(payload.version)
      || !Number.isInteger(payload.exp)
      || payload.exp <= Math.floor(Date.now() / 1000)
    ) {
      throw unauthorized('QR token is invalid or expired');
    }
    const [vehicle, record] = await Promise.all([
      this.repository.findVehicleById(payload.vehicleId),
      this.repository.findQrTokenByVehicleId(payload.vehicleId),
    ]);
    const now = Date.now();
    const recordedExpiry = record ? Date.parse(record.expiresAt) : NaN;
    if (
      !vehicle
      || vehicle._deleting
      || vehicle.qrVersion !== payload.version
      || !record
      || record.version !== payload.version
      || record.revokedAt
      || !Number.isFinite(recordedExpiry)
      || recordedExpiry <= now
      || !digestMatches(record.tokenHash, tokenDigest(token))
    ) {
      throw unauthorized('QR token is invalid or has been revoked');
    }
    return publicVehicle(vehicle);
  }

  async resolveForOwner(ownerId, token) {
    const vehicle = await this.validate(token);
    const record = await this.repository.findVehicleById(vehicle.id);
    return { publicVehicle: vehicle, vehicle: record, ownerId: record.ownerId };
  }
}

module.exports = { QrService, publicVehicle };
