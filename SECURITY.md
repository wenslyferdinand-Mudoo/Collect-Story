# 🔐 Collect Story - Security Documentation

## Architecture de Sécurité SaaS

### Vue d'ensemble

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                           CLIENT (Flutter)                                  │
│  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐              │
│  │   AUCUN SECRET  │  │  Firebase Auth  │  │ Public Backend  │              │
│  │   Fournisseurs  │  │   ID Token      │  │      URL        │              │
│  └─────────────────┘  └─────────────────┘  └─────────────────┘              │
└─────────────────────────────────────────────────────────────────────────────┘
         │                       │                       │
         │                       │                       │
         ▼                       ▼                       ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                         BACKEND (FastAPI)                                   │
│  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐              │
│  │   TMDb API Key  │  │  Firebase Admin │  │   JWT Secret    │              │
│  │   AniList Cred  │  │     SDK Key     │  │   Database PW   │              │
│  └─────────────────┘  └─────────────────┘  └─────────────────┘              │
└─────────────────────────────────────────────────────────────────────────────┘
         │                       │
         ▼                       ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                       EXTERNAL SERVICES                                     │
│                    TMDb │ AniList │ Firebase │ PostgreSQL                    │
└─────────────────────────────────────────────────────────────────────────────┘
```

## 🚫 Interdit (Sécurité)

| ❌ Ne JAMAIS faire | Raison |
|-------------------|--------|
| Hardcoder API keys dans Flutter | Code client est visible/extractible |
| Appeler TMDb directement depuis Flutter | Expose la clé API |
| Stocker Firebase Admin SDK dans l'app | Accès complet à la base de données |
| Ignorer les Firestore Rules | Accès non contrôlé aux données |
| Utiliser HTTP en production | Interception des données |
| Logger des tokens/secrets | Fuite d'informations |
| Confier .env (avec secrets) à git | Exposition publique des secrets |

## ✅ Autorisé (Sécurité)

| ✔️ Bonnes pratiques | Implémentation |
|--------------------|----------------|
| Flutter → FastAPI uniquement | Proxy authentifié pour TMDb/AniList/YouTube |
| Authentification Firebase | Firebase ID token vérifié côté backend |
| Firestore Rules strictes | User-isolation |
| Rate Limiting | 100 req/min par IP/user |
| HTTPS uniquement | Certificats valides |
| Secrets dans backend .env | Variables d'environnement |
| .gitignore pour .env | Protection version control |

## 🔑 Gestion des Secrets

### Backend (`backend/.env`)

```bash
# API Keys (jamais exposés au client)
TMDB_API_KEY=sk_xxxxxxxxxxxx
ANILIST_CLIENT_SECRET=xxxxxxxx

# Firebase Admin (accès serveur uniquement)
FIREBASE_PRIVATE_KEY="-----BEGIN PRIVATE KEY-----..."
FIREBASE_CLIENT_EMAIL=firebase-adminsdk@....iam.gserviceaccount.com

# JWT (authentification API)
JWT_SECRET=openssl_rand_hex_32_chars_minimum
```

### Frontend (configuration publique au build)

Flutter reçoit uniquement l'URL publique FastAPI et les identifiants client Firebase publics via `--dart-define` ou `--dart-define-from-file`. Aucun secret fournisseur, Firebase Admin ou clé interne n'est distribué dans l'application.

```bash
cp firebase.defines.example.json firebase.defines.json
flutter run --dart-define-from-file=firebase.defines.json
```

Le fichier local `firebase.defines.json` est ignoré par Git. Les clés TMDb, YouTube, les secrets AniList OAuth et les clés internes restent dans l'environnement backend.
 
## 🛡️ Layers de Sécurité

### 1. Transport (HTTPS/TLS)
```
Flutter App ──TLS──► FastAPI ──TLS──► Firebase/TMDb
```

### 2. Authentification (JWT + Firebase)
```
1. User signs in with Firebase Auth (client-side)
2. Flutter sends Firebase ID Token to content-provider proxy routes
3. FastAPI verifies that token with Firebase Admin SDK
4. FastAPI calls TMDb/AniList/YouTube using server-side credentials
5. Legacy application routes may continue using the existing backend JWT contract
```

### 3. Autorisation (Firestore Rules)
```javascript
// Users can only access their own data
match /users/{userId} {
  allow read, write: if request.auth.uid == userId;
}
```

### 4. Rate Limiting
```python
# 100 requests per minute per user
@app.get("/content/trending")
@rate_limit(requests=100, window=60)
async def get_trending():
    ...
