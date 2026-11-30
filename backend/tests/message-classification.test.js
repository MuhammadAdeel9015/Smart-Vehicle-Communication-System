const test = require('node:test');
const assert = require('node:assert/strict');
const { FirestoreRepository } = require('../src/repositories/firestore-repository');
const { MemoryRepository } = require('../src/repositories/memory-repository');
const { CommunicationService } = require('../src/services/communication-service');
const {
  MessageClassificationService,
} = require('../src/services/message-classification-service');

const classifier = new MessageClassificationService();

test('classifies English profanity and direct insults as spam', () => {
  for (const content of [
    'Fuck you, move your car.',
    'You are an idiot and a terrible driver.',
    'That was bullshit.',
  ]) {
    assert.equal(classifier.classify(content).category, 'spam', content);
  }
});

test('classifies common Roman Urdu abuse as spam', () => {
  for (const content of [
    'Tum chutiya ho.',
    'Yeh harami driver hai.',
    'Tu jahil hai.',
  ]) {
    assert.equal(classifier.classify(content).category, 'spam', content);
  }
});

test('classifies vehicle accidents, theft, blockage, and immediate help as urgent', () => {
  for (const content of [
    'There has been an accident near the main gate.',
    'My car was stolen from the parking lot.',
    'The road is blocked and traffic cannot pass.',
    'There is a vehicle emergency at the parking entrance.',
    'Please help me immediately, my car is stuck in traffic.',
    'Gaari ka accident ho gaya, madad chahiye abhi.',
  ]) {
    assert.equal(classifier.classify(content).category, 'urgent', content);
  }
});

test('keeps ordinary conversation and negated or hypothetical emergencies normal', () => {
  for (const content of [
    'Could you tell me what time the parking lot closes?',
    'Please check your headlights when convenient.',
    'This is not an emergency; I have a question about parking.',
    'My car is not stolen, I found the keys.',
    'That crash course helped me understand road safety.',
    'The accident in a movie was fake.',
    'I am not an idiot; thank you for the advice.',
  ]) {
    assert.equal(classifier.classify(content).category, 'normal', content);
  }
});

test('unrelated hypothetical context does not hide a real accident', () => {
  const result = classifier.classify(
    'The accident in a movie was fake, but there is a real accident nearby.',
  );
  assert.equal(result.category, 'urgent');
});

test('applies spam priority when a message also reports an emergency', () => {
  const result = classifier.classify('You idiot, my car was stolen.');
  assert.equal(result.category, 'spam');
  assert.equal(result.confidence, 0.98);
  assert.match(result.reason, /abusive or insulting language/i);
});

test('returns a category, bounded confidence, and a short reason', () => {
  const result = classifier.classify('Please move your vehicle when you can.');
  assert.deepEqual(Object.keys(result), ['category', 'confidence', 'reason']);
  assert.ok(result.confidence >= 0 && result.confidence <= 1);
  assert.ok(result.reason.length > 0 && result.reason.length <= 100);
});

test('MemoryRepository retains classification metadata in participant history', async () => {
  const repository = new MemoryRepository();
  const classification = classifier.classify('There has been an accident.');
  const message = await repository.createMessage({
    vehicleId: 'vehicle-1',
    ownerId: 'owner-1',
    senderId: 'public-1',
    recipientId: 'owner-1',
    senderRole: 'public',
    conversationId: 'conversation-1',
    category: 'safety',
    content: 'There has been an accident.',
    classification,
  });

  const history = await repository.listMessagesByParticipant('public-1');
  assert.deepEqual(history[0].classification, classification);
  assert.equal(history[0].id, message.id);
});

test('owner reply uses the original sender, owner, vehicle, and conversation', async () => {
  const repository = new MemoryRepository();
  const original = await repository.createMessage({
    vehicleId: 'vehicle-1',
    ownerId: 'owner-1',
    senderId: 'public-1',
    recipientId: 'owner-1',
    senderRole: 'public',
    conversationId: 'conversation-1',
    category: 'safety',
    content: 'There has been an accident.',
    classification: classifier.classify('There has been an accident.'),
  });
  const communicationService = new CommunicationService(repository, {}, classifier);

  const reply = await communicationService.replyToMessage(
    { id: 'owner-1', role: 'owner' },
    original.id,
    { content: 'The road is clear now, thank you.' },
  );
  const persistedReply = await repository.findMessageById(reply.id);

  assert.equal(persistedReply.senderId, 'owner-1');
  assert.equal(persistedReply.recipientId, 'public-1');
  assert.equal(persistedReply.ownerId, 'owner-1');
  assert.equal(persistedReply.vehicleId, 'vehicle-1');
  assert.equal(persistedReply.conversationId, 'conversation-1');
  assert.equal(persistedReply.senderRole, 'owner');
  assert.equal(persistedReply.classification.category, 'normal');
  await assert.rejects(
    communicationService.replyToMessage(
      { id: 'owner-2', role: 'owner' },
      original.id,
      { content: 'This owner does not own the vehicle.' },
    ),
    /Message was not found/,
  );
});

test('Firestore repository persists classification metadata with a message', async () => {
  const writes = new Map();
  const records = new Map([['vehicles/vehicle-1', { _deleting: false }]]);
  const collection = (name) => ({
    doc: (id) => ({
      collectionName: name,
      id,
      get: async () => {
        const record = writes.get(`${name}/${id}`) || records.get(`${name}/${id}`);
        return {
          exists: record !== undefined,
          id,
          data: () => record,
        };
      },
    }),
  });
  const firestore = {
    collection,
    runTransaction: async (operation) => operation({
      get: async (reference) => {
        const record = records.get(`${reference.collectionName}/${reference.id}`);
        return {
          exists: record !== undefined,
          get: (field) => record && record[field],
        };
      },
      set: (reference, value) => {
        writes.set(`${reference.collectionName}/${reference.id}`, value);
      },
    }),
  };
  const repository = new FirestoreRepository({ firestore });
  const classification = {
    category: 'urgent',
    confidence: 0.96,
    reason: 'Vehicle emergency indicators detected.',
  };

  const message = await repository.createMessage({
    vehicleId: 'vehicle-1',
    ownerId: 'owner-1',
    senderId: 'public-1',
    recipientId: 'owner-1',
    senderRole: 'public',
    conversationId: 'conversation-1',
    category: 'safety',
    content: 'There has been an accident.',
    classification,
  });

  const persisted = writes.get(`messages/${message.id}`);
  assert.deepEqual(persisted.classification, classification);
  assert.equal(persisted.conversationId, 'conversation-1');
  assert.equal(persisted.senderRole, 'public');
  const returned = await repository.findMessageById(message.id);
  assert.deepEqual(returned.classification, classification);
});
