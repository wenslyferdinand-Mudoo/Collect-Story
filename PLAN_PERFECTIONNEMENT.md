# Plan de Perfectionnement – Collect Story

**Date de création :** 2026-07-08
**Référence :** `@c:\Users\Wensly Ferdinand\Documents\collect-story\AUDIT_COMPLET_2026_07_08.md`
**Principe directeur :** Aucune nouvelle fonctionnalité ne sera développée tant que les fondations (Firestore, architecture, performance, tests) ne sont pas consolidées.

---

## Vue d'ensemble des phases

| Phase | Nom | Priorité | Statut |
|-------|-----|----------|--------|
| 1 | Résoudre Firestore / Billing | 🔴 Critique | ✅ Terminée (2026-07-08) |
| 2 | Repository Pattern complet | 🔴 Critique | ✅ Terminée (2026-07-08) |
| 3 | Pagination & performance | 🔴 Critique | ✅ Terminée (2026-07-08) |
| 4 | Refactor des gros widgets | 🔴 Critique | ✅ Terminée (2026-07-13) |
| 5 | Suite de tests | 🔴 Critique | 🟡 En cours (unitaires data/ faits 2026-08-15) |
| 6 | CI/CD bloquante | 🟠 Élevée | ⬜ À faire |
| 7 | Accessibilité | 🟠 Élevée | ⬜ À faire |
| 8 | Nouvelles fonctionnalités (FCM, monétisation...) | 🟢 Après fondations | ⬜ Bloqué |

---

## Phase 1 — 🔴 Résoudre Firestore / Billing

**Objectif :** Avoir une base Firestore fonctionnelle, des règles déployées, et un backend qui lit/écrit sans erreur 403.

### Étapes

1. **Diagnostiquer l'état actuel**
   - Exécuter `backend/scripts/check_db_status.py` pour voir l'état des bases Firestore existantes.
   - Exécuter `backend/scripts/diagnose_firestore.py` pour tester lecture/écriture réelles.
   - Vérifier si l'API Cloud Billing est activée sur le projet `collect-story`.

2. **Activer la facturation si nécessaire**
   - Aller sur https://console.cloud.google.com/billing/linkedaccount?project=collect-story
   - Lier un compte de facturation (le tier gratuit Firestore reste actif, la facturation sert uniquement à débloquer les quotas/API).
   - Activer l'API "Cloud Billing API" si désactivée : https://console.cloud.google.com/apis/library/cloudbilling.googleapis.com?project=collect-story

3. **Aligner `firebase.json` sur la base réelle**
   - Vérifier si la base s'appelle `default` ou `(default)`.
   - Si nécessaire, ajouter `"database": "default"` dans la config Firestore de `firebase.json`, ou recréer une base `(default)` standard si c'est plus simple à maintenir avec Firebase CLI.

4. **Déployer les règles Firestore**
   - Utiliser `backend/scripts/deploy_firestore_rules.py` (REST API) ou `firebase deploy --only firestore:rules` une fois la facturation active.
   - Vérifier le déploiement avec `check_db_status.py`.

5. **Déployer les index Firestore**
   - `firebase deploy --only firestore:indexes` (ou équivalent REST).

6. **Valider de bout en bout**
   - Relancer `diagnose_firestore.py` : les 8 tests doivent passer.
   - Lancer l'app Flutter en debug et vérifier qu'un item peut être ajouté à la collection sans erreur `permission-denied`.

### Critères de succès
- [x] `diagnose_firestore.py` : 8/8 tests PASS
- [x] `firebase deploy --only firestore:rules,firestore:indexes` réussit sans 403
- [ ] L'app Flutter peut lire/écrire dans Firestore en conditions réelles (à valider manuellement par l'utilisateur au prochain lancement de l'app)

### Résultat du diagnostic (2026-07-08)

