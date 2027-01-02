# Collect Story - Le Cerveau de Ta Vie Cinématographique

Une application Flutter professionnelle pour tracker, organiser et gamifier ta vie cinématographique (films, séries, anime, manga, comics).

## 🎯 Objectif

Collect Story est le "cerveau" de ta vie cinématographique. Elle permet de :
- **Tracker** : Films, séries, anime, manga, comics
- **Organiser** : Tags mémoire, notes, recommandations
- **Gamifier** : XP, niveaux, badges, streaks

## 🏗 Architecture

Le projet suit une **Clean Architecture** avec une approche **Feature-First** :

```
lib/
├── core/                    # Core layer
│   ├── constants/          # App constants
│   ├── theme/              # App theme & colors
│   ├── errors/             # Failure classes
│   ├── router/             # GoRouter configuration
│   ├── di/                 # Dependency injection
│   └── usecases/           # Base usecase classes
├── domain/                  # Domain layer
│   ├── entities/           # Business entities
│   └── repositories/       # Repository contracts
├── data/                    # Data layer
│   ├── models/             # Data models
│   └── datasources/        # Remote & local datasources
├── presentation/            # Presentation layer
│   └── providers/          # Riverpod providers
└── features/                # Feature modules
    ├── auth/               # Authentication
    ├── shell/              # Main shell with bottom nav
    ├── discovery/          # Discovery/Search
    ├── collection/         # Collection management
    ├── gamification/       # XP, levels, badges
    └── profile/            # Profile & settings
```

## 🛠 Stack Technique

### Frontend (Flutter)
- **State Management**: Riverpod
- **Navigation**: GoRouter
- **HTTP Client**: Dio + Retrofit
- **Local Storage**: Hive + SharedPreferences
- **Animations**: Lottie
- **Charts**: fl_chart
- **Firebase**: Auth, Firestore, Analytics, Crashlytics

### Backend
- **Firebase**: Auth, Firestore, Analytics
- **FastAPI**: Gamification, aggregation, API integration

### APIs Externes
- **TMDb**: Films et séries
- **AniList**: Anime et manga
- **OMDb**: Métadonnées additionnelles

## 📱 Features

### Core Features
- [x] Discovery engine avec recherche et filtres
- [x] Collection personnelle avec tags mémoire
- [x] Gamification (XP, niveaux, badges, streaks)
- [x] Dashboard avec statistiques et timeline
- [x] Où regarder (redirection vers plateformes)
- [x] Quiz sur les films récents
- [ ] Système de recommandations IA (futur)
- [ ] Fonctionnalités sociales (futur)

### Gamification
- **XP Formula**: seuil cumulé du niveau n = 100 × n × 1.5 (progression linéaire)
- **Level Titles**: Beginner Watcher → Cinema Explorer → Movie Archivist → Series Master → Master Collector → Cinema Legend → Ultimate Collector → Immortel du Cinéma
- **Badges**: Différentes catégories avec niveaux de rareté


### Sécurité compte et gamification (Lot B)

- La suppression de compte passe par `DELETE /api/v1/users/me`, authentifié par un Firebase ID token récent. Le backend purge les documents et sous-collections possédés avant de supprimer le compte Firebase Auth. En cas d'échec partiel, la requête peut être relancée ; aucun effacement Firestore client n'est autorisé.
- Les récompenses XP sont calculées côté serveur à partir d'événements vérifiés. Il n'existe plus d'API publique acceptant un montant XP, un score de quiz ou un identifiant de badge fourni comme autorité par le client.
- L'historique est stocké sous `users/{uid}/xpHistory/{eventId}`. `eventId` est déterministe à partir de `(source, sourceId)`, garantissant qu'une répétition du même événement ne double pas la récompense. Le propriétaire peut lire l'historique ; seul le backend (Admin SDK) peut l'écrire.
- Le plafond d'attribution est de 500 XP par jour et par compte. Les limites sont appliquées dans la transaction backend.
- Les streaks utilisent le fuseau IANA enregistré dans `users/{uid}.preferences.timezone`. Si la préférence est absente ou invalide, le backend utilise UTC.
- Les quiz doivent exister dans la collection serveur `quizzes`. Le client soumet uniquement les index de réponses ; le backend recalcule le score à partir des bonnes réponses conservées sur le serveur.
- Le seuil linéaire est `XP(n) = round(100 × n × 1.5)`. Il représente le total XP nécessaire pour atteindre le niveau n ; il ne s'agit pas d'une formule de récompense par événement.


