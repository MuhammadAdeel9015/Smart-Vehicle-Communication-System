const crypto = require('node:crypto');
const { FieldPath } = require('firebase-admin/firestore');
const { Repository } = require('./repository');
const { conflict, notFound } = require('../utils/errors');

const PAGE_SIZE = 250;
const WRITE_BATCH_SIZE = 400;
const IN_QUERY_SIZE = 30;

function hashKey(value) {
  return crypto.createHash('sha256').update(value).digest('hex');
}

function recordFromSnapshot(snapshot) {
  return snapshot.exists ? { ...snapshot.data(), id: snapshot.id } : null;
}

function chunks(items, size) {
  const result = [];
  for (let index = 0; index < items.length; index += size) {
    result.push(items.slice(index, index + size));
  }
  return result;
}

function requireSnapshotArray(snapshot, key, optional = false) {
  const value = snapshot[key];
  if (optional && value === undefined) return [];
  if (!Array.isArray(value)) {
    throw new TypeError(`Memory export field "${key}" must be an array.`);
  }
  return value;
}

function isUuid(value) {
  return typeof value === 'string'
    && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);
}

function requireText(record, key, label) {
  if (typeof record[key] !== 'string' || record[key].length === 0) {
    throw new TypeError(`Memory export contains an invalid ${label}.${key}.`);
  }
}

function requireTimestamp(record, key, label) {
  requireText(record, key, label);
  if (!Number.isFinite(Date.parse(record[key]))) {
    throw new TypeError(`Memory export contains an invalid ${label}.${key}.`);
  }
}

class FirestoreRepository extends Repository {
  constructor({ firestore, pageSize = PAGE_SIZE }) {
    super();
    if (!firestore) throw new TypeError('A Firestore instance is required.');
    this.firestore = firestore;
    this.pageSize = pageSize;
    this.users = firestore.collection('users');
    this.vehicles = firestore.collection('vehicles');
    this.qrTokens = firestore.collection('qrTokens');
    this.messages = firestore.collection('messages');
    this.complaints = firestore.collection('complaints');
    this.notifications = firestore.collection('notifications');
    this.emailIndexes = firestore.collection('emailIndexes');
    this.plateIndexes = firestore.collection('plateIndexes');
  }

