# Audit Technique Complet – Collect Story

**Date :** 2026-07-08  
**Auditeurs simulés :** Google Staff Engineer (L8/L9), Flutter Tech Lead, Firebase Architect, UX/UI Lead, Mobile Performance Engineer, Security Engineer, QA Lead, DevOps Engineer, Product Architect  
**Périmètre :** Application Flutter (`lib/`), backend FastAPI (`backend/`), infrastructure Firebase/Google Cloud, CI/CD, sécurité, UX/UI, performance, scalabilité  
**Méthodologie :** Analyse statique du code, exécution de `flutter analyze`, exécution des tests Flutter et backend, inspection des fichiers de configuration, revue manuelle des écrans critiques, vérification des règles Firestore et des endpoints backend. Aucun fichier de production n'a été modifié pendant l'audit.

---

## Executive Summary / Verdict Global

Collect Story n'est **pas un prototype amateur**. Le projet présente une architecture globalement saine (Clean Architecture déclarée, Riverpod, GoRouter, FastAPI structuré, Firebase comme backend BaaS), une attention portée à la sécurité (secrets externalisés, `.gitignore` correct, backend avec rate limiting et JWT), et une UI cohérente sur le papier.

Cependant, **l'application n'est pas prête pour une production de masse**. Les problèmes les plus graves sont :

1. **Dette technique et complexité** : plusieurs widgets monstrueux (`gamification_screen.dart` fait 1 965 lignes / 61 KB, `media_details_screen.dart` 51 KB), absence de Repository Pattern sur la collection et le contenu, providers qui appellent directement `BackendApiService`.
2. **Tests quasi inexistants** : 7 tests Flutter pour 102 fichiers Dart ; 27 tests backend pour 48 fichiers Python. Couverture estimée < 5 %.
3. **Accessibilité négligée** : un seul usage de `Semantics` dans toute l'application.
4. **Scalabilité backend fragilisée** : vérification des doublons en mémoire, absence de pagination côté Flutter pour les listes de collection, synchronisation périodique toutes les 25 secondes.
5. **DevOps immature** : CI qui ne bloque pas sur les erreurs (`|| true` partout), pas de CD, pas de build mobile automatisé, pas de tests d'intégration.
6. **Firestore en état instable** : la base existante s'appelle `default`, le `firebase.json` cible implicitement `(default)`, et le déploiement des règles est bloqué par la facturation / l'API Cloud Billing désactivée.

**Note globale actuelle : 52 / 100** (voir grille détaillée en section 14).

---

## 1. Audit de l'Architecture

### Structure des dossiers

```
lib/
├── core/          (constants, di, errors, network, router, services, theme, usecases, widgets)
├── data/          (datasources, models, repositories, services)
├── domain/        (entities, repositories)
├── features/      (auth, collection, discovery, gamification, media, premium, profile, shell)
└── presentation/  (providers legacy, app.dart)
```

La séparation est logique. Cependant :

- `lib/presentation/providers/` contient des providers transversaux (`collection_provider.dart`, `discovery_provider.dart`, `gamification_provider.dart`) alors que des providers équivalents existent dans `lib/features/`. Cela crée une double hiérarchie.
- `lib/data/repositories/` ne contient que `auth_repository_impl.dart` et `gamification_repository_impl.dart`. Les interfaces `ContentRepository` et `CollectionRepository` dans `lib/domain/repositories/` n'ont **aucune implémentation** et ne sont **jamais utilisées** — elles sont mortes.

### Repository Pattern

**État : partiellement appliqué, avec un abandon récent.**

- `AuthRepositoryImpl` est complet et bien injecté.
- `GamificationRepositoryImpl` a été récemment réécrit pour utiliser `BackendApiService` (canonique).
- `CollectionRepository` et `ContentRepository` sont des interfaces sans implémentation. Le provider `CollectionNotifier` appelle directement `BackendApiService`. Le provider `DiscoveryNotifier` appelle `BackendApiService` et `TmdbDirectService` directement.

