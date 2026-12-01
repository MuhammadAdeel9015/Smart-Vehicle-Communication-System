const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { createApp } = require('../src/app');
const { MemoryRepository } = require('../src/repositories/memory-repository');
const { QrService } = require('../src/services/qr-service');
const { signToken } = require('../src/utils/crypto');

const baseConfig = {
  environment: 'test',
  jwtSecret: 'test-jwt-secret-that-is-long-enough-123456',
  qrTokenSecret: 'test-qr-secret-that-is-long-enough-654321',
  corsOrigins: [],
  bootstrapAdminEmail: '',
  bootstrapAdminPassword: '',
  rateLimitWindowMs: 60_000,
  rateLimitMax: 500,
};

async function startApi(t, overrides = {}) {
  const app = createApp({
    config: { ...baseConfig, ...overrides },
    repository: new MemoryRepository(),
  });
  await app.locals.ready;
  const server = app.listen(0, '127.0.0.1');
  await new Promise((resolve) => server.once('listening', resolve));
  t.after(() => new Promise((resolve, reject) => {
    server.close((error) => error ? reject(error) : resolve());
  }));
  return `http://127.0.0.1:${server.address().port}`;
}

async function request(baseUrl, path, options = {}) {
  const headers = { ...options.headers };
  if (options.token) headers.Authorization = `Bearer ${options.token}`;
  if (options.body !== undefined) headers['Content-Type'] = 'application/json';
  const response = await fetch(`${baseUrl}${path}`, {
    method: options.method || 'GET',
    headers,
    body: options.body === undefined ? undefined : JSON.stringify(options.body),
  });
  const data = response.status === 204 ? null : await response.json();
  return { status: response.status, data, headers: response.headers };
}

async function register(baseUrl, role, email, phone) {
  const response = await request(baseUrl, '/api/auth/register', {
    method: 'POST',
    body: {
      name: `${role} user`,
      email,
      password: 'a-unique-long-password',
      role,
      ...(phone ? { phone } : {}),
    },
  });
  assert.equal(response.status, 201);
  return response.data.data;
}

test('health endpoint reports temporary storage and security headers', async (t) => {
  const baseUrl = await startApi(t);
  const response = await request(baseUrl, '/api/health');

  assert.equal(response.status, 200);
  assert.equal(response.data.data.status, 'ok');
  assert.equal(response.data.data.storage, 'development-memory-only');
  assert.equal(response.headers.get('x-content-type-options'), 'nosniff');
  assert.equal(response.headers.get('x-powered-by'), null);
});

test('root endpoint responds while repository readiness is pending', async (t) => {
  const repository = new MemoryRepository();
  repository.healthCheck = () => new Promise(() => {});
  const app = createApp({ config: baseConfig, repository });
  const server = app.listen(0, '127.0.0.1');
  await new Promise((resolve) => server.once('listening', resolve));
  t.after(() => new Promise((resolve, reject) => {
    server.close((error) => {
      if (error) reject(error);
      else resolve();
    });
  }));

  const response = await request(
    `http://127.0.0.1:${server.address().port}`,
    '/',
  );
  assert.equal(response.status, 200);
  assert.deepEqual(response.data, { data: { status: 'ok' } });
});

test('API rate limits return a structured 429 response', async (t) => {
  const baseUrl = await startApi(t, { rateLimitMax: 2 });
  assert.equal((await request(baseUrl, '/api/health')).status, 200);
  assert.equal((await request(baseUrl, '/api/health')).status, 200);
  const limited = await request(baseUrl, '/api/health');
  assert.equal(limited.status, 429);
  assert.equal(limited.data.error.code, 'RATE_LIMITED');
});