  async importSnapshot(snapshot) {
    if (!snapshot || snapshot.format !== 'smart-vehicle-memory-v1') {
      throw new TypeError('Unsupported Smart Vehicle memory export format.');
    }

    const records = {
      users: requireSnapshotArray(snapshot, 'users'),
      vehicles: requireSnapshotArray(snapshot, 'vehicles'),
      qrTokens: requireSnapshotArray(snapshot, 'qrTokens', true),
      messages: requireSnapshotArray(snapshot, 'messages'),
      complaints: requireSnapshotArray(snapshot, 'complaints'),
      notifications: requireSnapshotArray(snapshot, 'notifications'),
    };
    const userIds = new Set();
    const emails = new Set();
    for (const user of records.users) {
      if (!user || !isUuid(user.id)) throw new TypeError('Memory export contains an invalid user id.');
      requireText(user, 'name', 'user');
      requireText(user, 'email', 'user');
      requireText(user, 'passwordHash', 'user');
      requireTimestamp(user, 'createdAt', 'user');
      if (!['owner', 'public', 'admin'].includes(user.role)) {
        throw new TypeError('Memory export contains an invalid user role.');
      }
      if (user.email !== user.email.trim().toLowerCase() || emails.has(user.email)) {
        throw new TypeError('Memory export contains a duplicate or non-normalized email.');
      }
      if (userIds.has(user.id)) throw new TypeError('Memory export contains a duplicate user id.');
      userIds.add(user.id);
      emails.add(user.email);
    }

    const vehiclesById = new Map();
    const plates = new Set();
    for (const vehicle of records.vehicles) {
      if (!vehicle || !isUuid(vehicle.id)) {
        throw new TypeError('Memory export contains an invalid vehicle id.');
      }
      requireText(vehicle, 'ownerId', 'vehicle');
      requireText(vehicle, 'make', 'vehicle');
      requireText(vehicle, 'model', 'vehicle');
      requireText(vehicle, 'color', 'vehicle');
      requireText(vehicle, 'plate', 'vehicle');
      requireTimestamp(vehicle, 'createdAt', 'vehicle');
      if (!userIds.has(vehicle.ownerId) || !Number.isInteger(vehicle.year)) {
        throw new TypeError('Memory export contains an invalid vehicle relationship or year.');
      }
      if (vehicle.plate !== vehicle.plate.trim().toUpperCase() || plates.has(vehicle.plate)) {
        throw new TypeError('Memory export contains a duplicate or non-normalized plate.');
      }
      if (vehicle.qrVersion !== undefined && !Number.isInteger(vehicle.qrVersion)) {
        throw new TypeError('Memory export contains an invalid QR version.');
      }
      if (vehiclesById.has(vehicle.id)) {
        throw new TypeError('Memory export contains a duplicate vehicle id.');
      }
      vehiclesById.set(vehicle.id, vehicle);
      plates.add(vehicle.plate);
    }

    const qrTokensByVehicle = new Map();
    for (const qrToken of records.qrTokens) {
      if (
        !qrToken
        || !vehiclesById.has(qrToken.vehicleId)
        || !/^[a-f0-9]{64}$/i.test(qrToken.tokenHash || '')
        || !Number.isInteger(qrToken.version)
      ) {
        throw new TypeError('Memory export contains an invalid QR-token record.');
      }
      requireTimestamp(qrToken, 'issuedAt', 'QR token');
      if (qrToken.expiresAt !== undefined) {
        requireTimestamp(qrToken, 'expiresAt', 'QR token');
      }
      if (
        qrToken.previousTokenHashes !== undefined
        && (!Array.isArray(qrToken.previousTokenHashes)
          || qrToken.previousTokenHashes.some((hash) => !/^[a-f0-9]{64}$/i.test(hash)))
      ) {
        throw new TypeError('Memory export contains invalid previous QR-token hashes.');
      }
      if (qrToken.revokedAt !== null && qrToken.revokedAt !== undefined) {
        requireTimestamp(qrToken, 'revokedAt', 'QR token');
      }
      if (qrTokensByVehicle.has(qrToken.vehicleId)) {
        throw new TypeError('Memory export contains multiple active QR-token records for one vehicle.');
      }
      qrTokensByVehicle.set(qrToken.vehicleId, qrToken);
    }

    const messageIds = new Set();
    for (const message of records.messages) {
      const vehicle = message && vehiclesById.get(message.vehicleId);
      if (!message || !isUuid(message.id) || !vehicle) {
        throw new TypeError('Memory export contains an invalid message or vehicle relationship.');
      }
      requireText(message, 'ownerId', 'message');
      requireText(message, 'senderId', 'message');
      requireText(message, 'content', 'message');
      requireTimestamp(message, 'createdAt', 'message');
      if (
        message.ownerId !== vehicle.ownerId
        || !userIds.has(message.senderId)
        || typeof message.isRead !== 'boolean'
        || messageIds.has(message.id)
      ) {
        throw new TypeError('Memory export contains an invalid message relationship or state.');
      }
      messageIds.add(message.id);
    }

    const complaintIds = new Set();
    for (const complaint of records.complaints) {
      const vehicle = complaint && vehiclesById.get(complaint.vehicleId);
      if (!complaint || !isUuid(complaint.id) || !vehicle) {
        throw new TypeError('Memory export contains an invalid complaint or vehicle relationship.');
      }
      requireText(complaint, 'ownerId', 'complaint');
      requireText(complaint, 'content', 'complaint');
      requireTimestamp(complaint, 'createdAt', 'complaint');
      if (
        complaint.ownerId !== vehicle.ownerId
        || !['pending', 'reviewed', 'resolved', 'rejected'].includes(complaint.status)
        || complaintIds.has(complaint.id)
      ) {
        throw new TypeError('Memory export contains an invalid complaint relationship or status.');
      }
      complaintIds.add(complaint.id);
    }

    const notificationIds = new Set();
    for (const notification of records.notifications) {
      if (!notification || !isUuid(notification.id)) {
        throw new TypeError('Memory export contains an invalid notification id.');
      }
      requireText(notification, 'userId', 'notification');
      requireText(notification, 'title', 'notification');
      requireText(notification, 'body', 'notification');
      requireTimestamp(notification, 'createdAt', 'notification');
      if (
        !userIds.has(notification.userId)
        || typeof notification.isRead !== 'boolean'
        || (notification.resourceId && !messageIds.has(notification.resourceId))
        || notificationIds.has(notification.id)
      ) {
        throw new TypeError('Memory export contains an invalid notification relationship or state.');
      }
      notificationIds.add(notification.id);
    }

    const emptyChecks = await Promise.all([
      this._count(this.users),
      this._count(this.vehicles),
      this._count(this.qrTokens),
      this._count(this.messages),
      this._count(this.complaints),
      this._count(this.notifications),
      this._count(this.emailIndexes),
      this._count(this.plateIndexes),
    ]);
    if (emptyChecks.some((count) => count !== 0)) {
      throw new Error('Memory export import requires an empty Firestore database.');
    }

    const userWrites = records.users.flatMap((user) => [
      [this.users.doc(user.id), user],
      [this._emailIndex(user.email), { userId: user.id }],
    ]);
    const vehicleWrites = records.vehicles.flatMap((vehicle) => [
      [this.vehicles.doc(vehicle.id), { ...vehicle, _deleting: false }],
      [this._plateIndex(vehicle.plate), { vehicleId: vehicle.id }],
    ]);
    const qrWrites = records.qrTokens.map((qrToken) => [
      this.qrTokens.doc(qrToken.vehicleId),
      { ...qrToken },
    ]);
    const messageWrites = records.messages.map((message) => [
      this.messages.doc(message.id),
      message,
    ]);
    const complaintWrites = records.complaints.map((complaint) => [
      this.complaints.doc(complaint.id),
      complaint,
    ]);
    const notificationWrites = records.notifications.map((notification) => [
      this.notifications.doc(notification.id),
      notification,
    ]);

    for (const writes of [
      userWrites,
      vehicleWrites,
      qrWrites,
      messageWrites,
      complaintWrites,
      notificationWrites,
    ]) {
      await this._setEntries(writes);
    }
    return Object.fromEntries(
      Object.entries(records).map(([key, values]) => [key, values.length]),
    );
  }

