# Collect Story — Audit Production-Readiness

**Date:** 2026-04-27  
**Auditeur:** Cascade (Principal Mobile Architect / Senior Backend / Firebase Engineer)  
**Périmètre:** Flutter app (`lib/`) + FastAPI backend (`backend/`) + config (`.env`, Firebase, Android/iOS)  
**Objectif:** Identifier toutes les causes racines, proposer des correctifs minimaux non destructifs, et ordonner le travail par priorité.

---

## 0. Verdict global

L'app n'est **pas un prototype d'étudiant**. L'architecture Clean / Riverpod / GoRouter / Firebase / FastAPI est **majoritairement saine** :

- State machine d'auth bien conçue (`AuthStatus` explicite, pas de race condition).
- Router single-source-of-truth avec `refreshListenable`.
- Mapping d'erreurs Firebase + Google Sign-In déjà détaillé (le message générique "An unexpected error occurred" est en fait un *fallback* — voir §2.1).
- Backend FastAPI structuré (auth, content, gamification, youtube, collections, quiz, search), Sentry intégré.
- Fallback `Backend → TMDB direct` correctement implémenté pour rester fonctionnel sans backend.

Mais il y a des **données fantômes** dans plusieurs écrans (Profile, Dashboard, Gamification) parce que `UserEntity` côté Flutter est rempli **uniquement avec Firebase Auth**, jamais avec Firestore — donc `totalXp`, `currentLevel`, `totalMovies`, etc. sont toujours `0`. C'est le **bug invisible n°1**.

Les autres bugs visibles ont des causes **précises et localisées**, pas systémiques.

---

## 1. Carte des causes racines (priorisée)

| # | Symptôme | Cause racine | Fichier(s) | Sévérité |
|---|---|---|---|---|
| 1 | "An unexpected error occurred" sur Google Sign-In | **SHA-1 debug non enregistré dans Firebase Console** (pas un bug code) | `android/app/google-services.json` + Firebase Console | 🔴 Bloquant |
| 2 | XP toujours `0`, Niveau toujours `1`, Profile vide | `_mapFirebaseUserToEntity` ne lit jamais Firestore. `UserEntity` n'est jamais hydratée avec stats | `auth_repository_impl.dart:306-314` | 🔴 Bloquant UX |
| 3 | Home blank si backend down | TMDB key Flutter présente mais permission Internet Android peut bloquer ; pas de retry exponentiel | `discovery_provider.dart`, `AndroidManifest.xml` | 🟠 Majeur |
| 4 | `DashboardScreen` montre des chiffres **codés en dur** (12 / 8 / 5) | Données mock jamais remplacées | `dashboard_screen.dart:29-31` | 🔴 "Fake data" |
| 5 | `ProfileScreen` settings tiles avec `onTap: () {}` (boutons morts) | Navigation non câblée | `profile_screen.dart:331` | 🟠 Dead UI |
| 6 | "Mot de passe oublié" → `onPressed: () {}` | Reset password non câblé alors que le repo l'implémente | `login_screen.dart:172` | 🟠 Dead UI |
| 7 | "Voir tout" sur les rails (Tendances/Populaire/Top) → `onPressed: () {}` | Pas de route `/category/:type` | `home_screen.dart:528` | 🟡 Mineur |
| 8 | "Activité récente / Voir tout" sur Profile → `onTap: () {}` | Idem | `profile_screen.dart:204` | 🟡 Mineur |
| 9 | "Apple Sign-In" → SnackBar "coming soon" | Doc claire mais à masquer en prod (ou impl) | `login_screen.dart:45-49` + `auth_repository_impl.dart:227-232` | 🟡 Mineur |
| 10 | Bottom overflow possible sur Login/Register avec clavier | `SingleChildScrollView` OK sur Login. À vérifier Register et Add-to-collection | divers | 🟠 À vérifier |
| 11 | Categories chip "Favoris" / "Anime" / "Manga" sans navigation | `_CategoryChip` n'a pas d'`onTap` | `home_screen.dart:450-488` | 🟠 Dead UI |
| 12 | Settings "Notifications", "Confidentialité", "Langue" → `onTap: () {}` | Sous-écrans absents | `settings_screen.dart:42, 48, 54` | 🟠 Dead UI |
| 13 | Pas de "Supprimer mon compte" alors que les stores le demandent (Apple Guideline 5.1.1(v)) | Manquant | `settings_screen.dart` | 🟠 Conformité store |
| 14 | Internal API key `flutter_internal_key_for_collectstory_app` ≠ backend `35a2236915...` | **Mismatch** des `INTERNAL_API_KEY` Flutter ↔ Backend | `.env` (root) vs `backend/.env` | 🔴 Backend rejettera 403 |
| 15 | `FIREBASE_*_API_KEY=AIzaSyXXXX...` placeholders dans `.env` Flutter | Valeurs jamais remplies — Flutter retombe sur `google-services.json` natif (heureusement) | `.env` (root) | 🟠 Configuration |
| 16 | TMDB key présente dans Flutter `.env` malgré la règle "all APIs in backend" | Architecture mixte (fallback dev). À documenter clairement | `.env`, `tmdb_direct_service.dart` | 🟠 Sécurité (acceptable en dev) |
| 17 | Aucun retry sur Dio backend | timeouts 30s mais une seule tentative | `dio_client.dart:13-27` | 🟡 Robustesse |
| 18 | Health check timestamp **codé en dur** | `"2024-01-01T00:00:00Z"` | `backend/main.py:117` | 🟡 Bug évident |
| 19 | "Mot de passe oublié" et "Apple Sign In" sur login affichent juste un toast | Manque écran reset password fonctionnel | `login_screen.dart` | 🟠 |
| 20 | `clearError` dans `AuthNotifier` met l'état à `unauthenticated` même si on était `authenticated` | Bug subtil — si on est connecté et qu'une opération annexe échoue, on devient déconnecté | `auth_provider.dart:223-227` | 🟠 |

