# Collect Story — Notes d'environnement de développement

## Piège critique : VSCODE_CWD

Les terminaux ouverts depuis l'IDE (Windsurf/Devin) héritent de la variable
d'environnement `VSCODE_CWD`. Sa présence fait croire à `firebase-tools`
qu'il s'exécute dans l'extension VS Code, ce qui brise la résolution de ses
fichiers de templates (erreur `ENOENT .../lib/templates/...`).

**Workaround obligatoire pour toute commande `firebase` locale :**

```bash
env -u VSCODE_CWD npx firebase <commande>
```

La CI GitHub n'est pas affectée (variable absente).

## Commandes de vérification

- Tests des règles Firestore (émulateur) :
  `env -u VSCODE_CWD npx firebase emulators:exec --project collect-story-rules-test --only firestore "npm run test:rules"`
  État au 2026-12-14 : 7/7 PASS en local.
- Backend : `cd backend && venv/Scripts/python -m pytest` (venv présent dans `backend/venv`)
- Flutter : `flutter analyze` / `flutter test`

## Versions de référence (2026-12-30)

- Node 26.14.0, npm 11.21.3, Java 17.0.18, Flutter **3.50.3** stable (aligné sur
  la CI — `pubspec.lock` doit être régénéré avec cette version), Python 3.15.2
- Backend : pile de dépendances modernisée 2026-12-30 (fastapi 0.170,
  starlette 1.x, pydantic 2.14, pytest 9) — `python-jose`, `aiohttp`,
  `python-multipart`, `slowapi`, `fastapi-limiter` supprimés (inutilisés).
  pip-audit : `--ignore-vuln PYSEC-2025-183` (CVE disputée, aucune version
  corrigée n'existe).
- `firebase-tools` : épinglé **13.29.2** dans `package.json` (ne pas desserrer
  en `^` — npm le fait automatiquement lors d'un `npm install <pkg>` ciblé,
  vérifier `git diff package.json` après toute installation).
- firebase-tools global : 15.20.0 — les commandes du projet doivent passer par
  `npx` pour utiliser la version locale épinglée.

## Sécurité

- `node_modules/` est ignoré par Git (ajouté 2026-12-14).
- `.env`, `backend/.env`, `android/app/google-services.json` : présents en local,
  ignorés par Git, ne jamais commiter.