```

### 5. Input Validation
```python
# Pydantic schemas validate all inputs
class CollectionItemCreate(BaseModel):
    content_id: str = Field(..., min_length=1, max_length=100)
    rating: Optional[int] = Field(None, ge=1, le=10)
```

## 🔥 Firestore Security Rules

### Règles fondamentales

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {

    // Users: only owner can access
    match /users/{userId} {
      allow read, write: if request.auth != null
                         && request.auth.uid == userId;
    }

    // Collections: authenticated users only, owner checks
    match /collections/{docId} {
      allow read, write: if request.auth != null
                         && resource.data.userId == request.auth.uid;
    }

    // Gamification: server-side writes only
    match /userStats/{userId} {
      allow read: if request.auth != null
                  && request.auth.uid == userId;
      allow write: if false; // Server SDK only
    }
  }
}
```

## 🧪 Tests de Sécurité

### Checklist de vérification

```bash
# 1. Vérifier qu'aucun secret n'est dans le code
grep -r "api_key\|secret\|password" --include="*.dart" lib/
# Devrait retourner vide ou uniquement des références à .env

# 2. Vérifier .env est ignoré
git check-ignore .env
# Devrait retourner .env

# 3. Vérifier Firebase Admin n'est pas dans l'app
find . -name "*-service-account.json" -not -path "./backend/*"
# Devrait retourner vide

# 4. Test endpoint sécurisé
curl -X GET http://localhost:8000/api/v1/collections/
# Devrait retourner 401 Unauthorized

curl -X GET -H "Authorization: Bearer invalid_token" \
  http://localhost:8000/api/v1/collections/
# Devrait retourner 401 Unauthorized
```

## 🚨 Incident Response

### Si une clé API est exposée :

1. **Révoquer immédiatement** :
   - TMDb: Dashboard → API → Revoke Key
   - Firebase: Console → Settings → Generate New Key

2. **Changer les secrets** :
   ```bash
   # Générer nouveau JWT secret
   openssl rand -hex 32

   # Mettre à jour .env
   # Redéployer backend
   ```

3. **Auditer l'accès** :
   - Vérifier logs Firebase
   - Vérifier requêtes TMDb
   - Chercher patterns suspects

4. **Communiquer** :
   - Notifier utilisateurs si données compromise
   - Documenter l'incident

## 📚 Ressources

- [OWASP API Security Top 10](https://owasp.org/www-project-api-security/)
- [Firebase Security Rules](https://firebase.google.com/docs/firestore/security/get-started)
- [FastAPI Security](https://fastapi.tiangolo.com/tutorial/security/)
- [TMDb API Terms](https://www.themoviedb.org/documentation/api/terms-of-use)

## ✅ Validation Finale

Avant production, vérifier :

- [ ] `.env` dans `.gitignore`
- [ ] Aucun secret hardcodé dans le code
- [ ] HTTPS activé partout
- [ ] Firestore Rules déployés et testés
- [ ] Rate limiting configuré
- [ ] JWT secrets forts (32+ chars)
- [ ] Firebase Admin SDK sécurisé (backend only)
- [ ] Logging ne capture pas de tokens/secrets
- [ ] CORS configuré pour origines connues uniquement
- [ ] Dépendances à jour (pas de CVE connues)

---

**Pour toute question de sécurité**: security@collectstory.app
