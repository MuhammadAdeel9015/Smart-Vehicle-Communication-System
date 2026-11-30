const crypto = require('node:crypto');
const { Repository } = require('./repository');
const { conflict } = require('../utils/errors');

class MemoryRepository extends Repository {
  constructor() {
    super();
    this.users = new Map();
    this.vehicles = new Map();
    this.qrTokens = new Map();
    this.messages = new Map();
    this.complaints = new Map();
    this.notifications = new Map();
  }

  async healthCheck() {}

  get storageName() {
    return 'development-memory-only';
  }

  exportSnapshot() {
    return {
      format: 'smart-vehicle-memory-v1',
      exportedAt: new Date().toISOString(),
      users: [...this.users.values()].map((record) => ({ ...record })),
      vehicles: [...this.vehicles.values()].map((record) => ({ ...record })),
      qrTokens: [...this.qrTokens.values()].map((record) => ({ ...record })),
      messages: [...this.messages.values()].map((record) => ({ ...record })),
      complaints: [...this.complaints.values()].map((record) => ({ ...record })),
      notifications: [...this.notifications.values()]
        .flat()
        .map((record) => ({ ...record })),
    };
  }

  async createUser(user) {
    if ([...this.users.values()].some((record) => record.email === user.email)) {
      throw conflict('An account with this email already exists');
    }
    const record = { id: crypto.randomUUID(), createdAt: new Date().toISOString(), ...user };
    this.users.set(record.id, record);
    return { ...record };
  }

  async findUserByEmail(email) {
    const record = [...this.users.values()].find((user) => user.email === email);
    return record ? { ...record } : null;
  }

  async findUserById(id) {
    const record = this.users.get(id);
    return record ? { ...record } : null;
  }

  async listUsers() {
    return [...this.users.values()].map((record) => ({ ...record }));
  }

  async updateUser(id, changes) {
    const record = this.users.get(id);
    if (!record) return null;
    if (
      changes.email
      && [...this.users.values()].some((user) => user.id !== id && user.email === changes.email)
    ) {
      throw conflict('This email is already in use');
    }
    Object.assign(record, changes, { updatedAt: new Date().toISOString() });
    return { ...record };
  }

  async createVehicle(vehicle) {
    if ([...this.vehicles.values()].some((record) => record.plate === vehicle.plate)) {
      throw conflict('This plate number is already registered');
    }
    const record = {
      id: crypto.randomUUID(),
      qrVersion: 0,
      createdAt: new Date().toISOString(),
      ...vehicle,
    };
    this.vehicles.set(record.id, record);
    return { ...record };
  }

  async findVehicleById(id) {
    const record = this.vehicles.get(id);
    return record ? { ...record } : null;
  }

  async listVehicles() {
    return [...this.vehicles.values()].map((record) => ({ ...record }));
  }

  async listVehiclesByOwner(ownerId) {
    return [...this.vehicles.values()]
      .filter((record) => record.ownerId === ownerId)
      .map((record) => ({ ...record }));
  }

  async findVehicleByPlate(plate) {
    const record = [...this.vehicles.values()].find((vehicle) => vehicle.plate === plate);
    return record ? { ...record } : null;
  }

  async updateVehicle(id, changes) {
    const record = this.vehicles.get(id);
    if (!record) return null;
    Object.assign(record, changes, { updatedAt: new Date().toISOString() });
    return { ...record };
  }

  async deleteVehicle(id) {
    const existed = this.vehicles.delete(id);
    if (!existed) return false;
    this.qrTokens.delete(id);
    const messageIds = new Set();
    for (const [messageId, message] of this.messages) {
      if (message.vehicleId === id) {
        messageIds.add(messageId);
        this.messages.delete(messageId);
      }
    }
    for (const [complaintId, complaint] of this.complaints) {
      if (complaint.vehicleId === id) this.complaints.delete(complaintId);
    }
    for (const [userId, notifications] of this.notifications) {
      this.notifications.set(
        userId,
        notifications.filter((notification) => !messageIds.has(notification.resourceId)),
      );
    }
    return true;
  }

