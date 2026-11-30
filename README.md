# QR-Based Smart Vehicle Communication System

Flutter frontend for the vehicle-owner communication FYP. Authentication,
vehicle, signed QR, message, complaint, notification, profile, and administrator
workflows use the Node.js API.

## Run

Install Flutter and run:

```shell
flutter pub get
flutter run --dart-define=API_BASE_URL=http://localhost:3000/api
```

Start the API from [`backend/`](backend/) as described in its README. For the
Android emulator, use `http://10.0.2.2:3000/api`; for a physical device, use a
reachable development host. Camera scanning requests permission when started.

## Frontend flows

- Welcome, API-backed login and registration, session restoration, sign-out,
  profile editing, and role-based dashboards.
- Owner vehicle CRUD, permanent secure QR issuance, QR sharing/saving, received
  messages, owner replies, All/Normal/Urgent/Spam filters, read status,
  notifications, and profile editing.
- Public camera QR scanner, scanned vehicle details, anonymous categorized message
  and complaint submission, sent/reply history, notifications, and profile.
- Admin API-backed dashboard, user and vehicle directories, anonymous-message
  review, and complaint status updates.

## Current limitations

- The backend uses Firestore through the Node.js Admin SDK. It requires a
  configured Firebase project and backend-only credentials before startup;
  `MemoryRepository` is retained for automated tests and legacy export/import.
  See [`backend/README.md`](backend/README.md) for setup, Spark-plan limits, and
  migration instructions.
- The password-reset and OTP screens are informational only because the backend
  has no email delivery or OTP verification provider. They do not accept a
  user-entered demo code or claim verification succeeded.
- Notifications are API-backed in-app records, but push delivery is not
  configured.
- QR images are generated on-device, saved to the app documents directory, and
  shared through the device share sheet. They are not written to the public photo
  gallery.
- Live location, notification sound, and biometric settings are local UI
  preferences only. No GPS collection, push provider, or biometric
  authentication is connected. Message classification is a local,
  rule-based backend classifier, not an LLM; it uses maintained keyword rules
  and does not call a paid or external AI service.
- Registration allows owner and public roles. Admin accounts must be provisioned
  privately with the backend bootstrap configuration; public admin registration
  is disabled.

## Architecture

- `lib/models/` contains role, vehicle, message, and notification models.
- `lib/services/api/` contains the HTTP client, secure token storage, and
  authentication, vehicle, QR, message, notification, and admin API services.
- `lib/services/mock_app_service.dart` remains only for local preference
  settings; it does not supply production vehicle, message, or account flows.
- `lib/screens/` contains authentication, role dashboards, vehicle, scanner, message,
  profile, and settings screens.
- `lib/widgets/` and `lib/constants/` contain reusable UI and theme components.

## Local API client

The API client uses `API_BASE_URL` when supplied with `--dart-define`.
Otherwise it defaults to `http://localhost:3000/api` for Chrome and iOS
simulator, and `http://10.0.2.2:3000/api` for the Android emulator. For a
physical device, set the override to a reachable development host. Do not put
production URLs or credentials in source.

For Flutter Web, start the app on the allowed development origin:

```shell
flutter run -d web-server --web-hostname 0.0.0.0 --web-port 7357
```

The backend's `CORS_ORIGINS` must include the exact browser origin, such as
`http://localhost:7357`. The Android cleartext exception is debug-only; iOS
allows local-network HTTP while production APIs should use HTTPS. The secure
storage web implementation requires HTTPS or localhost. See
[`backend/README.md`](backend/README.md) for backend limitations and API
contracts.

The optional live HTTP smoke test requires the local API to be running:

```shell
flutter test --no-pub --no-test-assets --dart-define=RUN_LOCAL_API_SMOKE=true test/api_http_smoke_test.dart
```

It creates `.test`-domain accounts and a vehicle through the configured backend.
Run it only against a disposable test Firestore project: its records are
persistent when the API uses Firestore.
