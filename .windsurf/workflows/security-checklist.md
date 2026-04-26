---
description: Security validation before commits and deployments
tags: [security, git, secrets, compliance]
---

# Security Validation Checklist

## Pre-Commit Security Check

### 1. Check for Secrets in Code
```bash
# Search for potential secrets
grep -r "api_key\|apikey\|password\|secret\|token" --include="*.dart" --include="*.py" lib/ backend/

# Check .env files are gitignored
git check-ignore backend/.env
git check-ignore .env
```

### 2. Files That Must NEVER Be Committed

#### Critical (Secrets)
- [ ] `.env` (root)
- [ ] `backend/.env`
- [ ] `backend/firebase-service-account.json`
- [ ] `*.keystore`
- [ ] `*.jks`
- [ ] `google-services.json` (with real values)
- [ ] `GoogleService-Info.plist` (with real values)

#### Allowed (Placeholders)
- [ ] `.env.example` ✅ Must use `YOUR_*_HERE` placeholders
- [ ] `backend/.env.example` ✅ Must use placeholders

### 3. Verify .gitignore

Ensure these patterns exist:
```gitignore
# Environment files
.env
.env.local
.env.*.local
!.env.example

# Backend secrets
backend/.env
backend/.env.local
backend/config/service-account.json
backend/*.pem
backend/*.key

# Firebase
android/app/google-services.json
ios/Runner/GoogleService-Info.plist
lib/core/constants/firebase_config.dart

# Certificates
*.p12
*.p8
*.pem
*.key
*.crt
```

### 4. API Key Security Rules

| Location | Rule |
|----------|------|
| Flutter Code | ❌ NEVER hardcode API keys |
| .env file | ✅ Use EnvConfig class |
| Backend | ✅ Use Pydantic Settings |
| GitHub | ❌ NEVER commit real keys |

### 5. Backend Security Configuration

#### config.py Must Have:
```python
class Settings(BaseSettings):
    # ... other fields ...
    
    class Config:
        env_file = ".env"
        env_file_encoding = "utf-8"
        case_sensitive = True
        extra = "ignore"  # ✅ Allow extra fields in .env
```

### 6. Flutter Security Configuration

#### EnvConfig class requirements:
```dart
class EnvConfig {
  static String get fastApiApiKey {
    final key = dotenv.env['FASTAPI_API_KEY'];
    if (key == null || key.isEmpty) {
      throw Exception('FASTAPI_API_KEY not configured');
    }
    return key;
  }
  
  static String get fastApiBaseUrl {
    final url = dotenv.env['FASTAPI_BASE_URL'];
    if (url == null || url.isEmpty) {
      throw Exception('FASTAPI_BASE_URL not configured');
    }
    return url;
  }
}
```

### 7. Emergency: Secret Exposed

If secrets committed accidentally:

```bash
# 1. Remove from history (DESTRUCTIVE!)
git filter-branch --force --index-filter \
"git rm --cached --ignore-unmatch path/to/file" \
--prune-empty --tag-name-filter cat -- --all

# 2. Force push
git push origin --force --all

# 3. Rotate ALL exposed secrets immediately
```

### 8. Before Production Deployment

- [ ] JWT_SECRET changed from development value
- [ ] INTERNAL_API_KEY changed from development value
- [ ] Firebase project switched to production
- [ ] HTTPS only (no HTTP)
- [ ] Sentry DSN configured
- [ ] Rate limiting enabled

### 9. Security Files Created

- ✅ `SECURITY.md` - Security architecture
- ✅ `SECURITY_CHECKLIST.md` - Pre-commit checks
- ✅ `SECURITY_REPORT.md` - Incident report template
- ✅ `.gitignore` - Comprehensive security rules

### 10. Current Secrets (Development Only)

| Secret | Location | Status |
|--------|----------|--------|
| JWT_SECRET | backend/.env | ✅ Secured |
| INTERNAL_API_KEY | backend/.env, .env | ✅ Secured |
| Firebase Credentials | backend/.env | ✅ Secured |
| TMDB API Key | backend/.env | ✅ Secured |