test('legacy QR tokens remain valid after their original expiry', async () => {
  const repository = new MemoryRepository();
  const owner = await repository.createUser({
    name: 'QR owner',
    email: 'legacy-qr-owner@example.test',
    passwordHash: 'unused',
    role: 'owner',
    phone: '555-0100',
  });
  const vehicle = await repository.createVehicle({
    make: 'Honda',
    model: 'Civic',
    year: 2022,
    color: 'White',
    plate: 'LEG-123',
    ownerId: owner.id,
  });
  const token = signToken({
    purpose: 'smart-vehicle-public',
    vehicleId: vehicle.id,
    version: 1,
    iat: 1,
    exp: 2,
    nonce: 'legacy-token-nonce',
  }, baseConfig.qrTokenSecret);
  const tokenHash = crypto.createHash('sha256').update(token).digest('hex');
  await repository.updateVehicle(vehicle.id, { qrVersion: 1 });
  repository.qrTokens.set(vehicle.id, {
    vehicleId: vehicle.id,
    tokenHash,
    version: 1,
    issuedAt: new Date(1_000).toISOString(),
    expiresAt: new Date(2_000).toISOString(),
    revokedAt: null,
  });

  const result = await new QrService(repository, baseConfig.qrTokenSecret)
    .validate(token);

  assert.equal(result.ownerPhone, '555-0100');
  assert.equal(result.id, vehicle.id);
});

test('registration, login, and profile endpoints validate data and issue JWTs', async (t) => {
  const baseUrl = await startApi(t);
  const owner = await register(baseUrl, 'owner', 'owner@example.test');
  const me = await request(baseUrl, '/api/auth/me', { token: owner.token });
  assert.equal(me.status, 200);
  assert.equal(me.data.data.role, 'owner');
  assert.equal(Object.hasOwn(me.data.data, 'passwordHash'), false);

  const login = await request(baseUrl, '/api/auth/login', {
    method: 'POST',
    body: { email: 'OWNER@example.test', password: 'a-unique-long-password' },
  });
  assert.equal(login.status, 200);
  assert.equal(login.data.data.user.id, owner.user.id);

  const profile = await request(baseUrl, '/api/users/me', {
    method: 'PATCH',
    token: owner.token,
    body: { name: 'Updated Owner', phone: '555-0101' },
  });
  assert.equal(profile.data.data.name, 'Updated Owner');
  assert.equal(profile.data.data.phone, '555-0101');

  const adminSignup = await request(baseUrl, '/api/auth/register', {
    method: 'POST',
    body: {
      name: 'Attacker',
      email: 'attacker@example.test',
      password: 'a-unique-long-password',
      role: 'admin',
    },
  });
  assert.equal(adminSignup.status, 400);
  assert.equal(adminSignup.data.error.code, 'BAD_REQUEST');
  const duplicate = await request(baseUrl, '/api/auth/register', {
    method: 'POST',
    body: {
      name: 'Owner again',
      email: 'owner@example.test',
      password: 'a-different-long-password',
      role: 'owner',
    },
  });
  assert.equal(duplicate.status, 409);

  const otp = await request(baseUrl, '/api/auth/otp/verify', {
    method: 'POST',
    body: { email: 'owner@example.test', code: '123456' },
  });
  assert.equal(otp.status, 404);
});