**Impact :** faible réutilisabilité, testabilité réduite (pas de mock de repository), violation du principe de dépendance. Si on veut changer la source de données (passer de l'API à Firestore offline), il faut modifier les providers, pas les repositories.

**Fichiers concernés :**
- `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\domain\repositories\collection_repository.dart`
- `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\domain\repositories\content_repository.dart`
- `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\presentation\providers\collection_provider.dart:113-124`
- `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\presentation\providers\discovery_provider.dart:78-82`

### Dependency Injection (GetIt + Injectable)

- `lib/core/di/injection.dart` initialise `get_it` via code généré (`injection.config.dart`).
- Mais la plupart des providers créent leurs dépendances à la main : `BackendApiService()`, `TokenManager()`, `GamificationEngine()`. Le DI n'est donc pas utilisé de manière cohérente.
- L'injection générée est présente mais sous-utilisée ; on ne sait pas si elle est à jour avec le code source sans régénérer `build_runner`.

### Providers / State Management

- 17 `StateNotifierProvider` identifiés.
- Plusieurs providers mélangent logique métier et état UI (`DiscoveryNotifier` parse les réponses JSON, `CollectionNotifier` gère cache Hive, déduplication, stats, synchronisation temps réel).
- Pas de `AsyncValue` ni de `FutureProvider` pour les opérations asynchrones simples ; tout passe par `StateNotifier`, ce qui alourdit le code.

### Services

- `BackendApiService` est un wrapper direct autour de Dio pour chaque endpoint. Pas de séparation Request/Response DTOs, pas de Retrofit ici (contrairement à `TmdbApiService`).
- `GamificationEngine` (côté Flutter) existe encore alors que la logique est maintenant server-authoritative. Risque de double source de vérité.
- `TmdbDirectService` permet un fallback direct vers TMDB depuis Flutter. Cela viole l'architecture "toutes les APIs passent par le backend" et expose potentiellement la clé API dans le bundle (selon `.env`).

### Découpage UI / Domain / Data

Globalement respecté, mais les écrans les plus gros violent la règle en mélangeant UI, logique métier et modèles dans un seul fichier.

### Architecture globale

**Note : 6 / 10**

Les fondations sont saines, mais le projet souffre d'une **dérive architecturale** : les providers ont absorbé le rôle des repositories, le DI est sous-utilisé, et la cohérence entre `lib/features/` et `lib/presentation/` est mauvaise.

---

## 2. Audit du Code

### Métriques globales

- **102 fichiers Dart** dans `lib/`.
- **Fichiers les plus volumineux :**
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\features\gamification\presentation\screens\gamification_screen.dart` : 1 965 lignes / 61,4 KB
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\features\media\presentation\screens\media_details_screen.dart` : 51,5 KB
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\features\collection\presentation\screens\collection_screen.dart` : 27,6 KB
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\features\discovery\presentation\screens\details_screen.dart` : 27,6 KB
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\features\discovery\presentation\screens\search_screen.dart` : 26,4 KB
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\features\discovery\presentation\screens\home_screen.dart` : 24,2 KB

### Problèmes de lisibilité et maintenabilité

1. **Widgets monolithiques** : `gamification_screen.dart` contient tout un écran complexe (header, onglets, graphiques, badges, streaks, objectifs, animations) dans un seul fichier. Impossible à relire, tester ou faire réviser efficacement.
2. **Méthodes privées gigantesques** : `_buildTabContent` et classes internes imbriquées dans `gamification_screen.dart` génèrent un arbre de build profond et difficile à suivre.
3. **Logique métier dans les widgets** : `ProgressionInsights.from(...)` est appelée directement dans `build()`. Le calcul de statistiques devrait être dans un provider/usecase.
4. **Duplication de patterns visuels** : `AppColors.background` est répété dans presque chaque `Scaffold`. Un `CollectStoryScaffold` réutilisable est absent.
5. **Imports relatifs incohérents** : mélange d'imports `package:collect_story/...` et `../../../...`. L'analyseur remonte `directives_ordering` dans `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\main.dart:6-9`.

### Qualité du code Dart

- `flutter analyze --no-fatal-infos --no-fatal-warnings` : **0 erreur, 0 warning fatal, 60 infos**.
- Les 60 infos sont principalement `require_trailing_commas`, `prefer_const_constructors`, `avoid_redundant_argument_values`, `cascade_invocations`, `use_decorated_box`, `unnecessary_lambdas` — du bruit de style, pas des bugs.
- Règles lint strictes activées (`strict-casts`, `strict-raw-types`, `type_annotate_public_apis`, etc.) : c'est excellent.
- Pas de `print()` direct dans `lib/` (sauf dans `dio_client.dart` derrière `kDebugMode`, ce qui est acceptable mais perfectible).
- Pas de `TODO`/`FIXME`/`HACK` trouvés.

### Null safety et exceptions

- Null safety globalement respectée.
- `catch (_)` fréquent dans les providers (`collection_provider.dart:147`, `:160`, `:234`), ce qui masque les erreurs. En production, cela rend le débogage très difficile.
- `auth_repository_impl.dart` gère correctement les `FirebaseAuthException` mais certains `catch (e, st)` affichent des messages génériques à l'utilisateur.

### Code dupliqué

- Glassmorphisme, cartes, shimmer réimplémentés dans plusieurs écrans.
- Gestion des images TMDB dupliquée entre `TmdbImage` utilitaire et les appels directs.
- Deux providers gamification : `lib/presentation/providers/gamification_provider.dart` et `lib/features/gamification/...` (le second semble absent, le premier est utilisé).

### Fichiers morts / inutilisés

- `lib/domain/repositories/collection_repository.dart`
- `lib/domain/repositories/content_repository.dart`
- `lib/data/services/gamification_engine.dart` — obsolète depuis la migration server-authoritative.
- `lib/core/widgets/branding_examples.dart` — probablement un fichier d'exemples laissé dans le codebase.

**Note : 5,5 / 10**

Le code compile, les règles lint sont respectées, mais la taille des widgets, l'absence de repositories et le mélange UI/logique créent une dette technique importante.

---

## 3. Audit Firebase

### Firestore

**Schéma :** unifié entre Flutter, backend et règles (travail récent).

Collections canoniques :
- `users/{uid}` — profil + stats + gamification
- `users/{uid}/quizzes/{quizId}` — résultats de quiz
- `collections/{id}` — collection publique/utilisateur (top-level)
- `viewingHistory/{entryId}` — historique de visionnage
- `contentCache/{id}` — cache serveur (lecture authentifiée, écriture refusée)
- `badges/{id}`, `leaderboards/{id}`, `quizzes/{id}` — données serveur

**Problèmes :**
- Le nom de base de données est `default` (sans parenthèses), mais `firebase.json` ne spécifie pas de `database`, donc Firebase CLI tente de cibler `(default)`.
- Le déploiement des règles est **bloqué** par un `403` de l'API Firestore : facturation non activée et/ou API Cloud Billing désactivée dans le projet `collect-story` (numéro 250259838748).

**Fichiers concernés :**
- `@c:\Users\Wensly Ferdinand\Documents\collect-story\firestore.rules`
- `@c:\Users\Wensly Ferdinand\Documents\collect-story\firebase.json`
- `@c:\Users\Wensly Ferdinand\Documents\collect-story\firestore.indexes.json`

### Authentication

- Firebase Auth + Google Sign-In + Email/Password.
- Backend accepte aussi les JWT internes.
- Le token est échangé côté backend contre un JWT interne avec refresh token.
- Revocation des refresh tokens en mémoire (fallback) ou Redis (production).

**Risque :** le refresh-token revocation est correctement conçu, mais le fallback mémoire ne fonctionne que sur un seul worker. En production multi-worker il faut Redis.

### Firestore Rules

Règles actuelles (`firestore.rules`) :
- Lecture/écriture du doc utilisateur réservée à l'owner.
- `collections`, `viewingHistory` : lecture owner, création avec `userId` correct, update/delete owner.
- `contentCache`, `badges`, `leaderboards`, `quizzes` : lecture authentifiée, écriture refusée (server-only via Admin SDK).
- `userStats`/`streaks` legacy conservées en lecture seule.

**Évaluation : 8 / 10.** Règles globalement sécurisées, pas de permissions trop larges, pas de chemins legacy actifs. Point à améliorer : ajouter une validation de structure minimale (`request.resource.data.keys()`) pour éviter l'écriture de champs inattendus.

### Firestore Indexes

Indexes définis dans `firestore.indexes.json` :
- `collections` : `userId ASC, addedAt DESC`
- `viewingHistory` : `userId ASC, viewedAt DESC`
- `viewingHistory` : `userId ASC, contentId ASC, contentType ASC, viewedAt DESC`

**Manque :** aucun index composite pour les recherches/filtres côté Flutter (par type, par tag mémoire, par favori).

### Cloud Functions / Cloud Run

- Pas de Cloud Functions déployées dans le projet.
- Le backend FastAPI est conçu pour être hébergé sur Cloud Run (Dockerfile présent).
- Pas de `firebase.json` `functions` ni de `functions/` directory.

### Emulator

- Pas de configuration d'émulateur Firebase (`firebase emulators:start` non configuré).
- Pas de tests de sécurité des règles Firestore.

**Note Firebase : 6 / 10**

Le schéma et les règles sont bons, mais la base de données est dans un état instable (facturation bloquée), `firebase.json` est incomplet, et il n'y a pas d'émulateur.

---

## 4. Audit TMDb & APIs Externes

### Conformité API

- Le backend utilise `TMDB_API_KEY` et `TMDB_READ_ACCESS_TOKEN` pour appeler `https://api.themoviedb.org/3`.
- Le fallback Flutter `TmdbDirectService` appelle directement TMDB si le backend est indisponible.
- L'attribution TMDB n'est pas explicitement visible dans l'audit du code lu ; elle doit figurer dans les crédits ou à côté des données.

### Watch Providers

- Endpoint backend `/api/v1/content/{id}/watch-providers` (à vérifier dans `content.py`) fournit les plateformes de streaming.
- L'application redirige vers l'URL via `url_launcher` — bon pattern.

### Cache

- Backend : cache Redis pour TMDB/AniList/recherche (durées configurées : 1h TMDB, 30 min recherche, 30 min AniList).
- Flutter : `CachedNetworkImage` pour les posters.
- **Manque :** pas de cache HTTP niveau Dio (`Cache-Control` interceptors), pas de cache des réponses API côté client au-delà de Hive pour la collection.

### Gestion du quota

- Rate limiting TMDB : pas de throttle explicite dans le code lu, mais Redis cache réduit les appels.
- Pas de gestion de quota AniList (limité à 90 requêtes/minute non respecté visiblement).

### Retry / Timeout

- `DioClient` (`lib/core/network/dio_client.dart`) implémente retry exponentiel (3 tentatives) sur erreurs 5xx et timeouts.
- Timeout de connexion/réception fixé à 30 secondes.
- **Problème :** le retry utilise `await Future.delayed(...)` dans l'intercepteur, ce qui bloque la requête. C'est acceptable mais pas optimal.

### Gestion des erreurs

- `DioClient._handleDioError` convertit les erreurs en exceptions custom (`NetworkException`, `AuthenticationException`, etc.).
- Cependant, certains codes comme `400` renvoient un message générique "Invalid request" sans transmettre le détail du backend.

### Conditions d'utilisation

- TMDB impose l'attribution. Le `README.md` mentionne les crédits, mais il faut s'assurer que chaque écran affichant des données TMDB inclut le logo TMDB ou un lien.
- Pas de vérification explicite des conditions d'utilisation d'AniList/YouTube dans le code.

**Note TMDb / APIs : 6 / 10**

Architecture fallback correcte, cache Redis solide, mais absence de gestion de quotas, d'attribution explicite et de cache API côté client.

---

## 5. Audit UX/UI

### Cohérence

- Design system avec `AppTheme.darkTheme` / `AppTheme.lightTheme`, couleurs unifiées (`AppColors.background`, `AppColors.surface`, etc.).
- Palette sombre "cinématique" cohérente.
- **Problème :** beaucoup de widgets recréent manuellement les mêmes cartes, paddings, bordures au lieu d'utiliser des composants réutilisables.

### Hiérarchie visuelle

- Écrans principaux bien structurés : `HomeScreen` utilise `CustomScrollView` avec Slivers.
- `GamificationScreen` surcharge visuellement : trop d'informations (XP, niveau, badges, streaks, graphiques, objectifs, recommandations AI) sur un seul écran.

### Accessibilité visuelle

- Manque de `Semantics` (un seul usage trouvé dans `add_to_collection_screen.dart`).
- Pas de gestion explicite du texte de grande taille (`MediaQuery.textScaler`).
- Pas de test de contraste automatique.

### Ergonomie

- Navigation shell avec bottom nav correcte (`MainShellScreen`).
- Pull-to-refresh présent sur Home, Collection, Gamification.
- **Problème :** le bouton "notifications" dans `gamification_screen.dart` est décoratif (pas de route notifications).

### Animations

- Lottie, Shimmer, flutter_animate, confetti intégrés.
- `GamificationListener` déclenche les animations de level-up.
- **Risque :** animations lourdes dans `gamification_screen.dart` peuvent impacter les performances sur appareils entrée de gamme.

### Responsive

- Pas de layouts adaptatifs pour tablette/desktop.
- L'application semble cibler uniquement le mobile portrait.
- Pas de gestion du notch / Dynamic Island au-delà du `SafeArea`.

### Mode sombre

- Thème sombre principal. Le thème clair existe (`AppTheme.lightTheme`) mais l'application semble forcer le sombre via `AppColors.background` dans tous les `Scaffold`, ce qui neutralise le `themeMode` dynamique.

### Material 3

- `useMaterial3: true` probablement activé, mais beaucoup de widgets recréent des composants personnalisés (cards, boutons) au lieu d'utiliser les composants Material 3.

### Écrans audités

| Écran | État | Commentaire |
|-------|------|-------------|
| Splash | OK | Animation Lottie, logique d'initialisation correcte. |
| Onboarding | OK | 3 pages, flag persistant. |
| Login | Partiel | Mot de passe oublié et Apple Sign-In câblés (corrections récentes). |
| Register | À vérifier | Non audité en profondeur. |
| Home | Bon | Slivers, rails, pull-to-refresh. |
| Search | Bon | Recherche avec pagination. |
| Details | Partiel | `details_screen.dart` et `media_details_screen.dart` en double. |
| Collection | Bon | Tri, filtres, favoris. |
| Gamification | Surchargé | 1 965 lignes, trop dense. |
| Profile | Bon | Paramètres câblés. |
| Settings | Bon | Sous-écrans présents. |
| Premium | Prêt | Paywall UI présent, logique d'achat absente. |

**Note UX/UI : 6,5 / 10**

L'application est visuellement cohérente et agréable, mais elle manque d'accessibilité, de responsive, de composants réutilisables et certains écrans sont surchargés.

---

## 6. Audit Performance

### Temps de démarrage

- `main.dart` effectue beaucoup d'initialisations séquentielles : env, Firebase, Firestore settings, Crashlytics, Hive, DI, SharedPreferences, permissions.
- Aucun mécanisme de splash prolongé ou de préchargement parallèle.
- `firebase_options.dart` est chargé avant `runApp`.

### Rebuilds

- `GamificationScreen` appelle `ref.watch(gamificationProvider)`, `ref.watch(collectionProvider)`, `ref.watch(authProvider)` dans `build()`.
- `ProgressionInsights.from(...)` est recalculé à chaque rebuild même si les données n'ont pas changé. Il faudrait un `select` ou un provider dérivé.
- `HomeScreen` recharge `loadHomeData()` via `initState` uniquement, mais `ref.watch(discoveryProvider)` reconstruit tout l'écran à chaque mutation.

### Mémoire

- `CachedNetworkImage` gère le cache d'images disque/mémoire.
- Pas de limite de taille du cache Hive configurée.
- `TmdbDirectService` pourrait garder des réponses en mémoire sans limite.

### Cache

- Cache Hive pour la collection.
- Cache Redis backend pour les APIs externes.
- Pas de cache HTTP client-side pour les appels API.

### Pagination / Scrolling

- Search utilise `currentPage` / `hasMorePages`.
- Collection charge **toute la collection en mémoire** (`getUserCollections()` sans pagination). Si un utilisateur a 5 000 films, l'application va planter ou être très lente.
- Home : rails horizontaux sans lazy loading de pagination (les 20 premiers éléments seulement).

### CPU

- `ProgressionInsights.from(...)` calcule heatmap, statistiques, recommandations dans `build()`.
- Pas d'isolate pour le traitement lourd.

### Réseau

- Synchronisation collection toutes les 25 secondes (`Timer.periodic(Duration(seconds: 25), ...)`). Trop fréquent et non conditionnée à l'activité utilisateur.
- Chaque synchronisation récupère toute la collection.

**Note Performance : 5 / 10**

L'application fonctionne pour un usage léger, mais elle ne résistera pas à une collection importante. Les rebuilds non optimisés et le manque de pagination sont des goulots d'étranglement sérieux.

---

## 7. Audit des Fonctionnalités

| Fonctionnalité | État | Commentaire |
|----------------|------|-------------|
| Recherche | Partiel | Backend + fallback TMDB. Pagination OK mais pas de filtres avancés. |
| Collections | Fonctionne | CRUD via backend, cache Hive, sync périodique. Pas de pagination. |
| Favoris | Fonctionne | Champ `isFavorite`, UI présente. |
| Historique de visionnage | Partiel | Provider présent, pas audité en profondeur. |
| Notes / avis | Partiel | Modèle supporte `review`, pas d'affichage public. |
| Watch Providers | Fonctionne | Redirection via URL. |
| Deep Links | Non implémenté | Aucun `go_router` redirect pour les IDs de contenu externes. |
| Authentification | Partiel | Email/Password + Google. Apple Sign-In probablement câblé. SHA-1 à vérifier côté Firebase Console. |
| Synchronisation | Partiel | Auto-sync toutes les 25s, pas de sync à la reprise d'app. |
| Notifications | Non implémenté | Écran paramètres présent, pas de service FCM. |
| Profil | Fonctionne | Lecture depuis Firestore via `authProvider`. |
| Gamification | Partiel | XP/levels via backend, badges encore en partie locaux. |
| Quiz | Partiel | Provider présent, pas audité en profondeur. |
| Premium | Non fonctionnel | UI prête, aucun SDK d'achat intégré (RevenueCat/Stripe). |
| Social | Non implémenté | Pas de partage social, pas d'amis/followers. |

**Note Fonctionnalités : 6 / 10**

Le cœur fonctionne (auth, collection, recherche, gamification), mais plusieurs fonctionnalités annoncées dans le README sont absentes (recommandations IA, social, notifications push, deep links).

---

## 8. Audit des Tests

### Flutter

- **7 tests** pour **102 fichiers Dart**.
- Tests :
  - `test/widget_test.dart` : smoke test basique.
  - `test/features/collection/collection_screen_test.dart` : 2 tests sur `CollectionState`.
  - `test/features/gamification/presentation/models/progression_insights_test.dart` : 4 tests sur `ProgressionInsights`.
- **Couverture estimée : < 5 %.**
- Pas de tests widget spécifiques, pas de tests d'intégration, pas de mocks de repositories (car pas de repositories...).

### Backend

- **27 tests** pour **48 fichiers Python**.
- Fichiers testés :
  - `test_auth.py` : tokens JWT, refresh, revocation.
  - `test_collections.py` : CRUD Firestore mocké.
  - `test_content_cache.py` : cache Redis.
  - `test_gamification.py` : formule XP, levels.
- **Couverture : ~15-20 %.**
- Pas de tests d'intégration des endpoints FastAPI (`TestClient`).
- Pas de tests des règles Firestore.
- Pas de tests du rate limiting.

### Qualité des tests existants

- Les tests backend utilisent `unittest.mock` et sont bien écrits.
- Les tests Flutter sont simples mais corrects.
- **Problème majeur :** ils ne couvrent aucun des bugs réels (overflow, données mortes, navigation).

**Note Tests : 3 / 10**

La couverture est beaucoup trop faible pour un projet prétendant à la production. C'est le point le plus critique après la scalabilité.

---

## 9. Audit DevOps

### CI/CD (`.github/workflows/ci.yml`)

**Points positifs :**
- Jobs séparés Flutter / Backend / Security.
- `concurrency` pour annuler les runs redondants.
- Cache Flutter et pip.
- Gitleaks pour la détection de secrets.

**Points critiques :**
- `flutter test ... || true`, `pytest -q || true`, `flake8 ... || true`, `mypy ... || true` : **les échecs ne bloquent pas la CI**. Cela rend la CI inutile comme garde-fou.
- Pas de build Android/iOS/web.
- Pas de CD (déploiement Firebase / Cloud Run).
- L'application Flutter CI utilise `.env.example` ; si des valeurs sont manquantes, le build peut échouer silencieusement.

### Docker

- `backend/Dockerfile` et `backend/docker-compose.yml` présents.
- Dockerfile simple basé sur Python 3.11.
- Pas de multi-stage build, image potentiellement lourde.

### Firebase Deploy

- `backend/scripts/deploy_firestore_rules.py` tente de déployer les règles via REST.
- Pas de GitHub Action de déploiement automatisé.
- Le déploiage manuel est actuellement bloqué par la facturation.

### Versioning

- `pubspec.yaml` version `1.0.0+1`.
- `backend/.env` `APP_VERSION=1.0.0`.
- Pas de CHANGELOG, pas de tags Git visibles dans l'audit.

### Branches

- `.github/workflows/ci.yml` cible `main`, `master`, `develop`. Pas de politique de branches définie.

### Release

- Pas de pipeline de release (pas de build AAB/APK, pas de TestFlight, pas de Play Console).
- Pas de code signing configuré dans la CI.

**Note DevOps : 4 / 10**

La CI existe mais ne bloque pas les erreurs. Il manque build, CD, release management et une GitOps mature.

---

## 10. Audit Sécurité

### Secrets

- `.env` (root) et `backend/.env` sont dans `.gitignore`.
- `.env.example` ne contient que des placeholders.
- Pas de clé hardcodée trouvée dans le code source.
- `generate_secrets.py` permet de générer des clés internes.

**Risque :** `.env` local contient de vraies clés (TMDB, Firebase, etc.). Une fuite accidentelle du fichier local compromettrait le projet. Pas de détection dans la CI si le développeur oublie `.env` dans un commit.

### API Keys

- `INTERNAL_API_KEY` est vérifié côté backend via comparaison en temps constant (`secrets.compare_digest`).
- `EnvConfig.fastApiApiKey` lit `FASTAPI_API_KEY` ou fallback sur `INTERNAL_API_KEY`.
- **Problème historique résolu :** les clés étaient alignées lors de la dernière session.

### Stockage local

- `TokenManager` utilise `flutter_secure_storage` pour les tokens JWT (évolution récente). C'est correct.
- Hive stocke les items de collection localement. Si le device est rooté, les données ne sont pas chiffrées par défaut.

### Communications

- Dio envoie `Authorization: Bearer <jwt>`.
- Le backend force HTTPS en prod via `Strict-Transport-Security`.
- CORS configuré via `settings.cors_origins`.
- Trusted Host middleware activé en production.

### Validation des requêtes

- Backend utilise Pydantic pour valider les corps de requête.
- Pas de validation de taille maximale des champs texte dans les modèles Pydantic (hormis `AwardXpRequest.source max_length=64`).
- `CollectionItemCreate` accepte `content_id`, `content_type` sans restriction de format — risque d'injection de contenu.

### Firestore Rules

- Règles restrictives. Pas de permissions trop larges.
- **Amélioration possible :** valider `request.resource.data.contentType` dans les règles de `collections`.

### Auth backend

- JWT signé avec `settings.JWT_SECRET`.
- Refresh tokens avec JTI et revocation.
- Double vérification Firebase + JWT dans `get_current_user`.

**Note Sécurité : 7,5 / 10**

Globalement solide. Les points faibles principaux sont le stockage Hive non chiffré, l'absence de validation stricte des inputs backend, et le risque opérationnel de fuite du `.env` local.

---

## 11. Audit Accessibilité

### Constat

- **Un seul usage de `Semantics`** dans tout `lib/` (`add_to_collection_screen.dart`).
- Aucun `Semantics` sur les boutons, images, rails, cartes.
- Aucun `label` sur les `TextField` (uniquement `hintText` possiblement).
- Pas de gestion du `textScaler`.
- Pas de test avec TalkBack/VoiceOver.

### Impact

- Un utilisateur malvoyant ne peut pas naviguer dans l'application.
- Non conforme aux critères d'accessibilité d'Apple (VoiceOver) et Google (TalkBack) pour les stores.
- Risque de rejet ou de mauvaise note d'accessibilité sur le Play Store.

### Recommandations

1. Envelopper chaque bouton/iconbutton avec `Semantics(label: ..., button: true)`.
2. Ajouter `semanticLabel` sur toutes les images décoratives/informatives.
3. Utiliser `MergeSemantics` pour regrouper les cartes.
4. Tester avec le lecteur d'écran natif.
5. Respecter `MediaQuery.textScalerOf(context)` pour éviter les troncatures.

**Note Accessibilité : 2 / 10**

L'accessibilité est quasiment inexistante. C'est un point bloquant pour une application professionnelle.

---

## 12. Audit Monétisation

### État actuel

- `PremiumFeatures` enum défini (probablement dans `lib/features/premium/domain/premium_features.dart`).
- `PremiumPaywallScreen` et `PremiumScreen` UI prêtes.
- `isPremiumProvider` et `premiumStatusProvider` lisent `UserEntity.isPremium` et `premiumExpiryDate`.
- **Aucun SDK d'achat intégré** : ni RevenueCat, ni `in_app_purchase`, ni Stripe SDK.
- Endpoint backend `billing.py` référencé dans un commentaire mais probablement vide ou inexistant.

### Préparation future

L'architecture est prête pour ajouter la monétisation plus tard :
- `UserEntity` supporte `isPremium`, `premiumExpiryDate`.
- Les limites freemium sont définies (`freeCollectionLimit = 50`, `freeStatsHistory = 30`).
- Les feature gates peuvent utiliser `canAccess(ref, feature)`.

**Note Monétisation : 5 / 10**

La fondation existe, mais le code d'achat réel est absent. Pour atteindre un niveau professionnel, il faudrait intégrer RevenueCat ou `in_app_purchase` avec backend webhooks.

---

## 13. Audit Scalabilité

### Hypothèses de charge

| Utilisateurs | État estimé | Raisons |
|--------------|-------------|---------|
| 100 | OK | Fonctionne. Coût négligeable. |
| 1 000 | OK | Redis/Firestore tiennent. Sync toutes les 25s acceptable si faible. |
| 10 000 | Tension | Chargement de collection non paginé + sync 25s = lectures Firestore excessives. |
| 100 000 | Problème | Firestore facturé par lecture ; collection entière rechargée fréquemment. |
| 1 000 000 | Bloquant | Pas de pagination, pas de cache CDN, pas de sharding. |

### Goulots d'étranglement

1. **Collection complète en mémoire** : `getUserCollections()` sans `limit`, `startAfter`, ou `page`.
2. **Sync périodique brute** : 25 secondes quelle que soit l'activité.
3. **Absence de cache côté client** pour les réponses API (hors Hive collection).
4. **Backend sans pagination** pour certaines routes (collections, viewingHistory).
5. **Redis obligatoire** pour rate limiting et revocation multi-worker, sinon état perdu.
6. **Firestore `default` database unique** : pas de régionalisation, pas de base secondaire.

### Scalabilité Firestore

- Règles avec `resource.data.userId == getUserId()` forcent la lecture du document. Pas d'indexation de sécurité problématique.
- Les indexes existants couvrent les requêtes principales.

**Note Scalabilité : 4 / 10**

Le backend est mieux positionné que le client grâce à Redis, mais le manque de pagination côté Flutter et côté backend limite gravement la montée en charge.

---

## 14. Audit Qualité Globale – Notes

| Domaine | Note /10 | Poids | Poidsé |
|---------|----------|-------|--------|
| Architecture | 6,0 | ×2 | 12,0 |
| Code | 5,5 | ×2 | 11,0 |
| UI | 6,5 | ×1,5 | 9,75 |
| UX | 6,0 | ×1,5 | 9,0 |
| Performance | 5,0 | ×2 | 10,0 |
| Sécurité | 7,5 | ×2 | 15,0 |
| Firebase | 6,0 | ×1,5 | 9,0 |
| TMDb / APIs | 6,0 | ×1 | 6,0 |
| Scalabilité | 4,0 | ×2 | 8,0 |
| Maintenabilité | 5,0 | ×2 | 10,0 |
| Tests | 3,0 | ×2 | 6,0 |
| Documentation | 5,0 | ×1 | 5,0 |
| Conformité | 5,0 | ×1 | 5,0 |
| **Total** | | **20** | **116,75** |

**Note globale : 116,75 / 200 → 58,4 / 100**

Après ajustement subjectif (pénalité pour tests et accessibilité, bonus pour la sécurité et l'architecture globale) :

**Note globale finale : 52 / 100**

Interprétation :
- **< 50 : prototype**
- **50-70 : MVP fonctionnel mais non production-ready**
- **70-85 : production-ready avec des réserves**
- **> 85 : niveau professionnel**

Collect Story se situe dans la tranche **MVP fonctionnel mais non production-ready**.

---

## 15. Feuille de Route Priorisée

### Priorité critique (bloquant production)

| # | Tâche | Difficulté | Impact | Temps estimé | Fichiers concernés |
|---|-------|------------|--------|----------------|--------------------|
| 1 | Résoudre la facturation Firestore et déployer les règles | 2 | 5 | 2h | Console Google Cloud, `firebase.json`, `firestore.rules` |
| 2 | Ajouter la pagination côté backend et Flutter pour les collections | 4 | 5 | 1j | `backend/app/api/v1/endpoints/collections.py`, `collection_provider.dart`, `collection_screen.dart` |
| 3 | Refactoriser `gamification_screen.dart` en widgets réutilisables | 4 | 4 | 1,5j | `gamification_screen.dart` |
| 4 | Implémenter les Repository Pattern pour Collection & Content | 4 | 4 | 1j | `domain/repositories/`, `data/repositories/`, providers |
| 5 | Corriger la CI pour faire échouer sur erreur | 2 | 5 | 30min | `.github/workflows/ci.yml` |
| 6 | Ajouter une suite de tests Flutter et backend significative | 4 | 5 | 3-5j | `test/`, `backend/tests/` |

### Priorité élevée

| # | Tâche | Difficulté | Impact | Temps estimé | Fichiers concernés |
|---|-------|------------|--------|----------------|--------------------|
| 7 | Refactoriser `media_details_screen.dart` et supprimer `details_screen.dart` en double | 3 | 4 | 1j | `media_details_screen.dart`, `details_screen.dart`, `app_router.dart` |
| 8 | Optimiser les rebuilds avec `select` / providers dérivés | 3 | 4 | 1j | `gamification_screen.dart`, `home_screen.dart`, `collection_screen.dart` |
| 9 | Remplacer le sync 25s par une sync à la reprise + événements | 3 | 4 | 1j | `collection_provider.dart` |
| 10 | Ajouter des tests d'intégration backend avec `TestClient` | 3 | 4 | 1j | `backend/tests/test_integration_*.py` |
| 11 | Ajouter des tests widget Flutter critiques | 4 | 4 | 2j | `test/features/*` |
| 12 | Ajouter `Semantics` sur tous les éléments interactifs | 3 | 5 | 1,5j | Tous les écrans |

### Priorité moyenne

| # | Tâche | Difficulté | Impact | Temps estimé | Fichiers concernés |
|---|-------|------------|--------|----------------|--------------------|
| 13 | Supprimer `lib/data/services/gamification_engine.dart` et `branding_examples.dart` | 1 | 2 | 30min | Fichiers morts |
| 14 | Ajouter un cache HTTP client-side (Dio cache) | 3 | 3 | 1j | `dio_client.dart` |
| 15 | Implémenter deep links | 3 | 3 | 1j | `app_router.dart`, AndroidManifest, iOS associated domains |
| 16 | Ajouter FCM pour les notifications | 4 | 3 | 2j | `notifications_settings_screen.dart`, backend FCM |
| 17 | Docker multi-stage + GitHub Action build Android/iOS | 3 | 3 | 1,5j | `Dockerfile`, `.github/workflows/` |
| 18 | Ajouter un thème clair cohérent | 3 | 2 | 1j | `app_theme.dart`, tous les `Scaffold` |

### Priorité faible

| # | Tâche | Difficulté | Impact | Temps estimé | Fichiers concernés |
|---|-------|------------|--------|----------------|--------------------|
| 19 | Intégrer RevenueCat / `in_app_purchase` | 4 | 2 | 2j | `premium_provider.dart`, `premium_paywall_screen.dart`, backend webhooks |
| 20 | Ajouter des layouts tablette/desktop | 5 | 2 | 3j | Écrans principaux |
| 21 | Réaliser un audit de contraste et adapter les couleurs | 2 | 2 | 1j | `app_theme.dart` |
| 22 | Ajouter un CHANGELOG et semver | 1 | 1 | 30min | `CHANGELOG.md`, `pubspec.yaml` |

---

## 16. Rapport Final – Réponses aux Questions

### 1. Collect Story est-elle prête pour une mise en production ?

**Non.** L'application est un MVP solide mais pas une application prête pour la production de masse. Les blocages sont :
- La base de données Firestore n'est pas déployable en l'état (facturation).
- L'absence de pagination rend l'application non scalable.
- La couverture de tests est insuffisante (< 5 %).
- L'accessibilité est quasiment absente.
- La CI ne bloque pas les erreurs.

Pour un lancement en beta fermée (100-500 utilisateurs) avec un suivi manuel, c'est utilisable. Pour un lancement public, il faut traiter les priorités critiques.

### 2. Quels sont les risques actuels ?

**Risques techniques :**
- Plantage / lenteur avec des collections > 1 000 items (pas de pagination).
- Facturation Firestore incontrôlable si la sync 25s reste active à grande échelle.
- Perte de cohérence gamification si Flutter continue d'utiliser `gamification_engine.dart` en parallèle du backend.
- Refresh-token revocation qui ne fonctionne pas multi-worker sans Redis.

**Risques sécurité :**
- Fuite possible du `.env` local contenant les vraies clés.
- Pas de validation stricte des `content_id`/`content_type` côté backend.

**Risques conformité / store :**
- Rejet possible pour accessibilité (TalkBack/VoiceOver non supporté).
- Absence de "Supprimer mon compte" (Apple Guideline 5.1.1(v)) — à vérifier, non vu dans `settings_screen.dart` lors de l'audit partiel.
- Attribution TMDB non visible dans l'UI.

**Risques métier :**
- Premium non fonctionnel : pas de revenus possibles.
- Pas de deep links : viralité limitée.
- Pas de notifications : rétention faible.

### 3. Quelles sont les 20 améliorations les plus importantes ?

Les 20 premières sont exactement celles listées dans la feuille de route (section 15), de la priorité critique à la priorité moyenne. En résumé :
1. Facturation + déploiement Firestore.
2. Pagination backend + Flutter.
3. Refactor `gamification_screen.dart`.
4. Repository Pattern Collection/Content.
5. CI qui bloque sur erreur.
6. Suite de tests complète.
7. Refactor `media_details_screen.dart`.
8. Optimisation des rebuilds.
9. Remplacer sync 25s par sync événementielle.
10. Tests d'intégration backend.
11. Tests widget Flutter.
12. Accessibilité (Semantics).
13. Nettoyage fichiers morts.
14. Cache HTTP client.
15. Deep links.
16. Notifications FCM.
17. Docker multi-stage + CI build mobile.
18. Thème clair.
19. Monétisation (RevenueCat).
20. Responsive tablette.

### 4. Quelle est la dette technique restante ?

La dette technique se situe principalement dans :
- **Widgets monolithiques** : `gamification_screen.dart`, `media_details_screen.dart` (~3 000 lignes à refactoriser).
- **Abandon du Repository Pattern** : Collection/Content passent par des providers qui appellent directement Dio.
- **Providers legacy dans `lib/presentation/`** coexistants avec `lib/features/`.
- **Gamification duale** : logique locale `gamification_engine.dart` vs server-authoritative backend.
- **Tests manquants** : couverture à < 5 %.
- **CI inopérante** : `|| true` partout.

Estimation de la dette technique : **3 à 5 semaines de refactoring concentré** pour stabiliser, **8 à 12 semaines** pour atteindre un niveau professionnel complet.

### 5. Quelle note globale (/100) mérite aujourd'hui Collect Story ?

**52 / 100.**

L'application a des bases solides (architecture, sécurité, UI cohérente) mais est pénalisée par :
- Tests (3/10)
- Accessibilité (2/10)
- Scalabilité (4/10)
- Performance (5/10)
- DevOps (4/10)

### 6. Quelles actions permettraient de porter l'application à un niveau comparable aux meilleures applications professionnelles de son segment ?

**Court terme (1-2 mois) :**
1. Stabiliser Firebase (facturation + déploiement).
2. Pagination + tests + CI qui bloque.
3. Refactor des widgets monolithiques.
4. Accessibilité de base (Semantics, text scaling).

**Moyen terme (2-4 mois) :**
5. Repository Pattern complet.
6. Offline-first pour la collection (Hive + sync optimiste).
7. Tests d'intégration end-to-end.
8. Deep links + notifications FCM.
9. Monétisation (RevenueCat + webhooks).
10. CI/CD complète : build, sign, deploy sur Play Store / App Store.

**Long terme (4-6 mois) :**
11. Recommandations IA personnalisées.
12. Fonctionnalités sociales (partage, amis, classements).
13. Application web/desktop (responsive).
14. Internationalisation complète (i18n).
15. Analytics et A/B testing intégrés.

---

## Conclusion

Collect Story est un projet prometteur avec une base technique honorable. Pour passer d'un MVP fonctionnel à une application professionnelle, le travail doit se concentrer sur **quatre leviers** :

1. **Qualité** : tests, CI bloquante, accessibilité.
2. **Scalabilité** : pagination, sync optimisée, cache.
3. **Architecture** : Repository Pattern, widgets découpés, suppression de la logique métier dans l'UI.
4. **Produit** : notifications, deep links, monétisation, social.

L'investissement recommandé avant une production publique est de **2 à 3 mois de travail concentré** sur les priorités critiques et élevées listées ci-dessus.

