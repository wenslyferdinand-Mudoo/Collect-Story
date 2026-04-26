# Collect Story - Backend Deployment Guide

## 🚀 Quick Start (Windows)

### 1. Configure Environment Variables

Copy the example environment file and configure it:

```bash
copy .env.example .env
```

Edit `.env` with your actual values:

**Required Variables:**
```env
# Firebase Admin SDK (from Firebase Console)
FIREBASE_PROJECT_ID=your_project_id
FIREBASE_PRIVATE_KEY="-----BEGIN PRIVATE KEY-----\n...\n-----END PRIVATE KEY-----\n"
FIREBASE_CLIENT_EMAIL=firebase-adminsdk-xxxxx@yourproject.iam.gserviceaccount.com

# JWT Secret (generate with: openssl rand -hex 32)
JWT_SECRET=your_super_secure_random_key_min_32_chars

# Internal API Key for Flutter communication
INTERNAL_API_KEY=your_internal_api_key_here

# TMDb API (from https://www.themoviedb.org/settings/api)
TMDB_API_KEY=your_tmdb_api_key
TMDB_READ_ACCESS_TOKEN=your_tmdb_read_token
```

### 2. Get Firebase Admin SDK Credentials

1. Go to [Firebase Console](https://console.firebase.google.com/)
2. Select your project
3. Go to Project Settings → Service Accounts
4. Click "Generate new private key"
5. Save the JSON file
6. Extract `private_key`, `client_email`, and `project_id` for `.env`

### 3. Install Dependencies

**Option A: Using start script (Recommended)**
```bash
start_server.bat
```

**Option B: Manual installation**
```bash
# Create virtual environment
python -m venv venv

# Activate it
venv\Scripts\activate

# Install dependencies
pip install -r requirements.txt
```

### 4. Start the Server

**Development mode (with auto-reload):**
```bash
uvicorn main:app --host 0.0.0.0 --port 8000 --reload
```

**Production mode:**
```bash
uvicorn main:app --host 0.0.0.0 --port 8000 --workers 4
```

### 5. Verify Deployment

The server should be running at:
- API Base: http://localhost:8000
- Swagger Docs: http://localhost:8000/docs
- ReDoc: http://localhost:8000/redoc
- Health Check: http://localhost:8000/health

## 🧪 Test Authentication Flow

### Automated Tests

Run the test script:
```bash
python test_auth_flow.py
```

### Manual Test with curl

#### Step 1: Test Health Check
```bash
curl http://localhost:8000/health
```

Expected response:
```json
{
  "status": "healthy",
  "version": "1.0.0"
}
```

#### Step 2: Test Protected Endpoint (Should Fail)
```bash
curl http://localhost:8000/api/v1/auth/me
```

Expected: `401 Unauthorized`

#### Step 3: Test with Firebase Token

**From Flutter app**, get the Firebase ID token:
```dart
String? idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
```

**Exchange for backend JWT:**
```bash
curl -X POST http://localhost:8000/api/v1/auth/firebase \
  -H "Content-Type: application/json" \
  -d '{"firebase_token": "YOUR_FIREBASE_ID_TOKEN"}'
```

Expected response:
```json
{
  "access_token": "eyJhbGciOiJIUzI1NiIs...",
  "refresh_token": "eyJhbGciOiJIUzI1NiIs...",
  "token_type": "bearer",
  "expires_in": 1800,
  "user_id": "firebase_uid_here",
  "email": "user@example.com"
}
```

#### Step 4: Test Protected Endpoint with JWT
```bash
curl http://localhost:8000/api/v1/auth/me \
  -H "Authorization: Bearer YOUR_ACCESS_TOKEN"
```

Expected response:
```json
{
  "id": "firebase_uid_here",
  "email": "user@example.com",
  "auth_provider": "firebase"
}
```

## 📱 Flutter Integration

### Configure Flutter to use Backend

In `lib/core/constants/app_constants.dart`:
```dart
static const String apiBaseUrl = 'http://localhost:8000/api/v1';
static const String internalApiKey = 'your_internal_api_key_here';
```

### Auth Flow Implementation

```dart
// 1. Sign in with Firebase
final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
  email: email,
  password: password,
);

// 2. Get Firebase ID token
final idToken = await credential.user?.getIdToken();

// 3. Exchange for backend JWT
final response = await dio.post('/auth/firebase', data: {
  'firebase_token': idToken,
});

// 4. Store tokens securely
await secureStorage.write(
  key: 'access_token', 
  value: response.data['access_token']
);
await secureStorage.write(
  key: 'refresh_token', 
  value: response.data['refresh_token']
);

// 5. Use access token for API calls
dio.options.headers['Authorization'] = 
  'Bearer ${response.data['access_token']}';
```

## 🔥 Firebase Configuration Checklist

- [ ] Firebase project created
- [ ] Authentication enabled (Email/Password + Google)
- [ ] Firestore database created
- [ ] Firestore security rules deployed
- [ ] Service account key generated
- [ ] `google-services.json` in `android/app/`
- [ ] `GoogleService-Info.plist` in `ios/Runner/`

## 🛠️ Troubleshooting

### "ModuleNotFoundError: No module named 'jwt'"
```bash
pip install PyJWT
```

### "Failed to initialize Firebase"
- Check `FIREBASE_PRIVATE_KEY` format (must include newlines as `\n`)
- Verify `FIREBASE_CLIENT_EMAIL` matches the service account

### "JWT_SECRET must be at least 32 characters"
Generate a new secret:
```bash
openssl rand -hex 32
```

### CORS Errors from Flutter
Update `ALLOWED_ORIGINS` in `.env`:
```env
ALLOWED_ORIGINS=http://localhost:8080,http://10.0.2.2:8000
```

## 🐳 Docker Deployment (Optional)

```bash
# Build and run with Docker
docker-compose up --build

# Or build manually
docker build -t collect-story-api .
docker run -p 8000:8000 --env-file .env collect-story-api
```

## 📊 Monitoring

### Check Server Logs
```bash
# Real-time logs
tail -f logs/app.log

# Health check endpoint
curl http://localhost:8000/health
```

### Metrics Endpoints
- `/metrics` - Prometheus metrics (if enabled)
- `/health` - Health status
- `/health/auth` - Auth system health

## 📝 API Documentation

Once running, access interactive documentation:

- **Swagger UI**: http://localhost:8000/docs
- **ReDoc**: http://localhost:8000/redoc
- **OpenAPI JSON**: http://localhost:8000/openapi.json

## 🔐 Security Notes

⚠️ **CRITICAL**: Never commit `.env` to git!

```bash
# Verify .env is ignored
git check-ignore .env
# Should output: .env
```

⚠️ **Firebase Admin SDK** must never be exposed in Flutter code.

⚠️ **JWT tokens** are short-lived (30 min). Use refresh tokens for long sessions.

---

**Ready to deploy!** 🚀