test('vehicle ownership, permanent QR lookup, private fields, and message history', async (t) => {
  const baseUrl = await startApi(t);
  const owner = await register(
    baseUrl,
    'owner',
    'vehicle-owner@example.test',
    '+1 (555) 010-1234',
  );
  const otherOwner = await register(baseUrl, 'owner', 'other-owner@example.test');
  const publicUser = await register(baseUrl, 'public', 'public@example.test');
  const otherPublicUser = await register(
    baseUrl,
    'public',
    'other-public@example.test',
  );
  const vehicleResponse = await request(baseUrl, '/api/vehicles', {
    method: 'POST',
    token: owner.token,
    body: {
      make: 'Honda',
      model: 'Civic',
      year: 2022,
      color: 'White',
      plate: 'ABC-123',
    },
  });
  assert.equal(vehicleResponse.status, 201);
  const vehicle = vehicleResponse.data.data;
  const duplicatePlate = await request(baseUrl, '/api/vehicles', {
    method: 'POST',
    token: owner.token,
    body: {
      make: 'Other',
      model: 'Model',
      year: 2021,
      color: 'Black',
      plate: 'abc-123',
    },
  });
  assert.equal(duplicatePlate.status, 409);
  const ownerVehicles = await request(baseUrl, '/api/vehicles', { token: owner.token });
  assert.equal(ownerVehicles.data.data.length, 1);
  const updatedVehicle = await request(baseUrl, `/api/vehicles/${vehicle.id}`, {
    method: 'PATCH',
    token: owner.token,
    body: { color: 'Pearl White' },
  });
  assert.equal(updatedVehicle.data.data.color, 'Pearl White');

  const forbiddenList = await request(baseUrl, '/api/vehicles', { token: publicUser.token });
  assert.equal(forbiddenList.status, 403);
  const hiddenVehicle = await request(baseUrl, `/api/vehicles/${vehicle.id}`, {
    token: otherOwner.token,
  });
  assert.equal(hiddenVehicle.status, 404);

  const firstQr = await request(baseUrl, `/api/vehicles/${vehicle.id}/qr-token`, {
    method: 'POST',
    token: owner.token,
  });
  assert.equal(firstQr.status, 201);
  assert.equal(firstQr.data.data.token.includes(vehicle.id), false);
  assert.equal(Object.hasOwn(firstQr.data.data, 'expiresAt'), false);
  const qrClaims = JSON.parse(
    Buffer.from(firstQr.data.data.token.split('.')[1], 'base64url').toString(),
  );
  assert.equal(Object.hasOwn(qrClaims, 'exp'), false);
  assert.equal(Object.hasOwn(qrClaims, 'phone'), false);
  assert.equal(Object.hasOwn(qrClaims, 'email'), false);
  assert.equal(Object.hasOwn(qrClaims, 'ownerPhone'), false);

  const publicLookup = await request(baseUrl, '/api/qr/validate', {
    method: 'POST',
    body: { token: firstQr.data.data.token },
  });
  assert.equal(publicLookup.status, 200);
  assert.deepEqual(publicLookup.data.data, {
    id: vehicle.id,
    make: 'Honda',
    model: 'Civic',
    year: 2022,
    color: 'Pearl White',
    ownerPhone: '+1 (555) 010-1234',
  });
  assert.equal(Object.hasOwn(publicLookup.data.data, 'plate'), false);
  assert.equal(Object.hasOwn(publicLookup.data.data, 'ownerId'), false);
  assert.equal(Object.hasOwn(publicLookup.data.data, 'email'), false);

  const noPhoneVehicle = await request(baseUrl, '/api/vehicles', {
    method: 'POST',
    token: otherOwner.token,
    body: {
      make: 'Toyota',
      model: 'Yaris',
      year: 2020,
      color: 'Blue',
      plate: 'NOP-123',
    },
  });
  const noPhoneQr = await request(
    baseUrl,
    `/api/vehicles/${noPhoneVehicle.data.data.id}/qr-token`,
    { method: 'POST', token: otherOwner.token },
  );
  assert.notEqual(noPhoneQr.data.data.token, firstQr.data.data.token);
  const noPhoneLookup = await request(baseUrl, '/api/qr/validate', {
    method: 'POST',
    body: { token: noPhoneQr.data.data.token },
  });
  assert.equal(noPhoneLookup.data.data.ownerPhone, null);
  assert.equal(Object.hasOwn(noPhoneLookup.data.data, 'email'), false);

  const originalDateNow = Date.now;
  Date.now = () => originalDateNow() + 5 * 365 * 24 * 60 * 60 * 1000;
  try {
    const longTermLookup = await request(baseUrl, '/api/qr/validate', {
      method: 'POST',
      body: { token: firstQr.data.data.token },
    });
    assert.equal(longTermLookup.status, 200);
  } finally {
    Date.now = originalDateNow;
  }

  const message = await request(baseUrl, '/api/messages', {
    method: 'POST',
    token: publicUser.token,
    body: {
      vehicleToken: firstQr.data.data.token,
      category: 'parking',
      content: 'You idiot, my car was stolen.',
    },
  });
  assert.equal(message.status, 201);
  assert.equal(Object.hasOwn(message.data.data, 'senderId'), false);
  assert.equal(Object.hasOwn(message.data.data, 'ownerId'), false);
  assert.equal(message.data.data.classification.category, 'spam');
  assert.equal(message.data.data.senderRole, 'public');
  assert.equal(Object.hasOwn(message.data.data, 'conversationId'), false);

  const ownerHistory = await request(baseUrl, '/api/messages', { token: owner.token });
  const publicHistory = await request(baseUrl, '/api/messages', { token: publicUser.token });
  assert.equal(ownerHistory.data.data.length, 1);
  assert.equal(publicHistory.data.data[0].id, message.data.data.id);
  assert.equal(Object.hasOwn(ownerHistory.data.data[0], 'senderId'), false);
  assert.equal(publicHistory.data.data[0].senderRole, 'public');
  assert.equal(ownerHistory.data.data[0].classification.category, 'spam');

  const reply = await request(
    baseUrl,
    `/api/messages/${message.data.data.id}/reply`,
    {
      method: 'POST',
      token: owner.token,
      body: { content: 'The road is blocked after an accident; send help now.' },
    },
  );
  assert.equal(reply.status, 201);
  assert.equal(reply.data.data.senderRole, 'owner');
  assert.equal(reply.data.data.classification.category, 'urgent');
  assert.equal(Object.hasOwn(reply.data.data, 'senderId'), false);
  assert.equal(Object.hasOwn(reply.data.data, 'recipientId'), false);
  assert.equal(Object.hasOwn(reply.data.data, 'ownerId'), false);
  assert.equal(Object.hasOwn(reply.data.data, 'conversationId'), false);

  const updatedOwnerHistory = await request(baseUrl, '/api/messages', {
    token: owner.token,
  });
  const updatedPublicHistory = await request(baseUrl, '/api/messages', {
    token: publicUser.token,
  });
  assert.equal(updatedOwnerHistory.data.data.length, 2);
  assert.equal(updatedPublicHistory.data.data.length, 2);
  assert.equal(
    updatedOwnerHistory.data.data.find((item) => item.id === reply.data.data.id)
      .classification.category,
    'urgent',
  );
  assert.equal(
    updatedPublicHistory.data.data.find((item) => item.id === message.data.data.id)
      .classification.category,
    'spam',
  );
  assert.equal(
    updatedPublicHistory.data.data.find((item) => item.id === reply.data.data.id)
      .senderRole,
    'owner',
  );

  const isolatedPublicHistory = await request(baseUrl, '/api/messages', {
    token: otherPublicUser.token,
  });
  assert.deepEqual(isolatedPublicHistory.data.data, []);

  const otherOwnerReply = await request(
    baseUrl,
    `/api/messages/${message.data.data.id}/reply`,
    {
      method: 'POST',
      token: otherOwner.token,
      body: { content: 'This owner does not own the vehicle.' },
    },
  );
  assert.equal(otherOwnerReply.status, 404);

  const nonOwnerReply = await request(
    baseUrl,
    `/api/messages/${message.data.data.id}/reply`,
    {
      method: 'POST',
      token: publicUser.token,
      body: { content: 'This reply must not be accepted.' },
    },
  );
  assert.equal(nonOwnerReply.status, 403);

  const forgedReply = await request(
    baseUrl,
    `/api/messages/${message.data.data.id}/reply`,
    {
      method: 'POST',
      token: owner.token,
      body: {
        content: 'This reply must not control its recipient.',
        recipientId: otherPublicUser.user.id,
        senderRole: 'public',
        classification: {
          category: 'normal',
          confidence: 1,
          reason: 'client supplied',
        },
      },
    },
  );
  assert.equal(forgedReply.status, 400);

  const readMessage = await request(
    baseUrl,
    `/api/messages/${message.data.data.id}/read`,
    { method: 'PATCH', token: owner.token },
  );
  assert.equal(readMessage.data.data.isRead, true);

  const notifications = await request(baseUrl, '/api/notifications', { token: owner.token });
  assert.equal(notifications.data.data[0].title, 'New anonymous message');
  const markedNotifications = await request(baseUrl, '/api/notifications/read-all', {
    method: 'PATCH',
    token: owner.token,
  });
  assert.equal(markedNotifications.data.data.updated, true);

  const temporaryVehicle = await request(baseUrl, '/api/vehicles', {
    method: 'POST',
    token: owner.token,
    body: {
      make: 'Mazda',
      model: '3',
      year: 2021,
      color: 'Blue',
      plate: 'MZ-333',
    },
  });
  const deletedVehicle = await request(
    baseUrl,
    `/api/vehicles/${temporaryVehicle.data.data.id}`,
    { method: 'DELETE', token: owner.token },
  );
  assert.equal(deletedVehicle.status, 204);
  assert.equal((await request(baseUrl, '/api/vehicles', { token: owner.token })).data.data.length, 1);

  const secondQr = await request(baseUrl, `/api/vehicles/${vehicle.id}/qr-token`, {
    method: 'POST',
    token: owner.token,
  });
  const retainedQr = await request(baseUrl, '/api/qr/validate', {
    method: 'POST',
    body: { token: firstQr.data.data.token },
  });
  assert.equal(secondQr.status, 201);
  assert.equal(secondQr.data.data.token, firstQr.data.data.token);
  assert.equal(retainedQr.status, 200);

  const malformedMessage = await request(baseUrl, '/api/messages', {
    method: 'POST',
    token: publicUser.token,
    body: {
      vehicleToken: secondQr.data.data.token,
      category: 'parking',
      content: 'Please move your vehicle when you can.',
      senderId: owner.user.id,
      recipientId: owner.user.id,
      senderRole: 'owner',
    },
  });
  assert.equal(malformedMessage.status, 400);

  const forgedClassification = await request(baseUrl, '/api/messages', {
    method: 'POST',
    token: publicUser.token,
    body: {
      vehicleToken: secondQr.data.data.token,
      category: 'parking',
      content: 'Please move your vehicle when you can.',
      classification: {
        category: 'urgent',
        confidence: 1,
        reason: 'client supplied',
      },
    },
  });
  assert.equal(forgedClassification.status, 400);
});

