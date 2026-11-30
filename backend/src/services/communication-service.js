const crypto = require('node:crypto');
const { notFound } = require('../utils/errors');
const { MessageClassificationService } = require('./message-classification-service');

const visibleMessage = ({
  senderId,
  ownerId,
  recipientId,
  conversationId,
  ...message
}) => message;
const visibleComplaint = ({ senderId, ownerId, ...complaint }) => complaint;

class CommunicationService {
  constructor(
    repository,
    qrService,
    classificationService = new MessageClassificationService(),
  ) {
    this.repository = repository;
    this.qrService = qrService;
    this.classificationService = classificationService;
  }

  async sendMessage(sender, input) {
    const resolved = await this.qrService.resolveForOwner(sender.id, input.vehicleToken);
    const content = input.content.trim();
    const message = await this.repository.createMessage({
      vehicleId: resolved.vehicle.id,
      ownerId: resolved.ownerId,
      senderId: sender.id,
      recipientId: resolved.ownerId,
      senderRole: 'public',
      conversationId: crypto.randomUUID(),
      category: input.category,
      content,
      classification: this.classificationService.classify(content),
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

  async replyToMessage(sender, messageId, input) {
    const original = await this.repository.findMessageById(messageId);
    if (
      sender.role !== 'owner'
      || !original
      || original.ownerId !== sender.id
      || typeof original.senderId !== 'string'
      || !original.senderId
      || original.senderId === sender.id
      || (original.senderRole && original.senderRole !== 'public')
    ) {
      throw notFound('Message was not found');
    }

    const conversationId = original.conversationId || crypto.randomUUID();
    if (!original.conversationId || !original.recipientId || !original.senderRole) {
      await this.repository.updateMessage(messageId, {
        recipientId: sender.id,
        senderRole: 'public',
        conversationId,
      });
    }
    const content = input.content.trim();
    const message = await this.repository.createMessage({
      vehicleId: original.vehicleId,
      ownerId: sender.id,
      senderId: sender.id,
      recipientId: original.senderId,
      senderRole: 'owner',
      conversationId,
      category: original.category,
      content,
      isRead: true,
      classification: this.classificationService.classify(content),
    });
    await this.repository.createNotification({
      userId: original.senderId,
      title: 'Message reply received',
      body: 'You received a reply to your vehicle message.',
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
        : await this.repository.listMessagesByParticipant(user.id);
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
