# Collect Story - FastAPI Backend

SaaS backend for Collect Story gamified collection tracking app.

## Architecture confirmed in this candidate

```text
Flutter client -- Firebase ID token --> FastAPI -- Admin SDK --> Cloud Firestore
             |                           |                    owner-scoped data
             +--> Firebase Auth          +--> TMDb / AniList / YouTube
                                         +--> Redis rate limiting (production)
```

Cloud Firestore is the authoritative store for accounts, collections and
progression. Firebase Auth provides identity; only the backend may write
collection and progression data. `DATABASE_URL` remains a required legacy
configuration field but PostgreSQL persistence and an Alembic migration setup are
not demonstrated by this repository. Do not provision a SQL database just to
run the isolated QA.

Flutter targets the named database `default` in this candidate. The canonical
Firebase project, database, native Android alignment and production rules are
still owner-approved release gates. No deployment is implied.

## 🛡️ Security Architecture

### Secrets Management

| Secret | Location | Access |
|--------|----------|--------|
| TMDb API Key | `backend/.env` | FastAPI only |
| AniList Credentials | `backend/.env` | FastAPI only |
| Firebase Admin Key | `backend/.env` | FastAPI only |
| JWT Secret | `backend/.env` | FastAPI only |
| Redis credentials (production, if configured) | Server secret store | FastAPI only |
| Internal API Key | `backend/.env` only | Backend-internal operations |
| Firebase client identifiers | Public build-time options / native config | Not Admin credentials; rules remain mandatory |

### 🔐 Security Layers

1. **CORS / Host** - Production requires exact approved TRUSTED_HOSTS and HTTPS origins (or explicit empty for native-only access); no wildcards or assumed brand domain. Production CORS does not enable credentialed browser requests.
2. **Rate Limiting** - 100 requests/minute per user/IP, plus separate pre-verification bearer admission per trusted client IP (default 600/minute, burst 120; configurable for shared networks; production requires shared fail-closed Redis).
3. **JWT Authentication** - Firebase tokens + custom JWT
4. **Firebase ID Token** - Required on TMDb, AniList, YouTube and search proxy routes. Prefer typed catalog endpoints. Legacy TMDb proxy accepts bounded public catalog reads only; legacy AniList GraphQL is closed unless exact query document SHA-256 hashes are explicitly reviewed and configured in ANILIST_PROXY_QUERY_HASHES. Never approve mutations, introspection or unbounded documents.
5. **Firestore Rules** - User-isolation at database level
6. **Input validation** - Route schemas and server checks; see test evidence and residual risks
7. **Security Headers** - Response headers; not a guarantee against every web vulnerability

## 🚀 Quick Start

### Prerequisites

- Python 3.11.18 for the locked Linux QA/CI build.
- Local Firebase Auth + Firestore demo emulators for integration tests.
- Redis shared, fail-closed in production only; synthetic QA does not provision external services.

### Reproducible Linux QA / Docker dependencies

The approved dependency graph for Linux x86_64 uses Python **3.11.18** and
`requirements-linux.lock`. For an isolated test environment:

```bash
python -m venv venv
source venv/bin/activate
python -m pip install --require-hashes --only-binary=:all: -r requirements-linux.lock
python -m pip check
```

The lock contains all 96 direct/transitive versions and SHA-256 hashes.
The CI and Dockerfile use it; unsupported wheels fail closed. The original
`requirements.txt` remains the direct-dependency specification for a separately
validated platform. Do not regenerate or upgrade the lock implicitly. Audit it
with the isolated scanner and coverage gate described in the
[dependency security report](../docs/security/DEPENDENCY_AUDIT_2027-01-02.md).
A local Python 3.12.16 resolution was checked; Windows, ARM and an actual Docker
build are not yet validated. No real Firebase project, credentials or deployment
are needed for the demo-emulator tests.

### Local setup

Use the locked Linux procedure above. On an unvalidated platform such as Windows,
`requirements.txt` is the direct dependency specification; report its resolved
versions separately. Use synthetic values, the `demo-` project and loopback
Auth/Firestore emulators for tests; never run tests against user data.

The [deployment and QA guide](DEPLOY.md) records the exact prerequisites.
Do not run Alembic or provision PostgreSQL based on historical instructions.

### Environment Variables

See `.env.example` for all required variables.

**Critical**: Never commit `.env` files!

```bash
# Generate secure JWT secret
openssl rand -hex 32
```

## 📡 API Endpoints

### Authentication
- `POST /api/v1/auth/firebase` - Authenticate with Firebase token
- `POST /api/v1/auth/refresh` - Refresh access token
- `POST /api/v1/auth/logout` - Revoke tokens
- `GET /api/v1/auth/me` - Get current user