- La base Firestore s'appelle réellement `default` (et non `(default)`) et était déjà **READY** avec le tier gratuit actif (`freeTier: true`, `databaseEdition: ENTERPRISE`). Le SDK Admin (credentials service account, scope `cloud-platform`) pouvait déjà lire/écrire sans problème — la facturation/API n'était donc **pas** le blocage réel.
- Le vrai problème : `firebase.json` ne précisait aucun `database`, donc le CLI Firebase ciblait implicitement `(default)`, qui n'existe pas → 403/404 lors de `firebase deploy`.
- **Correctif appliqué :** `firebase.json` passé au format tableau avec `"database": "default"` explicite :
  ```json
  {
    "firestore": [
      { "database": "default", "rules": "firestore.rules", "indexes": "firestore.indexes.json" }
    ]
  }
  ```
- `firebase deploy --only firestore:rules --project collect-story` → **Deploy complete!**
- `firebase deploy --only firestore:indexes --project collect-story` → **Deploy complete!** (index déployés pour la base `default`)
- Re-exécution de `diagnose_firestore.py` après déploiement : **8/8 PASS**.

---

## Phase 2 — 🔴 Corriger l'architecture (Repository Pattern complet)

**Objectif :** Toute donnée transite par une interface `Repository` implémentée dans `data/`, jamais directement par `BackendApiService` depuis un provider.

### Étapes