---

## 2. Détails par cluster

### 2.1 Auth — Google Sign-In

#### Diagnostic

Le code dans `auth_repository_impl.dart:142-224` est **déjà robuste** :

- Sign-out préventif pour éviter session zombi.
- Détection `idToken == null` → message clair pointant vers SHA-1.
- Mapping `PlatformException` → `ApiException: 10` → message dev-error explicite.
- Logs détaillés à chaque étape.

Le toast "An unexpected error occurred" que vous voyez vient du `catch` générique **côté `signInWithEmailAndPassword`** (ligne 102) ou de l'auth_provider ligne 130/180. Il s'affiche quand l'`idToken` est obtenu mais que `signInWithCredential` échoue avec une exception **non FirebaseAuthException et non PlatformException** (cas rare : exception réseau bas niveau, Crashlytics non configuré, etc.).

#### Cause racine probable

> **SHA-1 debug du keystore n'est pas dans Firebase Console.** Le picker s'ouvre (le client OAuth Web existe), l'utilisateur choisit son compte, mais `googleAuth.idToken` est `null` côté Android → message "Google Sign-In configuration error" doit s'afficher. Si vous voyez "An unexpected error occurred", c'est probablement que le code lance une exception **avant** ce contrôle (par ex. `_googleSignIn.signOut()` qui throw silencieusement, ou un crash dans l'import package).

#### Action requise (vous)

```powershell
cd android
.\gradlew signingReport
```

Notez `SHA1` et `SHA-256` du *Variant: debug, Config: debug*.  
→ Firebase Console → ⚙️ Project settings → vos apps Android → Add fingerprint × 2  
→ Téléchargez le nouveau `google-services.json` → `android/app/`  
→ `flutter clean && flutter pub get && flutter run`

#### Action côté code (P1)

- Améliorer le `catch (e)` final pour exposer le `e.runtimeType` et un fragment du message au lieu de "An unexpected error occurred".
- Ajouter dans `auth_provider.dart` un mapping `e.toString()` plus parlant.