test('admin endpoints require admin role and support complaint management', async (t) => {
  const baseUrl = await startApi(t, {
    bootstrapAdminEmail: 'admin@example.test',
    bootstrapAdminPassword: 'a-secure-bootstrap-password',
  });
  const owner = await register(baseUrl, 'owner', 'complaint-owner@example.test');
  const publicUser = await register(baseUrl, 'public', 'complainant@example.test');
  const vehicle = await request(baseUrl, '/api/vehicles', {
    method: 'POST',
    token: owner.token,
    body: {
      make: 'Toyota',
      model: 'Corolla',
      year: 2020,
      color: 'Silver',
      plate: 'XYZ-786',
    },
  });
  const qr = await request(baseUrl, `/api/vehicles/${vehicle.data.data.id}/qr-token`, {
    method: 'POST',
    token: owner.token,
  });
  const complaint = await request(baseUrl, '/api/messages/complaints', {
    method: 'POST',
    token: publicUser.token,
    body: {
      vehicleToken: qr.data.data.token,
      category: 'safety',
      content: 'This vehicle appears to be blocking an emergency access route.',
    },
  });
  assert.equal(complaint.status, 201);
  assert.equal(Object.hasOwn(complaint.data.data, 'senderId'), false);
  assert.equal(Object.hasOwn(complaint.data.data, 'ownerId'), false);

  const forbiddenDashboard = await request(baseUrl, '/api/admin/dashboard', {
    token: owner.token,
  });
  assert.equal(forbiddenDashboard.status, 403);

  const adminLogin = await request(baseUrl, '/api/auth/login', {
    method: 'POST',
    body: {
      email: 'admin@example.test',
      password: 'a-secure-bootstrap-password',
    },
  });
  assert.equal(adminLogin.status, 200);
  const adminToken = adminLogin.data.data.token;
  const dashboard = await request(baseUrl, '/api/admin/dashboard', { token: adminToken });
  assert.deepEqual(dashboard.data.data, {
    users: 3,
    vehicles: 1,
    messages: 0,
    pendingComplaints: 1,
  });

  const updated = await request(
    baseUrl,
    `/api/admin/complaints/${complaint.data.data.id}`,
    { method: 'PATCH', token: adminToken, body: { status: 'reviewed' } },
  );
  assert.equal(updated.data.data.status, 'reviewed');
});