  get storageName() {
    return 'firestore';
  }

  async healthCheck() {
    await this.firestore.collection('_health').doc('connectivity').get();
  }

  async _readAllSnapshots(query, direction = 'asc', field = 'createdAt') {
    const records = [];
    let cursor = null;
    while (true) {
      let pageQuery = field === '__name__'
        ? query.orderBy(FieldPath.documentId(), direction).limit(this.pageSize)
        : query
          .orderBy(field, direction)
          .orderBy(FieldPath.documentId(), direction)
          .limit(this.pageSize);
      if (cursor) pageQuery = pageQuery.startAfter(cursor);
      const page = await pageQuery.get();
      records.push(...page.docs);
      if (page.size < this.pageSize) return records;
      cursor = page.docs[page.docs.length - 1];
    }
  }

  async _records(query, direction = 'asc') {
    const snapshots = await this._readAllSnapshots(query, direction);
    return snapshots.map(recordFromSnapshot);
  }

  async _deleteSnapshots(snapshots) {
    for (const group of chunks(snapshots, WRITE_BATCH_SIZE)) {
      const batch = this.firestore.batch();
      for (const snapshot of group) batch.delete(snapshot.ref);
      await batch.commit();
    }
  }

  async _setEntries(entries) {
    for (const group of chunks(entries, WRITE_BATCH_SIZE)) {
      const batch = this.firestore.batch();
      for (const [reference, value] of group) batch.set(reference, value);
      await batch.commit();
    }
  }