#### Compatibilité des anciennes versions

Cette évolution change les contrats de sécurité : les routes gamification, quiz et collections exigent désormais un Firebase ID token. Les anciennes versions qui envoient uniquement le JWT backend recevront une réponse 401. L'ancien endpoint `POST /api/v1/gamification/award-xp` est supprimé (404) ; les anciennes soumissions de quiz qui envoient un score calculé par le client ne sont plus acceptées. Les écritures directes client des champs XP, niveau, badges, streak et compteurs sont refusées par Firestore Rules. Une mise à jour Flutter est nécessaire avant d'activer cette version backend.

#### Migration historique

Depuis le dossier `backend`, exécuter d'abord :

```bash
python -m scripts.migrate_gamification --dry-run
```

Le mode simulation est le mode par défaut. Le script compare `users/{uid}`, `userStats/{uid}` et `streaks/{uid}`, choisit le plus grand total XP au lieu de sommer des historiques potentiellement dupliqués, et signale les divergences à examiner. Il ne supprime aucun document historique. Ne lancer `--apply` qu'après sauvegarde vérifiée et validation manuelle de chaque conflit.

## 🚀 Getting Started

### Prerequisites
- Flutter SDK (>=3.0.0)
- Dart SDK (>=3.0.0)
- Android Studio / VS Code
- Firebase CLI (pour le déploiement)

