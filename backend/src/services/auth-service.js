const { hashPassword, signToken, verifyPassword, verifyToken } = require('../utils/crypto');
const { badRequest, conflict, notFound, unauthorized } = require('../utils/errors');

const TOKEN_ISSUER = 'smart-vehicle-api';
const TOKEN_LIFETIME_SECONDS = 60 * 60;

function publicUser(user) {
  const { id, name, email, role, phone, createdAt, updatedAt } = user;
  return { id, name, email, role, phone: phone || null, createdAt, updatedAt };
}

class AuthService {
  constructor(repository, config) {
    this.repository = repository;
    this.config = config;
  }

  async register({ name, email, password, role, phone }) {
    const normalizedEmail = email.trim().toLowerCase();
    if (await this.repository.findUserByEmail(normalizedEmail)) {
      throw conflict('An account with this email already exists');
    }
    const passwordHash = await hashPassword(password);
    const user = await this.repository.createUser({
      name: name.trim(),
      email: normalizedEmail,
      passwordHash,
      role,
      ...(phone === undefined ? {} : { phone: phone.trim() }),
    });
    return { token: this.issueToken(user), user: publicUser(user) };
  }

  async login({ email, password }) {
    const user = await this.repository.findUserByEmail(email.trim().toLowerCase());
    if (!user || !(await verifyPassword(password, user.passwordHash))) {
      throw unauthorized('Email or password is incorrect');
    }
    return { token: this.issueToken(user), user: publicUser(user) };
  }

  async authenticate(token) {
    const payload = verifyToken(token, this.config.jwtSecret);
    const now = Math.floor(Date.now() / 1000);
    if (
      !payload
      || payload.iss !== TOKEN_ISSUER
      || typeof payload.sub !== 'string'
      || !Number.isInteger(payload.exp)
      || payload.exp <= now
    ) {
      throw unauthorized('The access token is invalid or expired');
    }
    const user = await this.repository.findUserById(payload.sub);
    if (!user) throw unauthorized('The account for this token no longer exists');
    return publicUser(user);
  }

  async updateProfile(userId, changes) {
    const user = await this.repository.findUserById(userId);
    if (!user) throw notFound('User profile was not found');
    const updates = {};
    if (changes.name !== undefined) updates.name = changes.name.trim();
    if (changes.email !== undefined) {
      const email = changes.email.trim().toLowerCase();
      const duplicate = await this.repository.findUserByEmail(email);
      if (duplicate && duplicate.id !== userId) throw conflict('This email is already in use');
      updates.email = email;
    }
    if (changes.phone !== undefined) updates.phone = changes.phone?.trim() || null;
    if (!Object.keys(updates).length) throw badRequest('At least one profile field is required');
    return publicUser(await this.repository.updateUser(userId, updates));
  }

  async bootstrapAdmin() {
    const { bootstrapAdminEmail, bootstrapAdminPassword } = this.config;
    if (!bootstrapAdminEmail && !bootstrapAdminPassword) return;
    if (
      !bootstrapAdminEmail
      || !bootstrapAdminPassword
      || bootstrapAdminPassword.length < 12
      || bootstrapAdminPassword.length > 128
    ) {
      throw new Error('Both bootstrap admin values are required; password must be 12-128 characters');
    }
    const email = bootstrapAdminEmail.trim().toLowerCase();
    const existing = await this.repository.findUserByEmail(email);
    if (existing) {
      if (existing.role !== 'admin') {
        throw new Error('Bootstrap administrator email is already registered as a non-admin user');
      }
      return;
    }
    await this.repository.createUser({
      name: 'Administrator',
      email,
      passwordHash: await hashPassword(bootstrapAdminPassword),
      role: 'admin',
    });
  }

  issueToken(user) {
    const issuedAt = Math.floor(Date.now() / 1000);
    return signToken({
      iss: TOKEN_ISSUER,
      sub: user.id,
      iat: issuedAt,
      exp: issuedAt + TOKEN_LIFETIME_SECONDS,
    }, this.config.jwtSecret);
  }
}

module.exports = { AuthService, publicUser };