### 2.2 Profile / Dashboard / Gamification — Données mortes

#### Cause racine

`UserEntity` est créée *uniquement* à partir de `firebase_auth.User` (id, email, displayName, photoUrl, createdAt). Aucun champ Firestore (`totalXp`, `currentLevel`, `badges`, stats par type, premium, streak) n'est jamais lu.

Conséquence : Profile affiche éternellement "Niveau 1 / 0 XP", Dashboard affiche "12 / 8 / 5" (mock dur).

#### Correctif (P2)

1. Créer une méthode `_fetchOrCreateFirestoreProfile(User)` dans `auth_repository_impl.dart` qui:
   - Lit `users/{uid}` dans Firestore via `cloud_firestore`.
   - Si absent → crée le doc avec valeurs par défaut.
   - Merge dans `UserEntity` en utilisant `copyWith`.
2. L'appeler dans `_bind()` après chaque `authStateChanges` non-null.
3. Brancher `gamificationProvider` sur les vrais endpoints `/api/v1/gamification/stats` et `/api/v1/gamification/badges`.
4. Remplacer `dashboard_screen.dart:29-31` par les vraies stats issues du `userEntity`.

### 2.3 Home — TMDB & images

#### Diagnostic

L'architecture fallback est correcte. Les rails utilisent `CachedNetworkImage` avec placeholder + errorWidget — bon. Le bug "infinite loading" est probablement dû à :

1. **Permissions Internet Android manquantes** — vérifier `android/app/src/main/AndroidManifest.xml`.
2. **DNS / CORS sur émulateur** : `localhost:8000` n'est pas joignable depuis l'émulateur Android (il faut `10.0.2.2:8000`).
3. **Backend pas démarré** ET `TMDB_API_KEY` Flutter vide → fallback échoue silencieusement.

#### Correctif (P1)

- `EnvConfig.fastApiBaseUrl` doit pointer vers `http://10.0.2.2:8000` sur émulateur Android (déjà à `http://localhost:8000/api/v1`, ce qui est faux pour Android).
- Ajouter retry exponentiel (3 tentatives) sur `Dio` requests GET.
- Logger explicitement quand `_tmdb.isAvailable == false` pour distinguer "no key" vs "network".
- Vérifier `<uses-permission android:name="android.permission.INTERNET" />`.

### 2.4 Bottom navigation & Render overflow

#### Diagnostic

`MainShellScreen` utilise `extendBody: true` + `GlassContainer` + `SafeArea(top: false)` à l'intérieur — **correct**. Les screens enfants compensent avec `kBottomNavSpace = 110` (home_screen). 

#### Risques d'overflow restants à auditer

- `register_screen.dart` (à lire) — clavier ouvert peut pousser.
- `add_to_collection_screen.dart` — formulaire long.
- `quiz_screen.dart` — réponses longues.
- `profile_screen.dart:122` — `SizedBox(height: 80)` mais pas `kBottomNavSpace=110`. Risque sur petits écrans.

#### Correctif (P1)

- Standardiser `kBottomNavSpace = 110` dans un fichier `lib/core/constants/ui_constants.dart`.
- L'appliquer en bas de **chaque** screen sous le shell.
- Wrapper tous les écrans à formulaire dans `SingleChildScrollView` + `resizeToAvoidBottomInset: true` (déjà fait sur Login).

### 2.5 Boutons morts (`onTap: () {}` / `onPressed: () {}`)

Liste exhaustive trouvée dans le code lu :

| Fichier | Ligne(s) | Action attendue |
|---|---|---|
| `login_screen.dart:172` | "Mot de passe oublié ?" | Ouvrir dialog reset password (méthode déjà dans repo) |
| `home_screen.dart:528` | "Voir tout" sur 3 rails | Push vers `CategoryScreen` (à créer) |
| `home_screen.dart:436` (chips) | Catégories Films/Séries/etc. | Push vers `CategoryScreen` filtrée |
| `profile_screen.dart:204` | "Voir tout" activité | Push vers `ActivityHistoryScreen` (à créer) ou Dashboard |
| `profile_screen.dart:331` | 4 settings tiles | Push vers Settings sous-écrans |
| `settings_screen.dart:42, 48, 54` | Notifications, Confidentialité, Langue | Push vers sous-écrans dédiés |