  async _deleteQuery(query, field = 'createdAt') {
    const snapshots = await this._readAllSnapshots(query, 'asc', field);
    await this._deleteSnapshots(snapshots);
    return snapshots;
  }

  _emailIndex(email) {
    return this.emailIndexes.doc(hashKey(email));
  }

  _plateIndex(plate) {
    return this.plateIndexes.doc(hashKey(plate));
  }

  async createUser(user) {
    const id = crypto.randomUUID();
    const record = {
      id,
      createdAt: new Date().toISOString(),
      ...user,
    };
    const userRef = this.users.doc(id);
    const emailRef = this._emailIndex(record.email);

    await this.firestore.runTransaction(async (transaction) => {
      const [emailSnapshot, userSnapshot] = await Promise.all([
        transaction.get(emailRef),
        transaction.get(userRef),
      ]);
      if (emailSnapshot.exists) {
        throw conflict('An account with this email already exists');
      }
      if (userSnapshot.exists) {
        throw new Error('Generated user identifier already exists.');
      }
      transaction.set(userRef, record);
      transaction.set(emailRef, { userId: id });
    });
    return record;
  }

  async findUserByEmail(email) {
    const indexSnapshot = await this._emailIndex(email).get();
    if (!indexSnapshot.exists) return null;
    const userId = indexSnapshot.get('userId');
    if (typeof userId !== 'string') {
      throw new Error('Firestore email index is invalid.');
    }
    const user = await this.findUserById(userId);
    if (!user || user.email !== email) {
      throw new Error('Firestore email index is inconsistent.');
    }
    return user;
  }

  async findUserById(id) {
    return recordFromSnapshot(await this.users.doc(id).get());
  }

  async listUsers() {
    return this._records(this.users);
  }

  async updateUser(id, changes) {
    const userRef = this.users.doc(id);
    return this.firestore.runTransaction(async (transaction) => {
      const userSnapshot = await transaction.get(userRef);
      if (!userSnapshot.exists) return null;
      const current = recordFromSnapshot(userSnapshot);
      const emailChanged = changes.email !== undefined && changes.email !== current.email;
      const newEmailRef = emailChanged ? this._emailIndex(changes.email) : null;
      const oldEmailRef = emailChanged ? this._emailIndex(current.email) : null;
      const [newEmailSnapshot, oldEmailSnapshot] = emailChanged
        ? await Promise.all([
            transaction.get(newEmailRef),
            transaction.get(oldEmailRef),
          ])
        : [null, null];

      if (newEmailSnapshot?.exists && newEmailSnapshot.get('userId') !== id) {
        throw conflict('This email is already in use');
      }
      if (oldEmailSnapshot?.exists && oldEmailSnapshot.get('userId') !== id) {
        throw new Error('Firestore email index is inconsistent.');
      }

      const updated = {
        ...changes,
        updatedAt: new Date().toISOString(),
      };
      transaction.update(userRef, updated);
      if (emailChanged) {
        transaction.set(newEmailRef, { userId: id });
        transaction.delete(oldEmailRef);
      }
      return { ...current, ...updated };
    });
  }

