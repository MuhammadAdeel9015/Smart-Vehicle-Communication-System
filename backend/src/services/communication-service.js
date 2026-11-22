const { notFound } = require('../utils/errors');

const visibleMessage = ({ senderId, ownerId, ...message }) => message;
const visibleComplaint = ({ senderId, ownerId, ...complaint }) => complaint;

class CommunicationService {
  constructor(repository, qrService) {
    this.repository = repository;
    this.qrService = qrService;
  }

  async sendMessage(sender, input) {
    const resolved = await this.qrService.resolveForOwner(sender.id, input.vehicleToken);
    const message = await this.repository.createMessage({
      vehicleId: resolved.vehicle.id,
      ownerId: resolved.ownerId,
      senderId: sender.id,
      category: input.category,
      content: input.content.trim(),
    });
    await this.repository.createNotification({
      userId: resolved.ownerId,
      title: 'New anonymous message',
      body: `A public user sent a message about ${resolved.vehicle.make} ${resolved.vehicle.model}.`,
      resourceId: message.id,
    });
    await this.repository.createNotification({
      userId: sender.id,
      title: 'Message sent',
      body: `Your message about ${resolved.vehicle.make} ${resolved.vehicle.model} was sent.`,
      resourceId: message.id,
    });
    return visibleMessage(message);
  }

  async createComplaint(sender, input) {
    const resolved = await this.qrService.resolveForOwner(sender.id, input.vehicleToken);
    const complaint = await this.repository.createComplaint({
      vehicleId: resolved.vehicle.id,
      ownerId: resolved.ownerId,
      category: input.category,
      content: input.content.trim(),
    });
    return visibleComplaint(complaint);
  }

  async history(user) {
    const messages = user.role === 'admin'
      ? await this.repository.listMessages()
      : user.role === 'owner'
        ? await this.repository.listMessagesByOwner(user.id)
        : await this.repository.listMessagesBySender(user.id);
    return messages
      .sort((a, b) => b.createdAt.localeCompare(a.createdAt))
      .map(visibleMessage);
  }

  async markRead(user, messageId) {
    const message = await this.repository.findMessageById(messageId);
    if (!message || (user.role !== 'admin' && message.ownerId !== user.id)) {
      throw notFound('Message was not found');
    }
    const updated = await this.repository.updateMessage(messageId, { isRead: true });
    return visibleMessage(updated);
  }
}

module.exports = { CommunicationService, visibleMessage };
