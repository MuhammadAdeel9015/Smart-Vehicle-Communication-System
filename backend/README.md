# Smart Vehicle API

Node.js + Express API for the Flutter Smart Vehicle Communication System. The
default repository is Firestore-backed through Firebase Admin SDK. Existing API
routes, JSON contracts, JWT authentication, and role-based authorization remain
unchanged. `MemoryRepository` remains available for automated tests and
legacy-data export/import; the application does not silently fall back to it.

## Firestore setup

Requires Node.js 22 or later. In Firebase Console, select the existing
**Smart Vehicle** project; do not create a replacement project. Confirm it is on
the Spark plan and that its default Cloud Firestore database is in **Native
mode** in `asia-south1` (Mumbai). Database location cannot be changed later.
Use the project ID shown in Project settings, not the display name `smart
vehicle`, for `FIREBASE_PROJECT_ID`. Firestore is only initialized by the
backend.

Create a dedicated service account in Google Cloud Console under **IAM & Admin
→ Service Accounts**, assign only the **Cloud Datastore User**
(`roles/datastore.user`) role, and create a JSON key. Alternatively, obtain an
Admin SDK key from **Firebase Console → Project settings → Service accounts →
Generate new private key**; treat it as highly privileged. Never add either key
to Flutter, commit it, or send it to the frontend.

### Local development

```shell
npm ci
copy .env.example .env
```

Set `FIREBASE_PROJECT_ID` in `backend/.env`. Store the downloaded service
account JSON outside the repository and set `GOOGLE_APPLICATION_CREDENTIALS` to
its absolute path in that file. Alternatively, set
`FIREBASE_SERVICE_ACCOUNT_JSON` to the complete one-line JSON value. Set
different random values of at least 32 characters for `JWT_SECRET` and
`QR_TOKEN_SECRET`. Do not reuse the service-account key as either signing
secret.

`src/server.js` awaits a Firestore health read before listening. Missing or
invalid credentials, a missing database, and permission errors fail startup
explicitly. A successful `/api/health` response reports `storage: "firestore"`;
it is not reported until the Firestore connection check succeeds.

### Vercel

Select `backend/` as the Vercel project root so `vercel.json`, `package.json`,
and `api/index.js` are discovered. Select Node.js 22 or later. Configure these
environment variables in Vercel (for each environment that should run the API):

- `FIREBASE_PROJECT_ID`
- `FIREBASE_SERVICE_ACCOUNT_JSON` — the complete service-account JSON, stored as
  a secret environment variable
- `JWT_SECRET` and `QR_TOKEN_SECRET` — distinct random values, each at least 32
  characters
- `CORS_ORIGINS` — comma-separated, exact browser origins
- `BOOTSTRAP_ADMIN_EMAIL` and `BOOTSTRAP_ADMIN_PASSWORD` only if provisioning an
  initial administrator is intended

Do not configure `GOOGLE_APPLICATION_CREDENTIALS` with a checked-in file on
Vercel. The JSON key must remain in Vercel's backend environment settings and
must never be added to Flutter build-time defines.

### Firestore rules, indexes, and data model

`firestore.rules` denies all direct client reads and writes. Firebase Admin SDK
server credentials bypass these rules; all application authorization therefore
continues to be enforced by the existing API JWT and role middleware. Deploy the
rules and indexes from this directory after selecting the Firebase project:

```shell
npx firebase-tools login
npx firebase-tools use --add
npx firebase-tools deploy --only firestore:rules,firestore:indexes
```

Collections:

- `users`: account data, including optional owner phone numbers and password
  hashes; email uniqueness is enforced transactionally by the SHA-256-keyed
  `emailIndexes` collection.
- `vehicles`: owner-linked vehicle records; plate uniqueness is enforced by
  `plateIndexes`. Internal deletion markers are filtered from API responses.
- `qrTokens`: one record per vehicle containing the SHA-256 digest of the
  deterministic signed token, version, previous token digests for legacy QR
  continuity, and revocation state; the bearer token is never stored.
- `messages`, `complaints`, and `notifications`: persistent communication
  records with the existing user and vehicle relationships.

The indexes in `firestore.indexes.json` support owner/sender/vehicle-scoped
histories and notification queries. Service queries use cursor pagination
internally (250 records per page) while preserving the existing API response
arrays. Dashboard totals use Firestore count queries. Vehicle deletion marks
the vehicle unavailable, then removes dependent records in batches smaller
than Firestore's 500-write limit.

The Spark plan has finite Firestore quotas (including daily read, write, delete,
storage, and outbound-transfer limits). Monitor Firebase usage; this design
does not enable Blaze billing, TTL policies, Cloud Functions, or paid backup
features. The API's rate limiter remains process-local and is best-effort on
Vercel; it is not a shared persistent rate-limit store.

