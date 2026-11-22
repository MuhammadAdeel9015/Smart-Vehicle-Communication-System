const { conflict, forbidden, notFound } = require('../utils/errors');

const privateVehicle = (vehicle) => {
  const result = { ...vehicle };
  delete result.qrVersion;
  delete result._deleting;
  return result;
};

class VehicleService {
  constructor(repository) {
    this.repository = repository;
  }

  async list(ownerId) {
    return (await this.repository.listVehiclesByOwner(ownerId)).map(privateVehicle);
  }

  async get(id, user) {
    const vehicle = await this.repository.findVehicleById(id);
    if (
      !vehicle
      || vehicle._deleting
      || (user.role !== 'admin' && vehicle.ownerId !== user.id)
    ) {
      throw notFound('Vehicle was not found');
    }
    return privateVehicle(vehicle);
  }

  async create(ownerId, values) {
    await this.ensureUniquePlate(values.plate);
    return privateVehicle(await this.repository.createVehicle({
      ...values,
      make: values.make.trim(),
      model: values.model.trim(),
      color: values.color.trim(),
      plate: values.plate.trim().toUpperCase(),
      ownerId,
    }));
  }

  async update(id, user, values) {
    const vehicle = await this.repository.findVehicleById(id);
    if (!vehicle) throw notFound('Vehicle was not found');
    if (user.role !== 'admin' && vehicle.ownerId !== user.id) throw forbidden();
    if (values.plate && values.plate.trim().toUpperCase() !== vehicle.plate) {
      await this.ensureUniquePlate(values.plate, id);
    }
    const changes = { ...values };
    for (const field of ['make', 'model', 'color']) {
      if (changes[field] !== undefined) changes[field] = changes[field].trim();
    }
    if (changes.plate !== undefined) changes.plate = changes.plate.trim().toUpperCase();
    return privateVehicle(await this.repository.updateVehicle(id, changes));
  }

  async remove(id, user) {
    const vehicle = await this.repository.findVehicleById(id);
    if (!vehicle) throw notFound('Vehicle was not found');
    if (user.role !== 'admin' && vehicle.ownerId !== user.id) throw forbidden();
    await this.repository.deleteVehicle(id);
  }

  async ensureUniquePlate(plate, exceptId) {
    const normalized = plate.trim().toUpperCase();
    const existing = await this.repository.findVehicleByPlate(normalized);
    if (existing && existing.id !== exceptId) {
      throw conflict('This plate number is already registered');
    }
  }
}

module.exports = { VehicleService, privateVehicle };
