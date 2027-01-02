# 🔒 Collect Story - Security Checklist

## Pre-Commit Security Verification

### ✅ Quick Check (Run Before Every Commit)

```bash
# 1. Check Git status
git status

# 2. Verify sensitive files are ignored
git check-ignore .env
git check-ignore google-services.json
git check-ignore GoogleService-Info.plist
git check-ignore firebase-key.json
git check-ignore venv/
git check-ignore __pycache__/

# 3. Check what will be committed
git diff --cached --name-only
```

**Expected Output:**
- All `git check-ignore` commands should return the file name (meaning they ARE ignored)
- `git diff --cached` should NOT show any sensitive files

---

## 🔴 CRITICAL: Files That Must NEVER Be Committed

| File Pattern | Reason | Risk Level |
|-------------|--------|------------|
| `.env` | Contains API keys, secrets | 🔴 CRITICAL |
| `.env.*` | Environment configs | 🔴 CRITICAL |
| `google-services.json` | Firebase Android config | 🔴 CRITICAL |
| `GoogleService-Info.plist` | Firebase iOS config | 🔴 CRITICAL |
| `firebase-key.json` | Firebase Admin SDK | 🔴 CRITICAL |
| `serviceAccountKey.json` | Service account creds | 🔴 CRITICAL |
| `*.pem` | SSL certificates | 🔴 CRITICAL |
| `*.key` | Private keys | 🔴 CRITICAL |
| `*.p12` | Keystore files | 🔴 CRITICAL |
| `secrets.json` | Secret configs | 🔴 CRITICAL |
| `credentials.json` | OAuth credentials | 🔴 CRITICAL |
| `venv/` | Python environment | 🟡 HIGH |
| `__pycache__/` | Python cache | 🟡 HIGH |
| `*.log` | Log files | 🟢 MEDIUM |

---

## ✅ ALLOWED: Files That CAN Be Committed

| File | Purpose |
|------|---------|
| `firebase.defines.example.json` | Exemple de configuration Firebase publique au build |
| `SECURITY.md` | Security documentation |
| `.gitignore` | Git ignore rules |
| `pubspec.yaml` | Flutter dependencies |
| `requirements.txt` | Python dependencies |

---

## 🚨 Emergency: If Secret Was Accidentally Committed

### Immediate Actions (Within 5 minutes)

```bash
# 1. Identify the commit
git log --oneline --all | head -20

# 2. Revert the specific file
git checkout HEAD~1 -- path/to/secret-file
git commit -m "Remove accidentally committed secret"

# 3. Rotate the compromised key
# - TMDb: Regenerate API key in settings
# - Firebase: Generate new service account
# - AniList: Revoke and recreate OAuth app
# - JWT: Generate new secret

# 4. Force push (only if not shared)
git push origin main --force-with-lease
```

### Key Rotation Checklist

- [ ] TMDb API Key rotated
- [ ] TMDb Read Access Token rotated
- [ ] Firebase Service Account regenerated
- [ ] JWT Secret regenerated
- [ ] Internal API Key changed
- [ ] AniList Client Secret rotated (if used)
- [ ] `.env` updated with new keys
- [ ] Backend redeployed with new keys
- [ ] Old keys revoked in respective dashboards

---

## 🔧 Architecture Security Rules

### Rule 1: Secrets Stay in Backend Only

```
✅ CORRECT:
Flutter → FastAPI (with secrets) → TMDb/AniList

❌ FORBIDDEN:
Flutter → TMDb directly with API key
```

### Rule 2: No Hardcoded Secrets in Code

```dart
// ❌ FORBIDDEN - Never do this
const String apiKey = 'sk_live_1234567890abcdef';

// ✅ CORRECT - Use environment variables
final firebaseIdToken = await FirebaseAuth.instance.currentUser!.getIdToken();
```

### Rule 3: Firebase ID Token for provider proxies

Les proxys TMDb, AniList, YouTube et recherche exigent `Authorization: Bearer <firebase_id_token>`. Les clés internes et les clés fournisseurs restent exclusivement côté backend.

## 📋 Daily Security Checklist

### For Developers

- [x] `backend/.env` exists locally (not committed) — vérifié le 2026-12-29 : ignoré (`.gitignore:13`), non suivi
- [x] `firebase.defines.example.json` contains public Firebase config only — vérifié le 2026-12-29 : valeurs à remplacer et identifiants publics du projet
- [x] No secrets in console.log / print statements — vérifié le 2026-12-29 par recherche de motifs (`lib/`, `backend/app/`) ; fuite de la clé YouTube dans les journaux corrigée (`backend/test_secret_redaction.py`)
- [ ] No secrets in error messages — clés TMDb/YouTube masquées (testé) ; il reste des réponses qui renvoient `str(e)` au client, à auditer
- [x] API keys only used in backend — vérifié le 2026-12-29 : aucune clé fournisseur dans `lib/` (seule la configuration cliente Firebase, publique)

### CI / pipeline (vérifié post-merge main `7394c85`, 2027-01-02)

- [x] GitHub Secret scan clean — job « Secret scan » SUCCESS sur le run post-merge de `main`
- [x] APK/AAB signés réels jamais produits automatiquement sur PR/push — porte `workflow_dispatch` + `authorize_real_release_artifacts` (lot CN), job vert
- [x] pip-audit sans vulnérabilité connue — job « Backend dependency security audit » SUCCESS (pile modernisée, ignore justifié `PYSEC-2025-183`)
- [x] Crashlytics build ID présent en build R8 — smoke test émulateur API 29/34 SUCCESS (lot CO, plugin Gradle 3.0.8, uploads symboles désactivés)

### For DevOps

- [ ] Production `.env` stored securely (not in repo)
- [ ] Firebase Admin SDK JSON stored securely
- [ ] SSL certificates properly configured
- [ ] Backend environment variables encrypted at rest

---

## 🔍 Automated Security Scanning

### Pre-Commit Hook (Recommended)

Create `.git/hooks/pre-commit`:

```bash
#!/bin/bash

# Check for secrets in staged files
if git diff --cached --name-only | xargs grep -l "sk_live\|private_key\|password.*=" 2>/dev/null; then
    echo "⚠️  Potential secret detected in commit!"
    echo "Review the files above before committing."
    exit 1
fi

echo "✅ Security check passed"
```

Make it executable:
```bash
chmod +x .git/hooks/pre-commit
```

---

## 📞 Security Incident Response

### If You Suspect a Breach

1. **Stop** - Don't push any new commits
2. **Assess** - Check git history for exposed secrets
3. **Rotate** - Immediately regenerate ALL potentially exposed keys
4. **Clean** - Remove secrets from git history if needed
5. **Monitor** - Check for unauthorized API usage in dashboards
6. **Document** - Record what happened and how it was fixed

---

## ✅ Final Verification Commands

```bash
# Verify repository is clean
git status

# Check for any suspicious files
git ls-files | grep -E "\.(env|key|pem|json)$" | grep -v "\.env\.example"

# Check file sizes (secrets are usually small)
git ls-files | xargs ls -la | sort -k5 -n | tail -20

# View recent commits
git log --oneline -10
```

---

**Remember: Security is everyone's responsibility.**

**When in doubt, rotate the key.**

**Better safe than compromised.**