### 2.6 Sécurité backend & .env

#### Findings

- `backend/.env` : ✅ contient bien tous les secrets (TMDB, Firebase Admin, JWT, AniList, YouTube, Sentry).
- Flutter `.env` : ⚠️ contient `TMDB_API_KEY=f8081ecd...` (acceptable comme fallback dev mais à **vider en build prod**).
- ❌ `INTERNAL_API_KEY` mismatch :
  - Flutter `.env`: `flutter_internal_key_for_collectstory_app`
  - Backend `.env`: `35a2236915eda1f871bb3d95473e9c3e2a16445623956621f8ecc25f7cce7551`
  - → Backend va rejeter Flutter avec 403 sur les routes protégées par `require_internal_api_key`.

#### Correctif (P1)

- Aligner les deux `INTERNAL_API_KEY`.
- Documenter que Flutter `.env` ne contient QUE des "secrets non-secrets" (Firebase client config + clé interne + TMDB fallback).
- Pour build prod : un script CI vide `TMDB_API_KEY` dans le bundle.
- Vérifier que `.env` est bien dans `.gitignore` (✅ probable, à confirmer).

### 2.7 Backend FastAPI

#### Findings positifs

- Sentry SDK initialisé (`main.py:21-27`).
- Lifespan async pour init Firebase Admin.
- Middleware setup centralisé.
- Exception handlers globaux.
- `/docs` désactivé en prod.

#### Findings à corriger

| Fichier | Issue | Sévérité |
|---|---|---|
| `main.py:117` | `timestamp: "2024-01-01T00:00:00Z"` codé en dur | 🟡 |
| `main.py:166-169` | Endpoint `/sentry-debug` à supprimer en prod (ou guard sur DEBUG) | 🟠 |
| `main.py:144-163` | Endpoints `/test/*` à supprimer en prod | 🟠 |
| À vérifier : refresh token rotation + revocation | Sécurité JWT | 🟠 |
| À vérifier : rate limiting actif | Anti-DoS | 🟠 |

### 2.8 Onboarding flag

`main.dart:99-106` lit `has_seen_onboarding` synchronement avant `runApp` — pattern correct, pas de flicker.

✅ RAS.

### 2.9 Permissions Android

À auditer (non fait dans ce passage) : `android/app/src/main/AndroidManifest.xml` doit avoir :

```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />  <!-- Android 13+ -->
```

Le workflow `/android-permissions` est référencé. À exécuter en P1.

---

## 3. Plan d'exécution par phase

### Phase 1 — Stabilisation critique (rendre l'app fonctionnelle)

**Objectif:** Build qui démarre, login OK (email & google), home charge, aucun overflow, aucune dead UI critique.

| Tâche | Fichier(s) | Effort |
|---|---|---|
| 1.1 Aligner `INTERNAL_API_KEY` Flutter ↔ Backend | `.env`, `backend/.env` | 5 min |
| 1.2 Vérifier permissions Android Manifest | `AndroidManifest.xml` | 10 min |
| 1.3 Doc claire SHA-1 (script + README + dialog in-app si idToken null) | `auth_repository_impl.dart`, `README.md` | 30 min |
| 1.4 Améliorer messages d'erreur génériques (catch → e.runtimeType) | `auth_repository_impl.dart`, `auth_provider.dart` | 20 min |
| 1.5 `EnvConfig.fastApiBaseUrl`: gérer 10.0.2.2 sur émulateur Android | `env_config.dart` ou platform-aware default | 20 min |
| 1.6 Câbler "Mot de passe oublié" (dialog email + appel `resetPassword`) | `login_screen.dart` | 30 min |
| 1.7 Câbler chips catégories home (push vers search filtré ou CategoryScreen) | `home_screen.dart` | 30 min |
| 1.8 Standardiser `kBottomNavSpace` + appliquer partout | `core/constants/ui_constants.dart` + screens | 30 min |
| 1.9 Fix `clearError` qui force `unauthenticated` | `auth_provider.dart:223-227` | 5 min |
| 1.10 Health check backend → timestamp dynamique | `backend/main.py` | 5 min |