  async createVehicle(vehicle) {
    const id = crypto.randomUUID();
    const record = {
      id,
      qrVersion: 0,
      createdAt: new Date().toISOString(),
      ...vehicle,
    };
    const vehicleRef = this.vehicles.doc(id);
    const plateRef = this._plateIndex(record.plate);

    await this.firestore.runTransaction(async (transaction) => {
      const [plateSnapshot, vehicleSnapshot] = await Promise.all([
        transaction.get(plateRef),
        transaction.get(vehicleRef),
      ]);
      if (plateSnapshot.exists) {
        throw conflict('This plate number is already registered');
      }
      if (vehicleSnapshot.exists) {
        throw new Error('Generated vehicle identifier already exists.');
      }
      transaction.set(vehicleRef, record);
      transaction.set(plateRef, { vehicleId: id });
    });
    return record;
  }

  async findVehicleById(id) {
    return recordFromSnapshot(await this.vehicles.doc(id).get());
  }

  async listVehicles() {
    return (await this._records(this.vehicles)).filter((vehicle) => !vehicle._deleting);
  }

  async listVehiclesByOwner(ownerId) {
    const query = this.vehicles.where('ownerId', '==', ownerId);
    return (await this._records(query)).filter((vehicle) => !vehicle._deleting);
  }

  async findVehicleByPlate(plate) {
    const indexSnapshot = await this._plateIndex(plate).get();
    if (!indexSnapshot.exists) return null;
    const vehicleId = indexSnapshot.get('vehicleId');
    if (typeof vehicleId !== 'string') {
      throw new Error('Firestore plate index is invalid.');
    }
    const vehicle = await this.findVehicleById(vehicleId);
    if (!vehicle || vehicle.plate !== plate) {
      throw new Error('Firestore plate index is inconsistent.');
    }
    return vehicle;
  }

  async updateVehicle(id, changes) {
    const vehicleRef = this.vehicles.doc(id);
    return this.firestore.runTransaction(async (transaction) => {
      const vehicleSnapshot = await transaction.get(vehicleRef);
      if (!vehicleSnapshot.exists) return null;
      const current = recordFromSnapshot(vehicleSnapshot);
      if (current._deleting) throw notFound('Vehicle was not found');
      const plateChanged = changes.plate !== undefined && changes.plate !== current.plate;
      const newPlateRef = plateChanged ? this._plateIndex(changes.plate) : null;
      const oldPlateRef = plateChanged ? this._plateIndex(current.plate) : null;
      const [newPlateSnapshot, oldPlateSnapshot] = plateChanged
        ? await Promise.all([
            transaction.get(newPlateRef),
            transaction.get(oldPlateRef),
          ])
        : [null, null];

      if (newPlateSnapshot?.exists && newPlateSnapshot.get('vehicleId') !== id) {
        throw conflict('This plate number is already registered');
      }
      if (oldPlateSnapshot?.exists && oldPlateSnapshot.get('vehicleId') !== id) {
        throw new Error('Firestore plate index is inconsistent.');
      }

      const updated = {
        ...changes,
        updatedAt: new Date().toISOString(),
      };
      transaction.update(vehicleRef, updated);
      if (plateChanged) {
        transaction.set(newPlateRef, { vehicleId: id });
        transaction.delete(oldPlateRef);
      }
      return { ...current, ...updated };
    });
  }