### Content (Firebase ID token required)
- `GET /api/v1/content/trending` - Trending movies/TV
- `GET /api/v1/content/search` - Search across sources
- `GET /api/v1/content/movie/{id}` - Movie details
- `GET /api/v1/content/tv/{id}` - TV details
- `GET /api/v1/content/anime/{id}` - Anime details
- `GET /api/v1/content/discover` - Filtered discovery

### User Collections (Firebase ID token required)
- `GET /api/v1/collections/` - Read an owner-scoped cursor page (`limit` 1–100, default 50; `start_after` the previous `next_cursor`).
- `POST /api/v1/collections/items` - Add item
- `PUT /api/v1/collections/items/{id}` - Update user-editable fields; server controls identity and XP.
- `DELETE /api/v1/collections/items/{id}` - Remove item
- `GET /api/v1/collections/stats` - Complete numeric aggregate for at most 2,000 items; HTTP 422 for larger collections (no partial total), `average_rating: null` if none confirmed.

Collection traversal uses ascending Firestore document ID, so it includes legacy items without an `addedAt` date. Clients should finish the traversal before replacing a confirmed snapshot and sort by date locally if desired. Continue while `has_more` is true, passing the returned document ID; the anchor can be deleted without making its position invalid. Separate pages do not imply a transactional snapshot across concurrent changes. An ownership inconsistency returns HTTP 409 without the conflicting content; preserve the last confirmed snapshot and reconcile the data separately. No default identity is fabricated for missing owner fields, and no record is rewritten by a read.

### Owner profile
- `GET /api/v1/users/me`: current owner's profile.
- `PATCH /api/v1/users/me?display_name=...`: optional account display name;
  a timezone preference uses JSON body `{"timezone":"America/Port-au-Prince"}`,
  not a query parameter. Empty, ambiguous or misplaced fields are rejected.
  The transaction merges a valid preference map rather than replacing legacy
  keys; malformed legacy data returns 409 without any partial write.
- `DELETE /api/v1/users/me`: recent Firebase ID token required; never exercise
  this endpoint on real user data during QA.

### Gamification (Firebase ID token required)
- `GET /api/v1/gamification/stats` - XP, level, progress
- `GET /api/v1/gamification/streak` - Current streak
- `GET /api/v1/gamification/leaderboard` - Reserved route; currently returns an empty leaderboard and unknown personal rank.
- `GET /api/v1/gamification/badges` - Available badges
- `POST /api/v1/quiz/{quiz_id}/submit` - Verifies answers server-side and awards XP once.
- `POST /api/v1/quiz/generate` - Not implemented (501); no unverified quiz can grant XP.
- `GET /api/v1/quiz/available` and `/history` - Owner-scoped cursor pages.

## Testing and health

The integration suite is documented in `../.github/workflows/ci.yml`; run it
against Auth + Firestore emulators with the five explicit integration flags.
The rules suite uses the named demo project. Do not infer CI or hardware
validation from local tests.

- `GET /health`: liveness, not proof of Firebase or Redis.
- `GET /health/ready`: bounded dependency probe; 503 on degraded state.
- `GET /health/auth`: reports whether the supplied token authenticated; no
  successful authentication claim when the token is absent or invalid.

## Deployment (not approved)

The root Docker build uses `backend/Dockerfile` and a pinned image digest.
The actual image build must still be validated. Use an approved secret store
or securely injected environment variables, never an inline command that
expands an entire .env into shell arguments or logs. Do not create or change
cloud resources, select a real Firebase project or deploy rules without the
owner's explicit approval. See [DEPLOY.md](DEPLOY.md).

## 🔒 Security Checklist

- [ ] `.env` in `.gitignore`
- [ ] Firebase service account key secure
- [ ] JWT secret is 32+ random characters
- [ ] Exact trusted hosts and CORS origins approved; no implicit domain, no wildcard
- [ ] Shared Redis fail-closed, trusted proxy verified, production readiness tested
- [ ] Canonical Firebase project/database and tested rules approved and deployed
- [ ] Approved HTTPS backend origin explicitly configured in Flutter release (no guessed host)
- [ ] HTTPS only in production
- [ ] Optional Sentry error tracking explicitly approved (off by default; set SENTRY_ENABLED=true and SENTRY_DSN only after approval; no automatic traces, breadcrumbs or raw user/request data)

## 📚 Documentation

- API Docs: `/docs` (development only)
- ReDoc and OpenAPI: development only; verify production exposure is closed.

## 🤝 Contributing

1. Branch naming: `feature/description` or `fix/description`
2. Run tests before PR: `pytest`
3. Code formatting: `black app/`
4. Import sorting: `isort app/`

## 📄 License

MIT License - See LICENSE file
