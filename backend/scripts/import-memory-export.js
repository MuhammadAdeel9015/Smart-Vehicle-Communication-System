require('dotenv').config({ path: require('node:path').resolve(__dirname, '../.env') });

const fs = require('node:fs/promises');
const path = require('node:path');
const { loadConfig } = require('../src/config');
const { createFirestore } = require('../src/firebase/admin');
const { FirestoreRepository } = require('../src/repositories/firestore-repository');

async function main() {
  const inputPath = process.argv[2];
  if (!inputPath) {
    throw new Error('Usage: node scripts/import-memory-export.js <private-export.json>');
  }
  const snapshot = JSON.parse(await fs.readFile(path.resolve(inputPath), 'utf8'));
  const repository = new FirestoreRepository({
    firestore: createFirestore(loadConfig()),
  });
  await repository.healthCheck();
  const counts = await repository.importSnapshot(snapshot);
  console.log('Memory export imported:', counts);
}

main().catch((error) => {
  console.error('Memory export import failed:', error.message);
  process.exitCode = 1;
});