  async deleteVehicle(id) {
    const vehicleRef = this.vehicles.doc(id);
    const qrRef = this.qrTokens.doc(id);
    const initial = await this.firestore.runTransaction(async (transaction) => {
      const [vehicleSnapshot, qrSnapshot] = await Promise.all([
        transaction.get(vehicleRef),
        transaction.get(qrRef),
      ]);
      if (!vehicleSnapshot.exists) return null;
      const vehicle = recordFromSnapshot(vehicleSnapshot);
      const now = new Date().toISOString();
      if (!vehicle._deleting) {
        transaction.update(vehicleRef, {
          _deleting: true,
          qrVersion: (vehicle.qrVersion || 0) + 1,
          updatedAt: now,
        });
      }
      if (qrSnapshot.exists) {
        transaction.set(qrRef, { revokedAt: now }, { merge: true });
      }
      return vehicle;
    });
    if (!initial) return false;

    const messages = await this._deleteQuery(
      this.messages.where('vehicleId', '==', id),
    );
    await this._deleteQuery(this.complaints.where('vehicleId', '==', id));

    const messageIds = messages.map((snapshot) => snapshot.id);
    for (const ids of chunks(messageIds, IN_QUERY_SIZE)) {
      await this._deleteQuery(
        this.notifications.where('resourceId', 'in', ids),
      );
    }

    return this.firestore.runTransaction(async (transaction) => {
      const currentSnapshot = await transaction.get(vehicleRef);
      if (!currentSnapshot.exists) return false;
      const current = recordFromSnapshot(currentSnapshot);
      const plateRef = this._plateIndex(current.plate);
      const plateSnapshot = await transaction.get(plateRef);
      if (plateSnapshot.exists && plateSnapshot.get('vehicleId') === id) {
        transaction.delete(plateRef);
      }
      transaction.delete(qrRef);
      transaction.delete(vehicleRef);
      return true;
    });
  }

  async getOrCreateQrToken(vehicleId, createToken) {
    const vehicleRef = this.vehicles.doc(vehicleId);
    const qrRef = this.qrTokens.doc(vehicleId);
    return this.firestore.runTransaction(async (transaction) => {
      const [vehicleSnapshot, qrSnapshot] = await Promise.all([
        transaction.get(vehicleRef),
        transaction.get(qrRef),
      ]);
      if (!vehicleSnapshot.exists) return null;
      const current = recordFromSnapshot(vehicleSnapshot);
      if (current._deleting) return null;
      const existing = qrSnapshot.exists ? recordFromSnapshot(qrSnapshot) : null;
      const isRevoked = Boolean(existing?.revokedAt);
      const version = existing && !isRevoked
        ? existing.version
        : (current.qrVersion || 0) + 1;
      const tokenRecord = createToken(current, version);
      const updated = { qrVersion: version };
      const { token, ...storedTokenRecord } = tokenRecord;
      const previousTokenHashes = existing && !isRevoked
        ? [
          ...new Set([
            ...(existing.previousTokenHashes || []),
            ...(existing.tokenHash === tokenRecord.tokenHash ? [] : [existing.tokenHash]),
          ]),
        ]
        : [];
      if (current.qrVersion !== version) transaction.update(vehicleRef, updated);
      transaction.set(qrRef, {
        vehicleId,
        ...storedTokenRecord,
        previousTokenHashes,
      });
      return { vehicle: { ...current, ...updated }, token };
    });
  }

  async findQrTokenByVehicleId(vehicleId) {
    return recordFromSnapshot(await this.qrTokens.doc(vehicleId).get());
  }

  async createMessage(message) {
    const id = crypto.randomUUID();
    const record = {
      id,
      createdAt: new Date().toISOString(),
      isRead: false,
      ...message,
    };
    const messageRef = this.messages.doc(id);
    const vehicleRef = this.vehicles.doc(record.vehicleId);
    await this.firestore.runTransaction(async (transaction) => {
      const vehicleSnapshot = await transaction.get(vehicleRef);
      if (!vehicleSnapshot.exists || vehicleSnapshot.get('_deleting')) {
        throw notFound('Vehicle was not found');
      }
      transaction.set(messageRef, record);
    });
    return record;
  }

  async findMessageById(id) {
    return recordFromSnapshot(await this.messages.doc(id).get());
  }

  async listMessages() {
    return this._records(this.messages, 'desc');
  }

  async listMessagesByOwner(ownerId) {
    return this._records(this.messages.where('ownerId', '==', ownerId), 'desc');
  }

  async listMessagesBySender(senderId) {
    return this._records(this.messages.where('senderId', '==', senderId), 'desc');
  }