  async getOrCreateQrToken(vehicleId, createToken) {
    const vehicle = this.vehicles.get(vehicleId);
    if (!vehicle) return null;
    const existing = this.qrTokens.get(vehicleId);
    const isRevoked = Boolean(existing?.revokedAt);
    const version = existing && !isRevoked
      ? existing.version
      : (vehicle.qrVersion || 0) + 1;
    const issued = createToken({ ...vehicle, qrVersion: version }, version);
    const { token, ...stored } = issued;
    const previousTokenHashes = existing && !isRevoked
      ? [
        ...new Set([
          ...(existing.previousTokenHashes || []),
          ...(existing.tokenHash === issued.tokenHash ? [] : [existing.tokenHash]),
        ]),
      ]
      : [];
    Object.assign(vehicle, { qrVersion: version });
    this.qrTokens.set(vehicleId, {
      vehicleId,
      ...stored,
      previousTokenHashes,
    });
    return { vehicle: { ...vehicle }, token };
  }

  async findQrTokenByVehicleId(vehicleId) {
    const record = this.qrTokens.get(vehicleId);
    return record ? { ...record } : null;
  }

  async createMessage(message) {
    const record = { id: crypto.randomUUID(), createdAt: new Date().toISOString(), isRead: false, ...message };
    this.messages.set(record.id, record);
    return { ...record };
  }

  async findMessageById(id) {
    const record = this.messages.get(id);
    return record ? { ...record } : null;
  }

  async listMessages() {
    return [...this.messages.values()].map((record) => ({ ...record }));
  }

  async listMessagesByOwner(ownerId) {
    return [...this.messages.values()]
      .filter((record) => record.ownerId === ownerId)
      .map((record) => ({ ...record }));
  }

  async listMessagesBySender(senderId) {
    return [...this.messages.values()]
      .filter((record) => record.senderId === senderId)
      .map((record) => ({ ...record }));
  }

  async listMessagesByParticipant(userId) {
    return [...this.messages.values()]
      .filter((record) => (
        record.senderId === userId || record.recipientId === userId
      ))
      .map((record) => ({ ...record }));
  }

  async listMessagesByVehicle(vehicleId) {
    return [...this.messages.values()]
      .filter((record) => record.vehicleId === vehicleId)
      .map((record) => ({ ...record }));
  }

  async updateMessage(id, changes) {
    const record = this.messages.get(id);
    if (!record) return null;
    Object.assign(record, changes);
    return { ...record };
  }

  async createComplaint(complaint) {
    const record = {
      id: crypto.randomUUID(),
      status: 'pending',
      createdAt: new Date().toISOString(),
      ...complaint,
    };
    this.complaints.set(record.id, record);
    return { ...record };
  }

  async listComplaints() {
    return [...this.complaints.values()].map((record) => ({ ...record }));
  }

  async listComplaintsByVehicle(vehicleId) {
    return [...this.complaints.values()]
      .filter((record) => record.vehicleId === vehicleId)
      .map((record) => ({ ...record }));
  }

  async updateComplaint(id, changes) {
    const record = this.complaints.get(id);
    if (!record) return null;
    Object.assign(record, changes, { updatedAt: new Date().toISOString() });
    return { ...record };
  }

  async createNotification(notification) {
    const record = { id: crypto.randomUUID(), createdAt: new Date().toISOString(), isRead: false, ...notification };
    const current = this.notifications.get(record.userId) || [];
    this.notifications.set(record.userId, [record, ...current]);
    return { ...record };
  }

  async listNotifications(userId) {
    return (this.notifications.get(userId) || []).map((record) => ({ ...record }));
  }

  async markNotificationsRead(userId, notificationId) {
    const current = this.notifications.get(userId) || [];
    const notification = notificationId
      ? current.find((item) => item.id === notificationId)
      : null;
    if (notificationId && !notification) return false;
    for (const item of current) {
      if (!notificationId || item.id === notificationId) item.isRead = true;
    }
    return true;
  }

  async countUsers() {
    return this.users.size;
  }

  async countVehicles() {
    return this.vehicles.size;
  }

  async countMessages() {
    return this.messages.size;
  }

  async countPendingComplaints() {
    return [...this.complaints.values()].filter((item) => item.status === 'pending').length;
  }
}

module.exports = { MemoryRepository };
