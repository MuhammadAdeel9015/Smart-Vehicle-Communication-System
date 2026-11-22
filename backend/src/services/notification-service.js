const { notFound } = require('../utils/errors');

class NotificationService {
  constructor(repository) {
    this.repository = repository;
  }

  async list(userId) {
    return (await this.repository.listNotifications(userId))
      .sort((a, b) => b.createdAt.localeCompare(a.createdAt));
  }

  async markRead(userId, notificationId) {
    const found = await this.repository.markNotificationsRead(userId, notificationId);
    if (!found) throw notFound('Notification was not found');
    return { updated: true };
  }

  async markAllRead(userId) {
    await this.repository.markNotificationsRead(userId);
    return { updated: true };
  }
}

module.exports = { NotificationService };