1. Implémenter `CollectionRepositoryImpl` dans `lib/data/repositories/collection_repository_impl.dart` en s'appuyant sur `BackendApiService` + cache Hive.
2. Implémenter `ContentRepositoryImpl` dans `lib/data/repositories/content_repository_impl.dart` en s'appuyant sur `BackendApiService` + `TmdbDirectService` (fallback).
3. Enregistrer les repositories dans le DI (`injectable`/`get_it`) via `@LazySingleton(as: CollectionRepository)`.
4. Réécrire `CollectionNotifier` (`lib/presentation/providers/collection_provider.dart`) pour dépendre de `CollectionRepository` au lieu de `BackendApiService` directement.
5. Réécrire `DiscoveryNotifier` (`lib/presentation/providers/discovery_provider.dart`) pour dépendre de `ContentRepository`.
6. Supprimer les fichiers morts : `lib/data/services/gamification_engine.dart`, `lib/core/widgets/branding_examples.dart` (après confirmation qu'ils ne sont plus référencés).
7. Unifier les providers dupliqués entre `lib/presentation/providers/` et `lib/features/*/presentation/providers/` (choisir un seul emplacement canonique par domaine).
8. Régénérer le DI : `flutter pub run build_runner build --delete-conflicting-outputs`.

### Critères de succès
- [x] `collectionProvider`/`discoveryProvider` n'importent plus `BackendApiService`/`TmdbDirectService` directement (seulement via leur repository)
- [x] `flutter analyze` reste propre (60 infos de style pré-existantes, 0 erreur, 0 warning nouveau)
- [x] Les tests existants passent toujours (7/7)

### Travail réalisé (2026-07-08)

- **Interfaces redéfinies** (les anciennes étaient aspirationnelles et jamais implémentées/appelées nulle part dans le code — confirmé par recherche) :
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\domain\repositories\collection_repository.dart` : réduite à `getCollection`, `getCollectionItem`, `addToCollection(CollectionItemEntity)`, `updateItem(CollectionItemEntity)`, `removeFromCollection(id)` — reflète l'usage réel de `CollectionNotifier`.
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\domain\repositories\content_repository.dart` : réduite à `getTrending`, `getPopular`, `getTopRated`, `search`, `unifiedSearch` — reflète l'usage réel de `DiscoveryNotifier`.
- **Implémentations créées :**
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\data\repositories\collection_repository_impl.dart` — encapsule `BackendApiService` pour les collections, retourne `Either<Failure, T>`.
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\data\repositories\content_repository_impl.dart` — encapsule `BackendApiService` + `TmdbDirectService` (fallback), reprend la logique de parsing JSON→`ContentEntity` qui vivait auparavant dans `DiscoveryNotifier`.
- **Providers mis à jour :**
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\presentation\providers\collection_provider.dart` : `CollectionNotifier` dépend maintenant de `CollectionRepository` (nouveau `collectionRepositoryProvider`). Gestion `Either.fold` pour les succès/échecs, fallback optimiste conservé (comportement identique à avant pour l'utilisateur).
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\presentation\providers\discovery_provider.dart` : `DiscoveryNotifier` dépend maintenant de `ContentRepository` (nouveau `contentRepositoryProvider`). Le parsing JSON et la logique de fallback TMDB ont été déplacés dans `ContentRepositoryImpl`, le notifier ne fait plus que transformer `Either` en `DiscoveryState`.
- **Compatibilité :** signatures publiques des notifiers (`loadCollection`, `addToCollection`, `removeFromCollection`, `toggleFavorite`, `toggleWatchlist`, `updateItem`, `loadHomeData`, `search`, `unifiedSearch`, etc.) **inchangées** — aucun écran consommateur n'a dû être modifié.
- **Hors scope (noté pour une itération future) :** `content_details_provider.dart`, `media_details_provider.dart`, `viewing_history_provider.dart`, `lifetime_stats_provider.dart`, `personal_insights_provider.dart` et `gamification_provider.dart` instancient encore `BackendApiService()` directement. Ces domaines n'étaient pas dans le périmètre demandé (Collection & Content) et pourront être migrés vers des repositories dédiés lors d'une phase ultérieure si besoin.
- Validation : `flutter analyze` (0 erreur/warning nouveau) + `flutter test` (7/7 PASS).

---

## Phase 3 — 🔴 Pagination & optimisation des performances

**Objectif :** L'application doit rester fluide avec des collections de plusieurs milliers d'items.

### Étapes

1. **Backend — pagination des collections**
   - Modifier `backend/app/api/v1/endpoints/collections.py` : ajouter `page`, `page_size` (ou `cursor`/`limit`) à `GET /api/v1/collections/`.
   - Adapter `get_user_collections` dans le service Firestore pour utiliser `.limit()` / `.start_after()`.

2. **Flutter — pagination de la collection**
   - Adapter `CollectionRepository`/`CollectionNotifier` pour charger par pages (infinite scroll) plutôt que tout charger en mémoire.
   - Adapter `collection_screen.dart` pour déclencher le chargement de la page suivante en fin de liste.

3. **Réduire la fréquence de synchronisation**
   - Remplacer `Timer.periodic(Duration(seconds: 25))` dans `collection_provider.dart` par une synchronisation :
     - au retour au premier plan de l'app (`AppLifecycleState.resumed`),
     - après une mutation locale,
     - à une fréquence plus raisonnable (ex. 2-5 minutes) si un polling reste nécessaire.

4. **Optimiser les rebuilds**
   - Utiliser `ref.watch(provider.select(...))` dans `gamification_screen.dart`, `home_screen.dart`, `collection_screen.dart` pour éviter les rebuilds inutiles.
   - Mémoriser `ProgressionInsights.from(...)` via un provider dérivé (`Provider.family` ou `Provider` avec cache) au lieu de le recalculer à chaque `build()`.

5. **Cache HTTP client-side**
   - Évaluer l'ajout d'un intercepteur de cache Dio (`dio_cache_interceptor`) pour les endpoints de contenu (TMDB/AniList) peu volatils.

### Critères de succès
- [x] Chargement de la collection paginé côté backend (curseur) et Flutter
- [x] Synchronisation non bloquante et moins fréquente (25s → événementiel + fallback 5 min)
- [x] Rebuilds réduits pour l'écran de gamification (calcul mémoïsé via provider dérivé)

### Travail réalisé (2026-07-08)

- **Bug corrigé (silencieux avant cette phase) :** `FirestoreService.get_user_collections(limit=50)` tronquait silencieusement toute collection au-delà de 50 items — utilisé aussi bien pour l'affichage que pour la détection de doublons (`add_to_collection`) et les statistiques (`/collections/stats`). Un utilisateur avec >50 items pouvait donc avoir des doublons non détectés et des stats fausses.
- **Backend** (`@c:\Users\Wensly Ferdinand\Documents\collect-story\backend\app\core\firebase.py`) :
  - `get_user_collections_page(user_id, limit, cursor)` — pagination par curseur, triée par `addedAt DESC` (utilise l'index composite déjà déployé), retourne `(items, next_cursor, has_more)`.
  - `get_all_user_collections(user_id, hard_cap=5000)` — parcourt toutes les pages pour les usages internes qui ont besoin de l'ensemble complet (dédoublonnage, stats), bornée par un `hard_cap` de sécurité.
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\backend\app\api\v1\endpoints\collections.py` : `GET /api/v1/collections` accepte `limit`/`cursor` et renvoie `{collections, next_cursor, has_more}` ; la détection de doublons et `/collections/stats` utilisent désormais `get_all_user_collections`.
  - Tests mis à jour/ajoutés dans `@c:\Users\Wensly Ferdinand\Documents\collect-story\backend\tests\test_collections.py` (pagination, `has_more`, agrégation multi-pages). **29/29 tests backend PASS.**
- **Flutter — données :**
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\data\datasources\remote\backend_api_service.dart` : `getUserCollections({limit, cursor})`.
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\domain\repositories\collection_repository.dart` : nouvelle classe `CollectionPage` + méthode `getPage({cursor, limit})` ; `getCollection({hardCap})` reconstruit la liste complète en bouclant sur les pages (borné à 2000 par défaut).
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\data\repositories\collection_repository_impl.dart` : implémentation de `getPage`/`getCollection` avec gestion des échecs partiels (si une page échoue en cours de route, on garde ce qui a déjà été récupéré plutôt que de tout perdre).
- **Flutter — synchronisation** (`@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\presentation\providers\collection_provider.dart`) :
  - Suppression du `Timer.periodic(Duration(seconds: 25))`.
  - `CollectionNotifier` implémente désormais `WidgetsBindingObserver` et resynchronise la collection quand l'app revient au premier plan (`AppLifecycleState.resumed`).
  - Un timer de secours à **5 minutes** subsiste pour les sessions longues en premier plan, au lieu de 25 secondes.
- **Flutter — rebuilds :**
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\features\gamification\presentation\models\progression_insights.dart` : ajout de `progressionInsightsProvider`, un `Provider` dérivé qui calcule `ProgressionInsights` une seule fois par changement d'état réel (Riverpod met en cache le résultat), au lieu de le recalculer à chaque `build()`.
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\features\gamification\presentation\screens\gamification_screen.dart` : `build()` utilise désormais `ref.watch(progressionInsightsProvider)` au lieu de recalculer `ProgressionInsights.from(...)` inline avec trois `ref.watch` supplémentaires.
- Validation : `flutter analyze` (61 infos de style pré-existantes, 0 erreur/warning nouveau) + `flutter test` (7/7 PASS) + `pytest` backend (29/29 PASS).
- **Non traité dans cette phase (noté pour plus tard) :** l'écran `collection_screen.dart` est un dashboard (stats + rails horizontaux limités à ~40 items) et ne comporte pas encore de grille à défilement infini consommant la pagination ; l'infrastructure de pagination est prête côté données mais son branchement à une UI de type "grille complète" reste à faire si ce besoin produit émerge (Phase 4 candidate).

---

## Phase 4 — 🔴 Refactoriser les gros widgets

**Objectif :** Aucun fichier d'écran ne dépasse ~400-500 lignes ; la logique métier ne vit plus dans `build()`.

### Étapes

1. **`gamification_screen.dart` (1 965 lignes)**
   - Extraire chaque section en widget dédié dans `lib/features/gamification/presentation/widgets/` :
     - `_IdentityHeader` → `identity_header.dart`
     - `_ProgressionTabs` → `progression_tabs.dart`
     - Onglets (overview, badges, streaks, objectifs, heatmap) → fichiers séparés
   - Déplacer le calcul de `ProgressionInsights.from(...)` dans un provider dérivé.

2. **`media_details_screen.dart` (51,5 KB) et `details_screen.dart` (27,6 KB)**
   - Clarifier pourquoi deux écrans de détails existent ; fusionner ou supprimer le doublon.
   - Extraire les sous-sections (bande-annonce, casting, watch providers, avis) en widgets séparés.

3. **`collection_screen.dart` (44,4 KB)**
   - Extraire les filtres, la grille, les cartes en widgets séparés.

4. **`search_screen.dart` (26,4 KB) et `home_screen.dart` (24,2 KB)**
   - Vérifier la taille après refactor des rails/cartes communes en composants partagés (`core/widgets/`).

5. **Composants transverses**
   - Créer un `CollectStoryScaffold` réutilisable pour éviter la répétition de `backgroundColor: AppColors.background` partout.

### Critères de succès
- [x] Aucun fichier d'écran > 500 lignes
- [x] Logique métier extraite des `build()` vers providers/usecases
- [x] `flutter analyze` toujours propre

### Travail réalisé (2026-07-13)

- **`gamification_screen.dart`** : 1 965 → **157 lignes**. Sections extraites dans `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\features\gamification\presentation\widgets\progression\` : `section_title.dart`, `glass_card.dart`, `metric_card.dart`, `identity_header.dart`, `progression_tabs.dart`, `stat_grids.dart`, `charts.dart`, `goal_cards.dart`, `badge_widgets.dart`, `activity_widgets.dart`, `tab_contents.dart` (agrège les 5 onglets : overview/statistics/goals/badges/activity), barrel `progression.dart`.
- **`collection_screen.dart`** : 44,4 KB → **301 lignes (9,6 KB)**. Sections extraites dans `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\features\collection\presentation\widgets\` : `collection_shared.dart` (cartes/sliver titles partagés), `collection_header.dart`, `collection_category_filter.dart`, `collection_stats.dart` (KPI grid, progress, smart collections, recent items, top genres), `collection_states.dart` (empty/error), `collection_bottom_sheets.dart` (filtres/options), barrel `collection.dart`.
- **`media_details_screen.dart`** : 51,5 KB → **125 lignes (4,9 KB)**. Toutes les sections (app bar, header, actions, synopsis, casting, bandes-annonces, recommandations, insights, expérience, timeline, quiz, historique) extraites dans un fichier unique `@c:\Users\Wensly Ferdinand\Documents\collect-story\lib\features\media\presentation\widgets\details\media_details_sections.dart` (1 448 lignes) — le screen ne conserve que l'orchestration (`ConsumerStatefulWidget`, chargement des providers, `CustomScrollView` d'assemblage).
- **`details_screen.dart` (doublon signalé à l'étape 2) :** vérifié absent du projet — aucun fichier de ce nom trouvé ; le seul écran de détails média existant est `media_details_screen.dart`. Point du plan sans objet, pas de fusion nécessaire.
- **Bugs corrigés en cours de route (régressions détectées par `flutter analyze`, introduites lors d'une extraction précédente de `collection_screen.dart`) :** `CollectionItemEntity` n'expose pas `watchedAt`/`userRating`/`watchCount` — corrigé vers les vrais champs `watchedDate`/`rating`/`rewatchCount` dans `_kpis`, `_progressCounts`, `_isAbandoned`, `_smartCollections`. Import manquant de `collection_bottom_sheets.dart` dans `collection_header.dart` (`FilterBottomSheet`/`OptionsBottomSheet` non résolus).
- **Chemins d'imports relatifs :** les nouveaux widgets vivant un niveau plus profond que les anciens écrans (`presentation/widgets/<sous-dossier>/` au lieu de `presentation/screens/`) nécessitent un `../` de plus vers `lib/core`, `lib/domain`, `lib/features/auth` — corrigé dans `media_details_sections.dart` et `badge_widgets.dart`.
- Nettoyage des imports/variables inutilisés introduits par l'extraction (`dart:math` dans `tab_contents.dart`, variable `watched` dans `collection_screen.dart`, imports de providers non utilisés dans `media_details_sections.dart`).
- Validation : `flutter analyze --no-fatal-infos` → **0 erreur, 0 nouveau warning** (78 infos de style pré-existantes, 1 warning pré-existant hors périmètre dans `lifetime_stats_provider.dart`, non modifié).
- **Non traité (hors périmètre demandé) :** étape 4 du plan (`search_screen.dart`, `home_screen.dart`) et étape 5 (`CollectStoryScaffold` réutilisable) — candidats pour une itération future si besoin.

---

## Phase 5 — 🔴 Mettre en place une véritable suite de tests

**Objectif :** Couverture significative sur la logique critique (auth, collection, gamification, endpoints backend).

### Étapes

1. **Flutter — tests unitaires**
   - Tests pour chaque `Repository` (avec mocks de `BackendApiService`).
   - Tests pour chaque `Notifier`/provider (transitions d'état, gestion d'erreur).
   - Tests pour `ProgressionInsights`, `GamificationEngine` (formules XP/niveaux).

2. **Flutter — tests widget**
   - Tests widget pour `HomeScreen`, `CollectionScreen`, `LoginScreen` (rendu, interactions basiques).
   - Golden tests pour les composants visuels clés (`PosterCard`, `BadgeCard`, `XpBar`).

3. **Backend — tests d'intégration**
   - Utiliser `TestClient` de FastAPI pour tester les endpoints `auth`, `collections`, `gamification`, `content`.
   - Mocker Firestore avec `unittest.mock` (déjà en place pour certains tests, à étendre).

4. **Backend — tests de règles Firestore**
   - Mettre en place l'émulateur Firebase (`firebase emulators:start --only firestore`) et des tests avec `@firebase/rules-unit-testing` (Node) ou tests manuels documentés si l'écosystème reste Python-only.

5. **Couverture cible**
   - Flutter : viser ≥ 40 % de couverture sur `lib/data/`, `lib/domain/`, `lib/presentation/providers/`.
   - Backend : viser ≥ 50 % de couverture sur `app/api/` et `app/services/`.

### Critères de succès
- [ ] `flutter test --coverage` ≥ 40 % sur les couches critiques
- [ ] `pytest --cov` ≥ 50 % sur `app/api` et `app/services`
- [ ] Tests d'intégration backend pour tous les endpoints principaux

### Travail réalisé (2026-08-15) — étape 1 (tests unitaires Flutter, couche data)

- **44 nouveaux tests unitaires** (suite Flutter : 7 → **51 tests, 51/51 PASS**), écrits avec des fakes manuels programmables (sous-classes de `BackendApiService`/`TmdbDirectService` avec `Dio()` inerte — aucun accès réseau, pas de codegen mockito nécessaire) :
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\test\data\repositories\collection_repository_impl_test.dart` (16 tests) : `getPage` (parsing items/next_cursor/has_more, payload vide, erreur → `ServerFailure`), `getCollection` (multi-pages, résilience aux échecs en cours de pagination, échec première page, `hardCap`), `getCollectionItem` (`NotFoundFailure` sur payload null), `addToCollection`, `updateItem` (`ServerFailure` sur réponse vide), `removeFromCollection`.
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\test\data\repositories\content_repository_impl_test.dart` (12 tests) : `getTrending` (backend OK / fallback TMDB sur échec ou liste vide / TMDB indisponible → liste vide), parsing (filtrage `person` et items sans id, mapping `tv`→`series`, extraction année depuis `first_air_date`), `search` (fallback TMDB), `unifiedSearch` (pas de fallback TMDB pour anime/manga).
  - `@c:\Users\Wensly Ferdinand\Documents\collect-story\test\data\services\gamification_engine_test.dart` (16 tests) : `onAppOpened` (badges streak_7 sur extension, aucun badge si déjà compté, null sur échec réseau), `onContentAdded` (XP 10 film / 12 anime, bonus review+memory tag cumulés = 25, `awardBaseXp: false`, badges first_watch/cinema_explorer/anime_starter/level_20, jamais d'exception propagée), `onQuizCompleted` (50 XP/bonne réponse, +100 et badge quiz_wizard si parfait, null si 0 question ou 0 bonne réponse).
- Validation : `flutter analyze --no-fatal-infos test/data` → **No issues found** ; `flutter test` → **51/51 PASS**.
- **Reste à faire pour clore la Phase 5 :** tests des notifiers (`CollectionNotifier`, `DiscoveryNotifier`), tests widget (`HomeScreen`, `CollectionScreen`, `LoginScreen`), golden tests, extension des tests backend (`pytest --cov`), mesure de couverture `flutter test --coverage`.

---

## Phase 6 — 🟠 Corriger la CI/CD pour qu'elle bloque les erreurs

### Étapes

1. Retirer tous les `|| true` dans `.github/workflows/ci.yml` :
   - `dart format --output=none --set-exit-if-changed lib test`
   - `flutter analyze --no-fatal-infos`
   - `flutter test --no-pub --coverage --reporter=expanded`
   - `flake8 app main.py ...`
   - `mypy ...`
   - `pytest -q`
2. Ajouter un job de build (Android APK/AAB debug) pour détecter les régressions de compilation.
3. Ajouter un seuil minimal de couverture (`--fail-under=XX`) une fois la Phase 5 avancée.
4. Documenter la politique de branches (`main` protégée, PR obligatoires, CI verte requise).

### Critères de succès
- [ ] Une PR avec un test qui échoue ne peut pas être mergée
- [ ] Un job de build Android existe et passe

---

## Phase 7 — 🟠 Ajouter l'accessibilité

### Étapes

1. Auditer chaque écran principal et ajouter `Semantics(label: ..., button: true)` sur tous les éléments interactifs (boutons, cartes cliquables, icônes).
2. Ajouter `semanticLabel` sur les images informatives (posters, badges).
3. Vérifier la navigation clavier (focus order) sur les formulaires (login, register, edit profile).
4. Respecter `MediaQuery.textScalerOf(context)` pour éviter les troncatures de texte.
5. Tester manuellement avec TalkBack (Android) et VoiceOver (iOS) sur les parcours critiques (auth, ajout à la collection, navigation principale).
6. Vérifier les contrastes de couleur (WCAG AA) sur `AppTheme`.

### Critères de succès
- [ ] Parcours critique (login → home → ajout collection) utilisable avec lecteur d'écran
- [ ] Contrastes validés WCAG AA sur les textes principaux

---

## Phase 8 — 🟢 Nouvelles fonctionnalités (après consolidation uniquement)

À ne démarrer qu'une fois les phases 1 à 7 terminées ou explicitement priorisées par l'utilisateur :

- Notifications push (FCM)
- Monétisation (RevenueCat / `in_app_purchase` + webhooks backend)
- Deep links
- Recommandations IA
- Fonctionnalités sociales
- Responsive tablette/desktop
- Thème clair complet

---

## Suivi

Ce fichier sera mis à jour au fur et à mesure de l'avancement (cases à cocher, statut des phases). Chaque phase terminée doit être validée par :
1. `flutter analyze` propre
2. Tests correspondants qui passent
3. Vérification manuelle rapide sur device/émulateur si pertinent
