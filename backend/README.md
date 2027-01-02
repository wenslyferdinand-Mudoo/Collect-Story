# Collect Story - FastAPI Backend

SaaS backend for Collect Story gamified collection tracking app.

## 🏗️ Architecture Overview

```
┌─────────────┐      ┌──────────────┐      ┌─────────────┐      ┌──────────┐
│   Flutter   │ ──── │   FastAPI    │ ──── │   TMDb      │      │          │
│    App      │      │   Backend    │      │   AniList   │      │          │
└─────────────┘      └──────────────┘      └─────────────┘      │          │
      │                     │                                    │ Firebase │
      │                     │                                    │          │
      │              ┌──────┴──────┐                            │   Auth   │
      │              │  PostgreSQL │                            │   +      │
      │              │    Redis    │                            │ Firestore│
      │              └─────────────┘                            └──────────┘
      │                                                           ▲
      └───────────────────────────────────────────────────────────┘
                           Firebase Auth Tokens
```

## 🛡️ Security Architecture

### Secrets Management

| Secret | Location | Access |
|--------|----------|--------|
| TMDb API Key | `backend/.env` | FastAPI only |
| AniList Credentials | `backend/.env` | FastAPI only |
| Firebase Admin Key | `backend/.env` | FastAPI only |
| JWT Secret | `backend/.env` | FastAPI only |
| Database Password | `backend/.env` | FastAPI only |
| Internal API Key | `backend/.env` only | Backend-internal operations |
| Firebase Client Config | `flutter/.env` | Public, safe |

### 🔐 Security Layers

1. **CORS** - Restricted to known origins
2. **Rate Limiting** - 100 requests/minute per user/IP, plus separate pre-verification bearer admission per trusted client IP (default 600/minute, burst 120; configurable for shared networks; production requires shared fail-closed Redis).
3. **JWT Authentication** - Firebase tokens + custom JWT
4. **Firebase ID Token** - Required on TMDb, AniList, YouTube and search proxy routes. Prefer typed catalog endpoints. Legacy TMDb proxy accepts bounded public catalog reads only; legacy AniList GraphQL is closed unless exact query document SHA-256 hashes are explicitly reviewed and configured in ANILIST_PROXY_QUERY_HASHES. Never approve mutations, introspection or unbounded documents.
5. **Firestore Rules** - User-isolation at database level
6. **Input Sanitization** - All inputs validated and sanitized
7. **Security Headers** - XSS, CSRF protection

## 🚀 Quick Start

### Prerequisites

- Python 3.11+
- PostgreSQL 14+
- Redis 7+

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

### Setup

```bash
# 1. Create virtual environment
cd backend
python -m venv venv
source venv/bin/activate  # Windows: venv\Scripts\activate

# 2. Install dependencies
pip install -r requirements.txt

# 3. Configure environment
cp .env.example .env
# Edit .env with your actual secrets

# 4. Initialize database
alembic upgrade head

# 5. Run server
uvicorn main:app --reload
```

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

### User Collections (Firebase/backend authentication required)
- `GET /api/v1/collections/` - Read an owner-scoped cursor page (`limit` 1–100, default 50; `start_after` the previous `next_cursor`).
- `POST /api/v1/collections/items` - Add item
- `DELETE /api/v1/collections/items/{id}` - Remove item
- `GET /api/v1/collections/stats` - Complete numeric aggregate for at most 2,000 items; HTTP 422 for larger collections (no partial total), `average_rating: null` if none confirmed.

Collection traversal uses ascending Firestore document ID, so it includes legacy items without an `addedAt` date. Clients should finish the traversal before replacing a confirmed snapshot and sort by date locally if desired. Continue while `has_more` is true, passing the returned document ID; the anchor can be deleted without making its position invalid. Separate pages do not imply a transactional snapshot across concurrent changes. An ownership inconsistency returns HTTP 409 without the conflicting content; preserve the last confirmed snapshot and reconcile the data separately. No default identity is fabricated for missing owner fields, and no record is rewritten by a read.

### Gamification (Auth required)
- `GET /api/v1/gamification/stats` - XP, level, progress
- `GET /api/v1/gamification/streak` - Current streak
- `GET /api/v1/gamification/leaderboard` - Global rankings
- `GET /api/v1/gamification/badges` - Available badges
- `POST /api/v1/gamification/quiz/complete` - Award quiz XP

## 🧪 Testing

```bash
# Run tests
pytest

# Run with coverage
pytest --cov=app --cov-report=html
```

## 📊 Monitoring

```bash
# Health check
curl http://localhost:8000/health

# Authenticated health check
curl -H "Authorization: Bearer $TOKEN" http://localhost:8000/health/auth
```

## 🔥 Firebase Setup

1. Create Firebase project
2. Download service account key
3. Add to `.env`:
   - `FIREBASE_PROJECT_ID`
   - `FIREBASE_PRIVATE_KEY`
   - `FIREBASE_CLIENT_EMAIL`
4. Deploy Firestore rules: `firebase deploy --only firestore:rules`

## 📦 Deployment

### Docker

```bash
docker build -t collect-story-api .
docker run -p 8000:8000 --env-file .env collect-story-api
```

### Cloud Run (GCP)

```bash
gcloud run deploy collect-story-api \
  --source . \
  --set-env-vars "$(cat .env | grep -v '^#' | grep -v '^$' | tr '\n' ',')"
```

## 🔒 Security Checklist

- [ ] `.env` in `.gitignore`
- [ ] Firebase service account key secure
- [ ] JWT secret is 32+ random characters
- [ ] CORS origins restricted in production
- [ ] Rate limiting enabled
- [ ] Firestore rules deployed
- [ ] HTTPS only in production
- [ ] Optional Sentry error tracking explicitly approved (off by default; set SENTRY_ENABLED=true and SENTRY_DSN only after approval; no automatic traces, breadcrumbs or raw user/request data)

## 📚 Documentation

- API Docs: `/docs` (development only)
- ReDoc: `/redoc`
- OpenAPI: `/openapi.json`

## 🤝 Contributing

1. Branch naming: `feature/description` or `fix/description`
2. Run tests before PR: `pytest`
3. Code formatting: `black app/`
4. Import sorting: `isort app/`

## 📄 License

MIT License - See LICENSE file