### Importing development memory data

The old repository had no persistent database file. If its Node process still
contains data that must be retained, export it **before that process restarts**
using `MemoryRepository.exportSnapshot()` and write the result to a private
file. For example, from a trusted one-off in-process maintenance harness, call
`app.locals.repository.exportSnapshot()` and serialize the returned object.
That export includes user PII and password hashes: keep it outside version
control, restrict access, and delete it securely after import.

Configure Firestore credentials, deploy the indexes, and import into a new,
empty Firestore database with:

```shell
node scripts/import-memory-export.js C:\secure-path\smart-vehicle-memory.json
```

The importer validates relationships and uniqueness, preserves record IDs,
and refuses to import into a non-empty database. Older in-memory versions did
not persist QR token state; those QR codes cannot be imported as active tokens
and owners must issue new ones. If the old process has already stopped and no
export exists, its process-local data cannot be recovered; do not claim that it
was migrated.

## Run locally

After completing Firestore setup and creating `backend/.env`, run:

```shell
npm start
```

`CORS_ORIGINS` is a comma-separated allowlist for Flutter Web origins. To
provision an initial administrator, set both `BOOTSTRAP_ADMIN_EMAIL` and
`BOOTSTRAP_ADMIN_PASSWORD` (minimum 12 characters) privately before startup.
Public administrator registration remains disabled.

The Flutter app is connected to this API for authentication and session
restoration, profile updates, owner vehicle management, signed QR issuance and
validation, public messaging and complaints, notifications, and administrator
workflows. Settings without a corresponding provider remain local UI
preferences. Run the frontend from the project root using the configured
`API_BASE_URL`; see the root README for platform-specific URLs and limitations.

## API conventions

- Base path: `/api`.
- JSON success envelope: `{ "data": ... }` (or an empty body on `204`).
- JSON error envelope: `{ "error": { "code": "...", "message": "...", "details": [] } }`.
- Send JWTs as `Authorization: Bearer <token>`. Access tokens expire after one
  hour; the authenticated role is reloaded from the repository on every request.
- Registration roles: `owner` or `public`. Admin role is assigned only through
  private bootstrap provisioning.
- Unknown request fields are rejected. Vehicle year is bounded to 1900 through
  next year; messages are 8–500 characters; complaints are 8–1000 characters.
- QR tokens are signed, scoped to public vehicle lookup, and have no expiry
  claim. Issuing a token repeatedly returns the same token for that vehicle;
  existing legacy QR digests remain valid. QR validation returns make, model,
  year, color, and the owner's phone number when set (otherwise `null`); plate,
  owner name, email, and owner ID are not exposed publicly.
- Public messages and complaints require a `public` account. The message sender
  is hidden from the vehicle owner; sender association for messages is retained
  privately for that account's sent history. Complaint records do not store a
  sender account ID. Do not describe message anonymity as untraceable. Message
  content is classified locally before persistence by a rule-based classifier,
  not an LLM, using maintained English and Roman Urdu keyword/phrase rules. No
  message text is sent to an AI service.
  Classification priority is `spam` > `urgent` > `normal`, and the server
  ignores/rejects client-supplied classification metadata. Owners can reply to
  public-originated messages; replies are classified by the same service.
- The Firestore indexes include `messages(recipientId ASC, createdAt DESC)` for
  public reply history. Deploy this index configuration separately when setting
  up the production Firestore project; the Admin SDK bypasses Firestore rules,
  while direct client reads and writes remain denied by `firestore.rules`.
- Rate limits are process-local and therefore best-effort only with the
  temporary adapter. Production needs a shared rate-limit store.
- No OTP verification endpoint exists. The API does not accept a submitted code
  as proof of identity; do not treat the Flutter prototype's former demo OTP
  screen as real verification.

## Endpoints