#### Recette locale Firestore (sans projet réel)
- Node.js 24.24.0 ; Java Temurin 25 (uniquement pour l'émulateur, distinct de la chaîne Android).
- À la racine : `npm ci --ignore-scripts --no-audit --no-fund`, puis `npm audit --audit-level=high`.
- `npx --no-install firebase emulators:exec --project demo-collect-story-rules --only firestore "node --test --test-timeout=15000 tests/firestore.rules.test.js"`.
- Les trois paquets de recette sont fixés par le lock. Les tests utilisent exclusivement le projet fictif `demo-` et ne déploient aucune règle. Les alertes modérées résiduelles sont documentées dans [le rapport d'audit des dépendances](docs/security/DEPENDENCY_AUDIT_2027-01-02.md).

### Installation

1. **Cloner le projet**
   ```bash
   git clone https://github.com/wenslyferdinand-Mudoo/Collect-Story.git
   cd collect-story
   ```

2. **Installer les dépendances**
   ```bash
   flutter pub get
   ```

3. **Générer le code**
   ```bash
   flutter pub run build_runner build --delete-conflicting-outputs
   ```

4. **Configurer Firebase (configuration publique)**
   - Créer ou sélectionner le projet Firebase `collect-story`.
   - Copier `firebase.defines.example.json` vers `firebase.defines.json`.
   - Renseigner les identifiants Firebase publics correspondant à chaque plateforme.
   - Le fichier local `firebase.defines.json` est ignoré par Git.

5. **Lancer l'application**
   ```bash
   flutter run --dart-define-from-file=firebase.defines.json
   ```

   Commandes de lancement et de build (le fichier contient uniquement des identifiants Firebase client publics et l'URL publique FastAPI) :

   ```bash
   # Développement
   flutter run --dart-define-from-file=firebase.defines.json

   # Android
   flutter build apk --release --dart-define-from-file=firebase.defines.json
   flutter build appbundle --release --dart-define-from-file=firebase.defines.json

   # iOS (signature Xcode configurée séparément)
   flutter build ios --release --dart-define-from-file=firebase.defines.json
   flutter build ipa --release --dart-define-from-file=firebase.defines.json

   # macOS
   flutter build macos --release --dart-define-from-file=firebase.defines.json

   # Web
   flutter build web --release --dart-define-from-file=firebase.defines.json
   ```

   **CI de release GitHub Actions :** le workflow `.github/workflows/ci.yml` reconstruit les fichiers temporaires `firebase.defines.json` et `android/app/google-services.json` à partir de configuration factice non secrète pour les PR, puis utilise les secrets dédiés pour les builds signés de distribution. Ces fichiers ne sont jamais versionnés.

   `FIREBASE_DEFINES_JSON` doit contenir uniquement la configuration Firebase publique et `FASTAPI_BASE_URL`, jamais de clé fournisseur, secret Admin, clé interne, keystore ou mot de passe de signature. Les secrets de signature iOS/Android doivent rester gérés séparément par les mécanismes sécurisés du pipeline.

**Sécurité des API externes :** aucune clé TMDb, AniList, YouTube ou clé interne FastAPI ne doit être fournie à Flutter. Les appels de données culturelles passent par FastAPI et utilisent un Firebase ID token dans `Authorization: Bearer`. Les secrets fournisseurs restent dans l'environnement backend. Le fichier `.env` n'est pas un asset Flutter et n'est pas chargé par l'application.

## 📝 Project Structure Details

### Core Layer
- `app_constants.dart` : Routes, API endpoints, constants de gamification
- `app_theme.dart` : Dark theme avec couleurs personnalisées
- `failures.dart` : Classes d'erreurs (ServerFailure, NetworkFailure, etc.)
- `app_router.dart` : Configuration GoRouter avec shell route
- `injection.dart` : Configuration GetIt + Injectable

### Domain Layer
- **ContentEntity** : Entité de contenu (film, série, anime, manga)
- **CollectionItemEntity** : Item dans la collection avec tags mémoire
- **UserEntity** : Utilisateur avec stats de gamification
- **BadgeEntity** : Système de badges avec rareté

### Data Layer
- **ContentModel** : Modèle avec parsers TMDb et AniList
- **CollectionItemModel** : Modèle pour Firestore
- **BackendApiService** : client Dio des endpoints FastAPI
- **AniListRemoteSource** : accès AniList via FastAPI

### Presentation Layer
- **AuthProvider** : État d'authentification
- **DiscoveryProvider** : État de discovery/recherche
- **CollectionProvider** : État de la collection
- **GamificationProvider** : État de gamification (XP, niveaux)

### Feature Screens
- **SplashScreen** : Écran de démarrage avec animation
- **OnboardingScreen** : 3 pages d'onboarding
- **LoginScreen** : Connexion email/password + social
- **HomeScreen** : Discovery avec trending, popular, top rated
- **CollectionScreen** : Gestion de la collection
- **GamificationScreen** : Progression, badges, streaks
- **ProfileScreen** : Profil utilisateur et paramètres

## 🎨 Design System

### Colors
- **Primary**: #9D4EDD (Purple)
- **Secondary**: #C77DFF
- **XP Gradient**: #FFE66D → #FF6B6B
- **Background**: #0A0A0F (Near black)
- **Surface**: #1A1A23

### Typography
- **Display**: Inter (Bold)
- **Body**: Inter (Regular)
- **Brand**: Pacifico (pour le logo)

## 🧪 Testing

```bash
# Run unit tests
flutter test

# Run integration tests
flutter test integration_test/

# Generate coverage report
flutter test --coverage
```

## 📦 Build

```bash
# Android APK
flutter build apk --release

# Android App Bundle
flutter build appbundle --release

# iOS
flutter build ios --release

# Web
flutter build web --release
```

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add some amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## 📄 License

Ce projet est sous licence MIT. Voir le fichier `LICENSE` pour plus de détails.

## 🙏 Credits

- **TMDb** pour l'API films/séries
- **AniList** pour l'API anime/manga
- **Flutter Team** pour le framework incroyable

## 📧 Contact

Pour toute question ou suggestion, contactez-nous à : support@collectstory.app

---

**Collect Story** - *Le cerveau de ta vie cinématographique*

## Collection storage migration (Lot B)

The application collection API now reads and writes the canonical path
`users/{uid}/collection/{itemId}` through the backend Firebase Admin SDK.
Flutter may read its own canonical documents, but client create/update/delete
operations are denied by `firestore.rules`. XP, streaks, counters and badge
qualification are computed by the backend and protected by idempotency keys.

Existing documents in the legacy root `collections` collection are not
silently discarded. Review the migration before changing the deployed backend:

```bash
cd backend
python scripts/migrate_legacy_collections.py                 # dry-run
python scripts/migrate_legacy_collections.py --apply --delete-legacy
```

The second command copies eligible documents to the canonical per-user path,
verifies each destination, then deletes its legacy source. It is an operator
action and was not executed as part of CI or this pull request. Account deletion
continues to purge both canonical nested data and any remaining legacy root
documents so retries remain complete.

## Android release signing and build hardening (Lot C)

Release builds never use the Android debug key. Configure a local upload key in android/key.properties (this file is ignored by Git):

~~~properties
storeFile=app/collect-story-upload.jks
storePassword=YOUR_STORE_PASSWORD
keyAlias=collect-story-upload
keyPassword=YOUR_KEY_PASSWORD
~~~

Create the upload keystore locally with keytool:

~~~bash
keytool -genkeypair -v -keystore android/app/collect-story-upload.jks -keyalg RSA -keysize 4096 -validity 10000 -alias collect-story-upload
~~~

Keep the JKS file and key.properties outside commits and backups. For GitHub Actions, create these repository Actions secrets:
- ANDROID_KEYSTORE_BASE64: base64 encoding of the JKS file (Linux: base64 -w0 android/app/collect-story-upload.jks; PowerShell: [Convert]::ToBase64String([IO.File]::ReadAllBytes("collect-story-upload.jks"))).
- ANDROID_KEY_ALIAS: the alias passed to keytool.
- ANDROID_KEY_PASSWORD: private-key password.
- ANDROID_STORE_PASSWORD: keystore password.
- FIREBASE_DEFINES_JSON: JSON object containing only public Flutter dart-defines (FASTAPI_BASE_URL and Firebase client configuration from firebase.defines.example.json). Never place provider API keys, Firebase Admin credentials, internal API keys or signing values in this JSON.
- GOOGLE_SERVICES_JSON_BASE64: contenu Base64 du fichier `android/app/google-services.json` téléchargé depuis Firebase Console pour l'application Android dont le package est `com.wensly.collectstory`. Ce fichier contient la configuration client Firebase, pas de clé Admin. Linux : `base64 -w0 android/app/google-services.json` ; PowerShell : `[Convert]::ToBase64String([IO.File]::ReadAllBytes("android/app/google-services.json"))`.


The `android-release-build` workflow is pinned to Flutter 3.50.3 and prints the complete `flutter --version` output. Every run creates a non-secret, structurally valid `android/app/google-services.json` for PR builds, generates a short-lived CI keystore with `keytool`, and **must** build a release APK with R8/minify enabled. The job fails if this APK build fails; it is never skipped for missing secrets. When all production signing/Firebase secrets are available, it replaces the dummy configuration with the real Google Services file and builds a separately signed APK and AAB.

The release build enables R8 minification and resource shrinking. ProGuard rules preserve Flutter embedding/plugin registration and runtime metadata; Firebase SDK consumer rules remain in effect. Validate runtime flows on a release candidate before publishing.

Le fichier `google-services.json` réel est ignoré par Git. Pour les builds de PR, le workflow génère un fichier factice valide, non secret, avec le package `com.wensly.collectstory`. Pour les builds signés de distribution, le secret `GOOGLE_SERVICES_JSON_BASE64` remplace ce fichier factice avant la compilation. Le fichier temporaire est supprimé en fin de job.

Le contrôle de signature sans credentials doit échouer explicitement avec `Release signing is not configured`. Ensuite, un keystore jetable est créé dans `RUNNER_TEMP` et sert uniquement au build APK obligatoire de validation CI. Il n'est jamais commité et ne doit jamais être utilisé pour publier une version.

Le manifeste release définit `android:allowBackup="false"` : les sauvegardes Android et transferts automatiques sont désactivés pour éviter l'inclusion de données locales ou de jetons dans une sauvegarde. Les permissions `FOREGROUND_SERVICE*`, `USE_BIOMETRIC` et `USE_FINGERPRINT` sont absentes tant qu'aucun service de premier plan ou flux biométrique actif ne les justifie.

