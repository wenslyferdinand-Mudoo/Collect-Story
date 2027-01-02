# Collect Story — backend QA and deployment gates

**Current status: private preproduction, NO-GO for deployment.** The candidate
has been tested using synthetic data and isolated Firebase emulators. No real
backend, signed application, canonical shared Firebase project/database or
production rules are certified by this document.

## 1. Local QA environment

Use the approved Linux x86_64 CPython 3.11.18 dependency lock:
```bash
cd backend
python -m venv venv
source venv/bin/activate
python -m pip install --require-hashes --only-binary=:all: -r requirements-linux.lock
python -m pip check
```

On Windows, the existing start_server.bat and direct requirements are not
equivalent to the verified Linux lock. They are not a deployment procedure.
For QA use synthetic settings and local loopback only; never run tests against
real collections or existing accounts.

The root CI definition documents the complete isolated integration command:
`ENV=testing`, a dedicated `demo-` project, `FIRESTORE_DATABASE_ID=default`,
loopback `FIRESTORE_EMULATOR_HOST` and `FIREBASE_AUTH_EMULATOR_HOST`, a
throwaway locally generated service-account key, and all five existing
`RUN_*_EMULATOR` flags. The root README describes the Firebase rules command.
Use Node 24.24.0, Temurin 25 and the locked Firebase CLI for these emulator
jobs; Android has its own toolchain.

## 2. Configuration and secrets

The backend's `.env.example` lists placeholder settings. Real values are
server-only, supplied via an approved secret store or secure environment
injection. Do not commit, print, transmit, concatenate into a CLI command, or
embed API keys, Admin credentials, database credentials or JWT secrets in
the client. No real credentials are necessary for synthetic QA.

Required configuration fields in current code: JWT_SECRET (32+ random
characters), INTERNAL_API_KEY, DATABASE_URL (legacy required field; SQL storage
is not demonstrated), FIREBASE_PROJECT_ID, FIREBASE_PRIVATE_KEY,
FIREBASE_CLIENT_EMAIL, TMDB_API_KEY and YOUTUBE_API_KEY. The exact named
database and provider authorization are separate release decisions. Do not
provision PostgreSQL or run Alembic from old instructions.

Production must explicitly set ENV=production, DEBUG=false, TRUSTED_HOSTS, ALLOWED_ORIGINS,
REDIS_URL, RATE_LIMIT_STORAGE_BACKEND=redis and
RATE_LIMIT_REDIS_FALLBACK=false. TRUSTED_HOSTS requires approved exact hostnames
(no wildcard or implicit brand domain); ALLOWED_ORIGINS requires approved HTTPS
origins, or an explicitly empty value for native-only clients. A missing or
invalid HTTP policy fails closed, and readiness reports 503. Trusted proxy headers remain OFF unless the
actual ingress topology and authorized proxy addresses are reviewed. Sentry
and other optional telemetry remain OFF unless explicitly approved. No real
analytics/billing service is activated by a test or an environment
placeholder.

## 3. Flutter and Android client contract

- Flutter's public backend setting is `--dart-define=FASTAPI_BASE_URL=<approved-origin>`.
  It is the origin without a path, e.g. `https://backend.example.invalid`
  (illustration only, not a production URL). Release has no implicit backend
  host and rejects non-HTTPS origins; debug cleartext is limited to local
  loopback/emulator routes. Do not put INTERNAL_API_KEY, Firebase Admin keys,
  JWT secrets, TMDb/YouTube keys or other provider credentials into the APK.
- Sign in via Firebase Auth, then exchange the Firebase ID token in the body
  of POST `/api/v1/auth/firebase`. Backend JWT refresh uses
  POST `/api/v1/auth/refresh`; token rotation and owner validation are required.
- Content, search, YouTube, collection, gamification, quiz and account
  deletion require Firebase ID tokens. Viewing-history and ordinary profile
  routes accept a valid owner-scoped authentication context (Firebase ID
  token or backend JWT); Flutter currently selects Firebase ID tokens for
  these typed routes. Backend JWTs serve the backend session flow and are
  not a substitute for Firebase identity on Firebase-only routes. The client
  sends no internal server API key.
- Collection writes and progression awards go through FastAPI only; the
  same Firebase project/database must be explicitly chosen and tested in
  both Flutter and Kotlin before any deployment. See
  [COLLECTION_CONTRACT_V1.md](../docs/COLLECTION_CONTRACT_V1.md).
- Account deletion requires recent Firebase sign-in (max 5 minutes); destructive
  operations are not part of the synthetic QA on real users.

## 4. Health and artifact verification

Local liveness and readiness endpoints are `/health` and `/health/ready`.
Readiness returns 503 when dependencies are degraded. Liveness alone does
not validate Auth, Firestore, Redis, provider accounts or production security.
`/health/auth` reports whether the supplied token authenticated; a 200 alone
does not indicate valid identity. API documentation is development-only.

A Docker image can be prepared locally from the root Dockerfile path
`backend/Dockerfile` using the pinned official Python image and hashed lock.
Actual image build and container healthcheck still require verification.
Do not run a public server or production deployment on the basis of this guide.

## 5. Mandatory owner-approved gates before any deployment

- [ ] Confirm the single shared Firebase project and named database for both clients.
- [ ] Approve the exact backend origin/domain and production provider rights.
- [ ] Validate isolated Auth + Firestore rules, indexes, Redis and proxy admission.
- [ ] Review Docker actual build, runtime readiness, secret injection, HTTPS and rollback.
- [ ] Confirm account deletion, retention and no cross-user data access.
- [ ] Validate Android package IDs, signed APK/AAB and upgrade/physical tests.
- [ ] Validate real app flows, legal/privacy support pages and publication policy.
- [ ] Obtain explicit deployment approval and verify costs; no automatic purchase.

No command to create keys or deploy infrastructure is part of this QA guide.


### Firebase binding gate (production)

Before any release, document the single owner-approved Firebase project and
database for Flutter, Android Native and FastAPI. Explicitly set
`FIRESTORE_DATABASE_ID` (do not rely on the local candidate default).
Admin credentials, registered Firebase app and `FIREBASE_PROJECT_ID` must refer
to the same project. A configured credential file must exist; a missing file
does not silently switch credentials. Production rejects both
`FIREBASE_AUTH_EMULATOR_HOST` and `FIRESTORE_EMULATOR_HOST`, as well as demo
project IDs. Readiness does not report an initialized Firebase binding when
these checks fail. These gates do not migrate data or deploy rules.