  async listMessagesByParticipant(userId) {
    const [sent, received] = await Promise.all([
      this._records(this.messages.where('senderId', '==', userId), 'desc'),
      this._records(this.messages.where('recipientId', '==', userId), 'desc'),
    ]);
    return [...new Map(
      [...sent, ...received].map((message) => [message.id, message]),
    ).values()];
  }

  async listMessagesByVehicle(vehicleId) {
    return this._records(this.messages.where('vehicleId', '==', vehicleId));
  }

  async updateMessage(id, changes) {
    const messageRef = this.messages.doc(id);
    return this.firestore.runTransaction(async (transaction) => {
      const snapshot = await transaction.get(messageRef);
      if (!snapshot.exists) return null;
      transaction.update(messageRef, changes);
      return { ...recordFromSnapshot(snapshot), ...changes };
    });
  }

  async createComplaint(complaint) {
    const id = crypto.randomUUID();
    const record = {
      id,
      status: 'pending',
      createdAt: new Date().toISOString(),
      ...complaint,
    };
    const complaintRef = this.complaints.doc(id);
    const vehicleRef = this.vehicles.doc(record.vehicleId);
    await this.firestore.runTransaction(async (transaction) => {
      const vehicleSnapshot = await transaction.get(vehicleRef);
      if (!vehicleSnapshot.exists || vehicleSnapshot.get('_deleting')) {
        throw notFound('Vehicle was not found');
      }
      transaction.set(complaintRef, record);
    });
    return record;
  }

  async listComplaints() {
    return this._records(this.complaints, 'desc');
  }

  async listComplaintsByVehicle(vehicleId) {
    return this._records(this.complaints.where('vehicleId', '==', vehicleId));
  }

  async updateComplaint(id, changes) {
    const complaintRef = this.complaints.doc(id);
    return this.firestore.runTransaction(async (transaction) => {
      const snapshot = await transaction.get(complaintRef);
      if (!snapshot.exists) return null;
      const updated = { ...changes, updatedAt: new Date().toISOString() };
      transaction.update(complaintRef, updated);
      return { ...recordFromSnapshot(snapshot), ...updated };
    });
  }

  async createNotification(notification) {
    const id = crypto.randomUUID();
    const record = {
      id,
      createdAt: new Date().toISOString(),
      isRead: false,
      ...notification,
    };
    const notificationRef = this.notifications.doc(id);
    await this.firestore.runTransaction(async (transaction) => {
      if (record.resourceId) {
        const messageSnapshot = await transaction.get(
          this.messages.doc(record.resourceId),
        );
        if (!messageSnapshot.exists) throw notFound('Message was not found');
      }
      transaction.set(notificationRef, record);
    });
    return record;
  }

  async listNotifications(userId) {
    return this._records(
      this.notifications.where('userId', '==', userId),
      'desc',
    );
  }

  async markNotificationsRead(userId, notificationId) {
    if (notificationId) {
      const notificationRef = this.notifications.doc(notificationId);
      return this.firestore.runTransaction(async (transaction) => {
        const snapshot = await transaction.get(notificationRef);
        if (!snapshot.exists || snapshot.get('userId') !== userId) return false;
        transaction.update(notificationRef, { isRead: true });
        return true;
      });
    }

    const snapshots = await this._readAllSnapshots(
      this.notifications.where('userId', '==', userId),
      'asc',
    );
    for (const group of chunks(snapshots, WRITE_BATCH_SIZE)) {
      const batch = this.firestore.batch();
      for (const snapshot of group) batch.update(snapshot.ref, { isRead: true });
      await batch.commit();
    }
    return true;
  }

  async countUsers() {
    return this._count(this.users);
  }

  async countVehicles() {
    return this._count(this.vehicles);
  }

  async countMessages() {
    return this._count(this.messages);
  }

  async countPendingComplaints() {
    return this._count(this.complaints.where('status', '==', 'pending'));
  }

  async _count(query) {
    const result = await query.count().get();
    return result.data().count;
  }
}

module.exports = { FirestoreRepository };
