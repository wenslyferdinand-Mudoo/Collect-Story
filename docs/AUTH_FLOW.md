# Flux d'Authentification - Collect Story

## Architecture

```
┌─────────────┐     Firebase Auth      ┌─────────────┐     Exchange Token     ┌─────────────┐
│   Flutter   │ ─────────────────────→ │   Firebase  │ ─────────────────────→ │   FastAPI   │
│    (User)   │   (email/password)     │   Auth SDK  │   (Firebase → JWT)     │   Backend   │
└─────────────┘                        └─────────────┘                        └─────────────┘
       │                                                                         │
       │                    ┌─────────────────────────────────────────────────────┘
       │                    │ JWT Access Token
       │                    ▼
       └────────────→ ┌─────────────┐
                      │   Secured   │
                      │     API     │
                      └─────────────┘
```

## Flux Complet

### 1. Authentification Firebase (Client)

```dart
// Sign in with email/password
final result = await authRepository.signInWithEmailAndPassword(
  email: 'user@example.com',
  password: 'password123',
);
```

### 2. Échange Token Firebase → JWT (Backend)

```dart
// Automatic after Firebase sign in
final firebaseToken = await user.getIdToken(true);

// POST /api/v1/auth/firebase
// Body: { "firebase_token": "<firebase_id_token>" }

// Response: {
//   "access_token": "<jwt_access_token>",
//   "refresh_token": "<jwt_refresh_token>",
//   "token_type": "bearer",
//   "expires_in": 1800,
//   "user_id": "<uid>",
//   "email": "user@example.com"
// }
```

### 3. Stockage Sécurisé

```dart
// Saved in SharedPreferences (TokenManager)
await _tokenManager.saveTokens(
  accessToken: response.access_token,
  refreshToken: response.refresh_token,
  expiry: DateTime.now().add(Duration(seconds: 1800)),
);
```

### 4. Requêtes API Sécurisées

Les routes de contenu TMDb/AniList, YouTube et recherche exigent le Firebase ID token directement. Le client l'obtient depuis la session Firebase et l'envoie dans `Authorization: Bearer`. Les autres routes historiques continuent d'utiliser le JWT backend stocké par `TokenManager`.

Aucune requête Flutter ne doit contenir `X-API-Key`, `FASTAPI_API_KEY` ou une clé fournisseur.

## Endpoints Backend

| Endpoint | Méthode | Auth | Description |
|----------|---------|------|-------------|
| `/api/v1/auth/firebase` | POST | Firebase ID token dans le corps | Exchange Firebase token for JWT |
| `/api/v1/auth/refresh` | POST | - | Refresh access token |
| `/api/v1/auth/logout` | POST | JWT | Logout and revoke tokens |
| `/api/v1/auth/me` | GET | JWT | Get current user info |

## Headers Requis

### Routes de contenu (TMDb, AniList, YouTube, recherche)
```
Authorization: Bearer <firebase_id_token>
```

### Routes historiques protégées
```
Authorization: Bearer <jwt_access_token>
```

Aucune clé API interne n'est distribuée dans Flutter.

## Refresh Token Automatique

Le `DioClient` gère automatiquement le refresh des tokens expirés:

```dart
onError: (error, handler) async {
  if (error.response?.statusCode == 401) {
    final refreshed = await _handleTokenRefresh();
    if (refreshed) {
      // Retry original request with new token
    }
  }
}
```

## Sécurité

- ✅ **Firebase Auth**: Authentification initiale sécurisée
- ✅ **JWT Tokens**: Tokens signés avec JWT_SECRET
- ✅ **Proxy fournisseur**: clés TMDb/YouTube/AniList conservées côté backend
- ✅ **Token Expiry**: 30 minutes pour access token
- ✅ **Refresh Token**: Rotation automatique
- ✅ **Secure Storage**: Stockage chiffré (à remplacer par flutter_secure_storage en prod)

## Test du Flux

```bash
# 1. Vérifier le backend
curl -s http://localhost:8002/health
# → {"status":"healthy"}

# 2. Test API Key
curl -s -H "X-API-Key: <key>" http://localhost:8002/test/api-key
# → {"message":"API key valid"}

# 3. Test Auth (sans token)
curl -s http://localhost:8002/test/auth
# → 401 Unauthorized
```

## Prochaines Étapes

1. [ ] Configurer Firebase Auth dans Flutter
2. [ ] Créer l'écran de login
3. [ ] Tester le flux complet
4. [ ] Implémenter flutter_secure_storage
5. [ ] Ajouter biometrie/PIN
6. [ ] Gérer les erreurs de réseau