**Total estimé:** 3 h.

### Phase 2 — Profile / Settings / Dashboard 100% opérationnels

| Tâche | Fichier(s) | Effort |
|---|---|---|
| 2.1 `UserEntity` hydratée depuis Firestore (read+create) | `auth_repository_impl.dart`, `firebase_user_service.dart` (nouveau) | 1h30 |
| 2.2 Remplacer données mock Dashboard par vraies stats | `dashboard_screen.dart` | 30 min |
| 2.3 Créer écrans Settings: Notifications, Confidentialité, Langue | nouveau `lib/features/profile/presentation/screens/sub/*` | 2h |
| 2.4 Câbler tous les `onTap: () {}` → vraie navigation | profile_screen, settings | 30 min |
| 2.5 Ajout "Supprimer mon compte" (Apple GR 5.1.1(v)) | settings + repo | 1h |
| 2.6 Édition profil (nom, photo via `image_picker` → Firebase Storage) | nouveau `edit_profile_screen.dart` | 2h |
| 2.7 Theme toggle (light/dark/system) avec persistance | `settings_screen.dart`, `theme_provider.dart` (nouveau) | 1h |

**Total estimé:** 8h30.

### Phase 3 — Gamification réelle

| Tâche | Effort |
|---|---|
| 3.1 Brancher `gamificationProvider` sur `/api/v1/gamification/*` | 1h |
| 3.2 Calcul XP / level depuis backend | 1h |
| 3.3 Streak quotidien (lecture/écriture Firestore) | 1h30 |
| 3.4 Badge unlock animation + Firestore sync | 1h |

### Phase 4 — Backend production-ready

| Tâche | Effort |
|---|---|
| 4.1 Supprimer endpoints `/test/*` et `/sentry-debug` en prod | 15 min |
| 4.2 Health check timestamp dynamique + DB ping + Firebase ping | 30 min |
| 4.3 Rate limiting actif (slowapi) | 1h |
| 4.4 Refresh token rotation + revocation list | 2h |
| 4.5 Logs structurés JSON + corrélation request_id | 1h |
| 4.6 CI/CD (GitHub Actions: lint, test, deploy) | 3h |

### Phase 5 — Premium

| Tâche | Effort |
|---|---|
| 5.1 Intégration RevenueCat ou Stripe Mobile | 4h |
| 5.2 Backend webhooks + sync `isPremium` Firestore | 2h |
| 5.3 Premium UI (gating, feature flags) | 2h |
| 5.4 Restore purchases + cross-platform | 2h |

---

## 4. Ce que je NE peux PAS faire à votre place

- Ajouter le SHA-1 dans Firebase Console.
- Régénérer `google-services.json`.
- Lancer le backend FastAPI (`uvicorn main:app --reload`).
- Tester sur device réel.
- Acheter un domaine `collectstory.app` / configurer DNS.
- Configurer App Store Connect / Play Console.

Je peux par contre **scripter** ces étapes, écrire la doc précise, et préparer le code pour qu'elles soient triviales.

---

## 5. Recommandations finales

1. **Ne touchez pas l'architecture auth/router** — elle est saine.
2. **Hydratez `UserEntity` depuis Firestore en priorité** — c'est le plus gros levier UX.
3. **Standardisez les espaces bottom** pour tuer les overflow définitivement.
4. **Alignez `INTERNAL_API_KEY`** pour que le backend accepte Flutter.
5. **Avant chaque phase**, faites un commit Git pour rollback facile.

Lorsque vous validez ce rapport, indiquez par quelle phase démarrer (P1 conseillé) et je l'exécute en gardant la discipline "minimal + non destructif + tests".
