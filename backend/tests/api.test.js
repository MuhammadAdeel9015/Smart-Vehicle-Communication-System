const test = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');
const { MemoryRepository } = require('../src/repositories/memory-repository');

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

async function register(baseUrl, role, email) {
  const response = await request(baseUrl, '/api/auth/register', {
    method: 'POST',
    body: {
      name: `${role} user`,
      email,
      password: 'a-unique-long-password',
      role,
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

test('API rate limits return a structured 429 response', async (t) => {
  const baseUrl = await startApi(t, { rateLimitMax: 2 });
  assert.equal((await request(baseUrl, '/api/health')).status, 200);
  assert.equal((await request(baseUrl, '/api/health')).status, 200);
  const limited = await request(baseUrl, '/api/health');
  assert.equal(limited.status, 429);
  assert.equal(limited.data.error.code, 'RATE_LIMITED');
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
    body: { name: 'Updated Owner' },
  });
  assert.equal(profile.data.data.name, 'Updated Owner');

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

test('vehicle ownership, signed QR rotation, private lookup, and message history', async (t) => {
  const baseUrl = await startApi(t);
  const owner = await register(baseUrl, 'owner', 'vehicle-owner@example.test');
  const otherOwner = await register(baseUrl, 'owner', 'other-owner@example.test');
  const publicUser = await register(baseUrl, 'public', 'public@example.test');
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
  });
  assert.equal(Object.hasOwn(publicLookup.data.data, 'plate'), false);
  assert.equal(Object.hasOwn(publicLookup.data.data, 'ownerId'), false);

  const message = await request(baseUrl, '/api/messages', {
    method: 'POST',
    token: publicUser.token,
    body: {
      vehicleToken: firstQr.data.data.token,
      category: 'parking',
      content: 'Please move your vehicle from the entrance.',
    },
  });
  assert.equal(message.status, 201);
  assert.equal(Object.hasOwn(message.data.data, 'senderId'), false);
  assert.equal(Object.hasOwn(message.data.data, 'ownerId'), false);

  const ownerHistory = await request(baseUrl, '/api/messages', { token: owner.token });
  const publicHistory = await request(baseUrl, '/api/messages', { token: publicUser.token });
  assert.equal(ownerHistory.data.data.length, 1);
  assert.equal(publicHistory.data.data[0].id, message.data.data.id);
  assert.equal(Object.hasOwn(ownerHistory.data.data[0], 'senderId'), false);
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
  const revokedQr = await request(baseUrl, '/api/qr/validate', {
    method: 'POST',
    body: { token: firstQr.data.data.token },
  });
  assert.equal(secondQr.status, 201);
  assert.equal(revokedQr.status, 401);

  const malformedMessage = await request(baseUrl, '/api/messages', {
    method: 'POST',
    token: publicUser.token,
    body: {
      vehicleToken: secondQr.data.data.token,
      category: 'parking',
      content: 'short',
      senderId: owner.user.id,
    },
  });
  assert.equal(malformedMessage.status, 400);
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