| Method | Path | Access | Description |
| --- | --- | --- | --- |
| `GET` | `/api/health` | Public | Health and active storage status |
| `POST` | `/api/auth/register` | Public | Register owner/public user |
| `POST` | `/api/auth/login` | Public | Obtain JWT |
| `GET` | `/api/auth/me` | Authenticated | Current account |
| `GET` | `/api/users/me` | Authenticated | Current profile |
| `PATCH` | `/api/users/me` | Authenticated | Update `name`, `email`, and/or `phone` |
| `POST` | `/api/vehicles` | Owner | Register a vehicle |
| `GET` | `/api/vehicles` | Owner | List own vehicles |
| `GET` | `/api/vehicles/:id` | Owner/admin | Read own vehicle (or any vehicle for admin) |
| `PATCH` | `/api/vehicles/:id` | Owner/admin | Update vehicle fields |
| `DELETE` | `/api/vehicles/:id` | Owner/admin | Delete vehicle and its dependent temporary records |
| `POST` | `/api/vehicles/:id/qr-token` | Owner/admin | Get or create a permanent signed public QR token |
| `POST` | `/api/qr/validate` | Public | Validate token and return privacy-filtered vehicle |
| `POST` | `/api/messages` | Public role | Send anonymous-to-owner message |
| `POST` | `/api/messages/:id/reply` | Owner | Reply to a public-originated message |
| `GET` | `/api/messages` | Owner/public | Owner received history or account's sent/replied history |
| `PATCH` | `/api/messages/:id/read` | Owner | Mark own received message as read |
| `POST` | `/api/messages/complaints` | Public role | Submit a complaint about a QR-linked vehicle |
| `GET` | `/api/notifications` | Authenticated | List own notifications |
| `PATCH` | `/api/notifications/:id/read` | Authenticated | Mark own notification read |
| `PATCH` | `/api/notifications/read-all` | Authenticated | Mark all own notifications read |
| `GET` | `/api/admin/dashboard` | Admin | Aggregate counts |
| `GET` | `/api/admin/users` | Admin | User list (no password hashes) |
| `GET` | `/api/admin/vehicles` | Admin | Vehicle management list |
| `GET` | `/api/admin/messages` | Admin | Message management list |
| `GET` | `/api/admin/complaints` | Admin | Complaint queue |
| `PATCH` | `/api/admin/complaints/:id` | Admin | Set complaint status |

### Request bodies

`POST /api/auth/register`

```json
{
  "name": "Ali Khan",
  "email": "ali@example.com",
  "password": "use-a-long-unique-password",
  "role": "owner",
  "phone": "+1 555 010 1234"
}
```

`POST /api/auth/login`

```json
{ "email": "ali@example.com", "password": "use-a-long-unique-password" }
```

`PATCH /api/users/me` (phone is optional and can be set to `null` to remove it)

```json
{ "name": "Ali Khan", "phone": "+1 555 010 1234" }
```

`POST /api/vehicles`

```json
{
  "make": "Honda",
  "model": "Civic",
  "year": 2022,
  "color": "White",
  "plate": "ABC-123"
}
```

`PATCH /api/vehicles/:id` accepts one or more of the same vehicle fields.
`POST /api/vehicles/:id/qr-token` has no body.

`POST /api/qr/validate`

```json
{ "token": "<signed-vehicle-qr-token>" }
```

`POST /api/messages`

```json
{
  "vehicleToken": "<signed-vehicle-qr-token>",
  "category": "parking",
  "content": "Your car is blocking the main gate. Could you move it?"
}
```

The server adds `classification` metadata (`category`, `confidence`, and
`reason`) to every saved message. The client cannot choose this value. Owners
reply using `POST /api/messages/:id/reply` with only a `content` field; the
backend derives the recipient from the original message.

`POST /api/messages/complaints` has the same `vehicleToken` and `category`
fields, plus `content` (8–1000 characters).

`PATCH /api/admin/complaints/:id`

```json
{ "status": "reviewed" }
```

Allowed complaint statuses: `pending`, `reviewed`, `resolved`, `rejected`.

### Example responses

`POST /api/auth/register` (`201`; login uses the same data shape with `200`):

```json
{
  "data": {
    "token": "<one-hour-jwt>",
    "user": {
      "id": "c1be5345-80ba-4fb9-93ed-25f9b48435c2",
      "name": "Ali Khan",
      "email": "ali@example.com",
      "role": "owner",
      "phone": null,
      "createdAt": "2026-11-17T06:00:00.000Z"
    }
  }
}
```

`POST /api/vehicles/:id/qr-token` (`201`):

```json
{
  "data": {
    "token": "<permanent-signed-vehicle-qr-token>"
  }
}
```

`POST /api/qr/validate` (`200`):

```json
{
  "data": {
    "id": "c1be5345-80ba-4fb9-93ed-25f9b48435c2",
    "make": "Honda",
    "model": "Civic",
    "year": 2022,
    "color": "White",
    "ownerPhone": "+1 555 010 1234"
  }
}
```

`GET /api/messages` returns an array of message records under `data`, including
the server-set `senderRole` and `classification` fields; sender and recipient
IDs and conversation IDs are omitted from API responses. Once Firestore
readiness succeeds, `GET /api/health` returns
`{ "data": { "status": "ok", "storage": "firestore", "timestamp": "..." } }`.

## Vercel deployment

The `api/index.js` entry exports the Express application for Vercel and does not
call `listen()`. `src/server.js` is the local listener. Firestore persists
application records across serverless instances, but process-local rate limits
and the absence of email/OTP delivery remain limitations. No real OTP is
accepted or generated by this API. Cloud connectivity is not verified until
valid credentials are configured and the health check succeeds.
