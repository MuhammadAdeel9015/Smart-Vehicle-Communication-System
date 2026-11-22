const {
  applicationDefault,
  cert,
  getApps,
  initializeApp,
} = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');

const APP_NAME = 'smart-vehicle-api';

function createFirestore(config) {
  const json = (config.firebaseServiceAccountJson || '').trim();
  const usingApplicationDefault = !json
    && Boolean(config.googleApplicationCredentials);
  if (!json && !usingApplicationDefault) {
    throw new Error(
      'Firestore credentials are missing. Configure FIREBASE_SERVICE_ACCOUNT_JSON or GOOGLE_APPLICATION_CREDENTIALS before starting the API.',
    );
  }

  let credential;
  let serviceAccountProjectId;
  if (json) {
    let serviceAccount;
    try {
      serviceAccount = JSON.parse(json);
    } catch {
      throw new Error('FIREBASE_SERVICE_ACCOUNT_JSON must contain valid JSON.');
    }

    if (
      !serviceAccount
      || typeof serviceAccount.project_id !== 'string'
      || typeof serviceAccount.client_email !== 'string'
      || typeof serviceAccount.private_key !== 'string'
    ) {
      throw new Error(
        'FIREBASE_SERVICE_ACCOUNT_JSON is missing required service-account fields.',
      );
    }
    credential = cert(serviceAccount);
    serviceAccountProjectId = serviceAccount.project_id;
  } else {
    credential = applicationDefault();
  }

  const projectId = config.firebaseProjectId
    || serviceAccountProjectId
    || process.env.GOOGLE_CLOUD_PROJECT;
  if (!projectId) {
    throw new Error('FIREBASE_PROJECT_ID is required to initialize Firestore.');
  }
  if (serviceAccountProjectId && projectId !== serviceAccountProjectId) {
    throw new Error('FIREBASE_PROJECT_ID does not match the service-account project.');
  }

  const existingApp = getApps().find((app) => app.name === APP_NAME);
  const app = existingApp || initializeApp({
    credential,
    projectId,
  }, APP_NAME);

  return getFirestore(app);
}

module.exports = { createFirestore };
