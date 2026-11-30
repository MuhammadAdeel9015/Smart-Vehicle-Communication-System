const crypto = require('node:crypto');
const { signToken, verifyToken } = require('../utils/crypto');
const { notFound, unauthorized } = require('../utils/errors');

const QR_PURPOSE = 'smart-vehicle-public';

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

function publicVehicle(vehicle, ownerPhone = null) {
  return {
    id: vehicle.id,
    make: vehicle.make,
    model: vehicle.model,
    year: vehicle.year,
    color: vehicle.color,
    ownerPhone,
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
    const issued = await this.repository.getOrCreateQrToken(vehicleId, (current, version) => {
      const token = signToken({
        purpose: QR_PURPOSE,
        vehicleId: current.id,
        version,
      }, this.secret);
      return {
        token,
        tokenHash: tokenDigest(token),
        version,
        issuedAt: new Date().toISOString(),
        revokedAt: null,
      };
    });
    if (!issued) throw notFound('Vehicle was not found');
    return { token: issued.token };
  }

  async validate(token) {
    const payload = verifyToken(token, this.secret);
    if (
      !payload
      || payload.purpose !== QR_PURPOSE
      || typeof payload.vehicleId !== 'string'
      || !Number.isInteger(payload.version)
    ) {
      throw unauthorized('QR token is invalid');
    }
    const [vehicle, record] = await Promise.all([
      this.repository.findVehicleById(payload.vehicleId),
      this.repository.findQrTokenByVehicleId(payload.vehicleId),
    ]);
    const digest = tokenDigest(token);
    if (
      !vehicle
      || vehicle._deleting
      || vehicle.qrVersion !== payload.version
      || !record
      || record.version !== payload.version
      || record.revokedAt
      || ![
        record.tokenHash,
        ...(Array.isArray(record.previousTokenHashes)
          ? record.previousTokenHashes
          : []),
      ].some((storedDigest) => digestMatches(storedDigest, digest))
    ) {
      throw unauthorized('QR token is invalid or has been revoked');
    }
    const owner = await this.repository.findUserById(vehicle.ownerId);
    return publicVehicle(vehicle, owner?.phone || null);
  }

  async resolveForOwner(ownerId, token) {
    const vehicle = await this.validate(token);
    const record = await this.repository.findVehicleById(vehicle.id);
    return { publicVehicle: vehicle, vehicle: record, ownerId: record.ownerId };
  }
}

module.exports = { QrService, publicVehicle };
