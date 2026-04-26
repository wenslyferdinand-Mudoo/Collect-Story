---
description: Implement and test Firebase Auth → JWT → Backend API flow
tags: [auth, flutter, firebase, jwt, security]
---

# Firebase Auth → JWT → Backend Flow

## Architecture Overview

```
Flutter App → Firebase Auth → FastAPI Backend → JWT Tokens → Secured API
```

## Implementation Checklist

### 1. Backend Setup (Already Done)
- ✅ FastAPI server running
- ✅ `/api/v1/auth/firebase` endpoint
- ✅ JWT token generation
- ✅ API key validation

### 2. Flutter Components Required

#### A. Dependencies (pubspec.yaml)
```yaml
dependencies:
  firebase_auth: ^4.16.0
  firebase_core: ^2.24.2
  dio: ^5.4.0
  shared_preferences: ^2.2.2
  flutter_riverpod: ^2.4.9
  dartz: ^0.10.1
```

#### B. Files Structure
```
lib/
├── core/
│   ├── network/
│   │   └── dio_client.dart          ✅ Created
│   ├── services/
│   │   └── token_manager.dart       ✅ Created
│   └── constants/
│       └── env_config.dart          # Add FASTAPI_BASE_URL, FASTAPI_API_KEY
├── data/
│   └── datasources/
│       └── remote/
│           └── backend_api_service.dart  ✅ Created
├── domain/
│   └── repositories/
│       └── auth_repository.dart     # Extend with backend login
└── presentation/
    └── providers/
        └── auth_provider.dart       # Create Riverpod provider
```

### 3. Auth Flow Steps

#### Step 1: Firebase Sign In
```dart
// In AuthRepositoryImpl
final credential = await _firebaseAuth.signInWithEmailAndPassword(
  email: email,
  password: password,
);
```

#### Step 2: Get Firebase Token
```dart
final firebaseToken = await user.getIdToken(true);
```

#### Step 3: Exchange for Backend JWT
```dart
// POST /api/v1/auth/firebase
final response = await _backendApi.loginWithFirebase(firebaseToken);
// Save tokens to TokenManager
```

#### Step 4: Use JWT for API Calls
```dart
// Dio interceptor adds Authorization: Bearer <token>
final response = await _backendApi.getUserCollections();
```

### 4. Testing Flow

1. **Start Backend**
   ```powershell
   cd backend && venv\Scripts\python.exe -m uvicorn main:app --port 8002
   ```

2. **Test Health**
   ```
   GET http://localhost:8002/health
   ```

3. **Test Auth Endpoint**
   ```
   POST http://localhost:8002/api/v1/auth/firebase
   Headers: X-API-Key: <key>
   Body: {"firebase_token": "<firebase_id_token>"}
   ```

4. **Test Secured Endpoint**
   ```
   GET http://localhost:8002/test/auth
   Headers:
     - X-API-Key: <key>
     - Authorization: Bearer <jwt_token>
   ```

### 5. Security Checklist

- [ ] `.env` file NEVER committed
- [ ] API key validated on all requests
- [ ] JWT tokens have expiry (30 min)
- [ ] Refresh token rotation implemented
- [ ] Tokens cleared on logout
- [ ] HTTPS in production

### 6. Error Handling

| Error | Cause | Solution |
|-------|-------|----------|
| 401 | Invalid/missing JWT | Refresh token or re-login |
| 403 | Invalid API key | Check X-API-Key header |
| 500 | Server error | Check backend logs |

## Files Created Today

- ✅ `lib/core/network/dio_client.dart` - Dio with interceptors
- ✅ `lib/core/services/token_manager.dart` - Token storage
- ✅ `lib/data/datasources/remote/backend_api_service.dart` - API client
- ✅ `docs/AUTH_FLOW.md` - Full documentation
- ✅ `backend/app/core/config.py` - Added `extra = "ignore"` for .env

## Next Steps

1. Create login screen UI
2. Implement Riverpod auth state
3. Add Firebase configuration
4. Test complete flow end-to-end
