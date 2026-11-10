# COLLECT STORY — AUDIT TECHNIQUE COMPLET

**Date de l’audit :** 10 novembre 2026  
**Dépôt :** https://github.com/wenslyferdinand-Mudoo/Collect-Story  
**Branche examinée :** main  
**Commit de référence :** 32d66a24b9e7c507702f56a7ba7c8b1db5a4a396 (10 novembre 2026)  
**Nature :** audit statique Flutter, FastAPI, Firestore, CI, historique des PR et notifications GitHub.

> **Limites de vérification.** Le dépôt a été inspecté depuis GitHub. Aucun build Flutter local, test d’intégration Firebase en environnement réel, test d’intrusion, test de charge ou test de suppression sur compte réel n’a été exécuté pendant cet audit. Les statuts CI proviennent des notifications GitHub et des jobs consultés. Les constats statiques ne remplacent pas un audit dynamique.

---

## 1. Verdict exécutif

**Maturité technique estimée : 52/100 — MVP structuré, mais intégrité des données, sécurité des règles Firestore et qualité des gates CI à renforcer avant production.**

Collect Story dispose d’une architecture plus structurée que celle d’un prototype simple : Flutter/Riverpod/GoRouter, séparation domain/data, Firebase Auth/Firestore, backend FastAPI, intégrations TMDb/AniList et fonctionnalités de collection, découverte et gamification.

Plusieurs améliorations récentes sont réelles : hydratation du profil depuis Firestore, écran Dashboard connecté aux données utilisateur, navigation des paramètres, sécurisation du proxy TMDb et ajout d’en-têtes HTTP.

Cependant, des risques importants subsistent :

1. Les règles Firestore autorisent un utilisateur à écrire l’intégralité de son document utilisateur, y compris des champs de progression et de statut premium.
2. La suppression de compte inspectée supprime le document users/{uid}, mais ne démontre pas la suppression des sous-collections et autres documents utilisateur.
3. Le rate limiting et la révocation des refresh tokens reposent sur des structures en mémoire, non partagées entre workers et perdues au redémarrage.
4. Le middleware de rate limiting fait confiance directement à X-Forwarded-For.
5. Sentry est initialisé avec send_default_pii=True.
6. Les méthodes de gamification checkAndUnlockBadges, getXpHistory et recordActivity sont des stubs qui retournent des résultats vides ou neutres.
7. La CI récente échoue sur l’analyse Flutter ; les tests Flutter sont alors ignorés. Les étapes backend flake8, mypy et pytest sont suivies de « || true », ce qui masque leurs échecs.
8. Plusieurs PR d’optimisation similaires sont ouvertes simultanément, avec des conflits de merge signalés par GitHub.

**Conclusion :** la priorité doit être la sécurité des données utilisateur, la suppression complète des comptes, la stabilisation CI et l’élimination des implémentations concurrentes. Les optimisations de boucle ne doivent pas précéder ces corrections.

---

## 2. Présentation du projet et architecture actuelle

### 2.1 Produit

Collect Story est une application de suivi et de mémoire personnelle pour films, séries, anime, manga et comics. Les objectifs déclarés comprennent :

- Découverte et recherche de contenus.
- Gestion d’une collection personnelle.
- Notes, tags mémoire, critiques et favoris.
- Historique, statistiques et tableau de bord.
- Gamification : XP, niveaux, badges et streaks.
- Informations « où regarder » et redirection vers des plateformes.
- Quiz et progression personnelle.
- À terme : recommandations IA et fonctionnalités sociales.

### 2.2 Stack observée

**Frontend**
- Flutter / Dart.
- Riverpod, hooks_riverpod et flutter_hooks.
- GoRouter.
- Dio et Retrofit.
- Firebase Auth, Firestore, Analytics et Crashlytics.
- Hive, SharedPreferences et flutter_secure_storage.
- GetIt / Injectable.

**Backend**
- FastAPI.
- Firebase Admin / Firestore.
- JWT et clé API interne.
- TMDb, AniList et YouTube.
- Sentry.
- Middleware CORS, TrustedHost, Request ID, logging, security headers et rate limiting.

### 2.3 Architecture logicielle

Le README présente une Clean Architecture avec séparation core/domain/data/presentation et des modules feature-first. Cette structure existe dans le dépôt, mais les responsabilités sont parfois réparties entre les dossiers features et presentation/providers. Les écrans de gamification et de collection consomment notamment des providers transversaux.

Le projet possède donc une architecture globalement identifiable, mais pas encore totalement uniforme dans ses frontières de modules.

---

## 3. Inventaire fonctionnel et statut

| Domaine | État constaté | Commentaire |
|---|---|---|
| Authentification Firebase | Implémentée | AuthState explicite, flux Firebase et gestion de session. |
| Hydratation du profil | Implémentée dans le code | FirestoreUserService crée/actualise users/{uid} et le provider écoute les mises à jour. |
| Dashboard | Connecté aux données utilisateur | DashboardScreen lit authProvider ; l’ancien constat de chiffres codés en dur dans l’audit d’avril n’est plus valide pour ce fichier. |
| Découverte TMDb | Implémentée | Backend et repository présents ; comportement de secours et contrats à tester. |
| Recherche multi-source | Partiellement implémentée | Backend appelle TMDb/AniList ; les erreurs de source peuvent être silencieusement ignorées. |
| Collection | Implémentée | CRUD Firestore, favoris, notes, tags et filtrage. |
| Où regarder | Présent dans le périmètre produit | Intégration à tester sur les plateformes et régions supportées. |
| Gamification | Partiellement implémentée | XP et niveau sont présents ; plusieurs méthodes du repository restent des stubs. |
| Badges | Partiel | Le repository retourne actuellement une liste vide dans checkAndUnlockBadges. |
| Historique XP | Incomplet | getXpHistory retourne une liste vide. |
| Enregistrement d’activité | Incomplet | recordActivity retourne un résultat neutre sans écriture. |
| Paramètres | Partiellement implémentés | Navigation vers confidentialité, notifications, langue et profil visible ; vérifier chaque écran et persistance. |
| Suppression de compte | Partielle selon le code inspecté | Suppression du document utilisateur et du compte Auth ; cascade Firestore non démontrée. |
| API FastAPI | Structurée | Endpoints content/auth, services TMDb/AniList, sécurité et middleware présents. |
| Recommandations IA | Non implémentées dans le README | Identifiées comme évolutions futures. |
| Fonctionnalités sociales | Non implémentées dans le README | Identifiées comme évolutions futures. |

---

## 4. Constats techniques détaillés

### COL-01 — Règles Firestore trop permissives sur les champs sensibles
**Priorité : P0 — sécurité et intégrité des données**

Dans **firestore.rules**, les règles autorisent read et write sur l’ensemble du document **users/{userId}** dès lors que l’utilisateur est propriétaire. La collection **userStats/{userId}** autorise également read et write au propriétaire.

Or le document users contient notamment :
- totalXp
- currentLevel
- levelTitle
- badges
- currentStreak
- longestStreak
- isPremium
- statistiques de collection

Le code de **GamificationRepositoryImpl** modifie directement le document users depuis le client pour ajouter de l’XP. Un utilisateur peut donc tenter de modifier lui-même ses champs de progression ou son statut premium via un client modifié ou une requête Firestore directe.

**Impact :** progression falsifiable, attribution arbitraire de badges, contournement potentiel des contrôles premium si l’application fait confiance à isPremium dans Firestore.

**Correction :**
- Déplacer les champs autoritaires (XP, niveau, badges, streaks, premium, statistiques vérifiées) vers une écriture serveur.
- Restreindre les règles Firestore par champ et par type de mutation.
- Interdire au client la modification de isPremium, XP, niveau et badges.
- Valider les événements de gamification côté backend.
- Conserver les écritures utilisateur uniquement pour les champs éditables comme préférences et profil, avec validation de schéma.

**Validation :** tests Firestore Rules Emulator prouvant qu’un utilisateur ne peut pas s’attribuer du premium, de l’XP ou un badge ; il doit pouvoir modifier uniquement les champs autorisés.

### COL-02 — Suppression de compte non démontrée comme une purge complète
**Priorité : P0 — confidentialité et conformité**

Dans **FirestoreUserService.deleteUserDoc**, l’opération supprime uniquement **users/{uid}**. **AuthRepositoryImpl.deleteAccount** appelle cette méthode, puis supprime l’utilisateur Firebase Auth.

Les règles Firestore et les repositories montrent également des données dans des emplacements séparés, notamment :
- users/{uid}/collection/{itemId}
- userStats/{uid}
- streaks/{uid}
- collections/{collectionId}
- userQuizResults/{uid}/...

La suppression d’un document Firestore parent ne supprime pas automatiquement ses sous-collections. Le code consulté ne démontre pas une purge complète de ces chemins ni des éventuelles données backend.

**Impact :** données personnelles ou de progression pouvant rester stockées après suppression du compte.

**Correction :**
- Définir un inventaire canonique de toutes les données rattachées à un utilisateur.
- Exécuter la suppression depuis un endpoint backend authentifié avec privilèges serveur.
- Supprimer les sous-collections et documents racine associés.
- Gérer les tâches asynchrones, les erreurs partielles et les reprises.
- Ajouter une confirmation utilisateur et un journal d’audit sans conserver de données personnelles inutiles.
- Prévoir les obligations de conservation légale lorsqu’elles s’appliquent.

**Validation :** créer un compte de test avec collection, XP, streak, quiz et profil ; supprimer le compte ; vérifier qu’aucun document utilisateur résiduel ne subsiste dans Firestore ni dans le backend.

### COL-03 — Rate limiting non robuste en environnement multi-instance
**Priorité : P1 — sécurité backend**

Dans **backend/app/core/middleware.py**, RateLimitMiddleware utilise un dictionnaire en mémoire pour stocker les requêtes par clé. Il utilise directement la première valeur de l’en-tête X-Forwarded-For lorsqu’il est présent.

Problèmes :
- Le dictionnaire n’est pas partagé entre plusieurs workers ou instances.
- Les compteurs disparaissent au redémarrage.
- Un client peut falsifier X-Forwarded-For si le proxy amont n’est pas la seule source de cet en-tête.
- La structure de stockage peut grossir avec des clés différentes.
- Le paramètre burst_size est enregistré mais n’est pas utilisé dans le calcul montré.

**Correction :**
- Utiliser Redis ou un stockage partagé avec TTL.
- N’accepter les en-têtes de proxy que depuis des reverse proxies explicitement approuvés.
- Calculer l’IP à partir de la chaîne de proxies de confiance.
- Appliquer un algorithme documenté (token bucket ou sliding window).
- Définir une politique spécifique pour les routes publiques, authentifiées et sensibles.

**Validation :** tests avec plusieurs workers, redémarrage, X-Forwarded-For falsifié, burst, expiration et charge concurrente.

### COL-04 — Révocation des refresh tokens stockée en mémoire
**Priorité : P1 — sécurité des sessions**

Dans **backend/app/core/security.py**, les identifiants de refresh tokens révoqués sont stockés dans un Set Python global. Le commentaire du code reconnaît qu’une implémentation Redis est nécessaire en production pour conserver les révocations entre redémarrages et workers.

**Impact :** après redémarrage ou changement d’instance, une révocation peut ne plus être connue du serveur qui reçoit le token.

**Correction :**
- Stocker les JTIs révoqués dans Redis ou une table persistante avec TTL.
- Partager l’état entre toutes les instances.
- Ajouter rotation des refresh tokens et détection de réutilisation.
- Vérifier le type, l’expiration et le JTI à chaque renouvellement.

**Validation :** révoquer un token, redémarrer le service et tenter son utilisation depuis une autre instance ; le token doit rester refusé.

### COL-05 — Sentry collecte les données personnelles par défaut
**Priorité : P1 — confidentialité**

Dans **backend/main.py**, l’initialisation Sentry utilise **send_default_pii=True**.

**Impact :** des informations personnelles liées aux requêtes, utilisateurs ou erreurs peuvent être transmises au service de monitoring, selon les intégrations et événements capturés.

**Correction :**
- Passer à une collecte minimale par défaut.
- Désactiver l’envoi automatique de PII, sauf justification documentée et consentement/contrat adaptés.
- Filtrer les headers Authorization, cookies, emails, tokens et payloads sensibles.
- Définir une politique de rétention et d’accès aux événements.

**Validation :** envoyer des requêtes de test avec identifiants et tokens factices ; vérifier qu’aucune donnée sensible n’apparaît dans les événements Sentry.

### COL-06 — Méthodes de gamification encore factices
**Priorité : P1 — cohérence produit**

Dans **lib/data/repositories/gamification_repository_impl.dart** :
- checkAndUnlockBadges retourne une liste vide.
- getXpHistory retourne une liste vide.
- recordActivity retourne Right(null) sans traitement métier.

La couche visuelle et les entités de gamification existent, mais ces méthodes ne fournissent pas le comportement attendu.

**Correction :**
- Définir le modèle d’événement d’activité.
- Calculer XP, niveau, streak et badges côté serveur.
- Enregistrer un historique XP auditable.
- Rendre les opérations idempotentes pour empêcher les doubles attributions.
- Ajouter des règles de plafonnement et de validation.

**Validation :** tests de progression par événement, seuils de niveau, badges, streak journalier, répétition d’événement et concurrence.

### COL-07 — CI : analyse Flutter échouée et tests ignorés
**Priorité : P0 — fiabilité de livraison**

Le workflow **.github/workflows/ci.yml** contient :
- Format check avec **|| true**.
- flake8 avec **|| true**.
- mypy avec **|| true**.
- pytest avec **|| true**.

Le job Flutter exécute ensuite Analyze, puis Run tests. Si Analyze échoue, les tests Flutter sont ignorés.

Les emails GitHub de CI consultés montrent des échecs récurrents du job **Flutter analyze + test** sur plusieurs PR de novembre. Pour le run du 10 novembre **42693315648**, l’étape Analyze a échoué et l’étape Run tests a été skipped. Le run associé à la PR #13 du 9 novembre **42690346895** présente également un échec Analyze et des tests ignorés. Les notifications ne fournissent pas les annotations détaillées permettant d’identifier ici la cause racine ; aucune cause n’est donc inventée.

Le backend est signalé comme « succeeded », mais les commandes flake8, mypy et pytest sont neutralisées par **|| true** : ce statut ne garantit pas que ces outils n’ont trouvé aucun problème.

**Correction :**
- Retirer les suffixes || true après correction des erreurs existantes.
- Rendre le format check bloquant.
- Corriger les erreurs Flutter Analyze.
- Faire exécuter les tests Flutter uniquement après une analyse verte, mais les rendre bloquants.
- Rendre flake8, mypy et pytest bloquants après stabilisation.
- Ajouter couverture et tests des règles Firestore.

**Validation :** injecter volontairement une erreur de format, une erreur d’analyse, un test Flutter en échec et un test backend en échec ; chaque cas doit faire échouer le workflow.

### COL-08 — Réponse d’erreur et disponibilité des sources externes
**Priorité : P2**

Dans **backend/app/api/v1/endpoints/content.py**, la recherche capture les exceptions de TMDb et AniList et peut renvoyer un tableau vide sans distinguer clairement une absence de résultat d’une indisponibilité fournisseur.

Les endpoints de détails capturent aussi des exceptions larges et renvoient parfois un statut 404 même si le problème vient d’un fournisseur ou d’une dépendance indisponible.

**Impact :** diagnostic difficile, mauvaise interprétation des erreurs et expérience utilisateur ambiguë.

**Correction :**
- Distinguer 404 réel, timeout, quota, erreur d’authentification fournisseur et erreur interne.
- Ajouter timeout, retry borné avec backoff et circuit breaker.
- Retourner une réponse partielle explicitant les sources disponibles.
- Journaliser les identifiants de requête sans enregistrer de données sensibles.

**Validation :** tests avec TMDb indisponible, AniList indisponible, timeout, quota et résultat vide.

### COL-09 — Les « nouveautés » sont mappées sur les contenus populaires
**Priorité : P2 — exactitude fonctionnelle**

Dans **lib/data/repositories/content_repository_impl.dart**, getNewReleases() retourne getPopular(type: type, page: page). Ce comportement ne garantit pas que les éléments affichés sont réellement des nouveautés.

**Correction :** appeler un endpoint de sorties récentes avec filtres de date adaptés au type de média, ou renommer l’écran si le produit veut réellement afficher des contenus populaires.

**Validation :** tests vérifiant les dates de sortie et le tri des éléments renvoyés.

### COL-10 — Clé TMDb côté application : frontière de confiance à clarifier
**Priorité : P1 si une vraie clé est embarquée**

Le fichier **pubspec.yaml** déclare .env comme asset Flutter. **EnvConfig** lit TMDB_API_KEY depuis dotenv, et **TmdbDirectService** construit des requêtes directes vers TMDb avec cette clé.

Le fichier .env réel n’a pas été inspecté : il est ignoré par Git et son contenu n’est donc pas confirmé ici. Toutefois, toute clé présente dans un asset Flutter livré au client doit être considérée comme extractible.

**Correction :**
- Garder les secrets serveur dans FastAPI.
- Si un fallback direct TMDb est nécessaire en développement, le conditionner explicitement au mode debug.
- Ne pas considérer une clé intégrée au client comme un secret d’autorisation.
- Vérifier le contenu de l’asset dans les artefacts release.

**Validation :** scanner l’APK/AAB release et démontrer qu’aucun secret serveur ni clé interne privilégiée n’est embarqué.

### COL-11 — Architecture et dette de maintenance
**Priorité : P2**

Le projet combine Clean Architecture et Feature-First, mais certains providers transversaux restent sous **lib/presentation/providers** tandis que les écrans et modules sont dans **lib/features**. GamificationScreen calcule les insights à partir de plusieurs providers et contient une grande quantité de logique d’interface et de présentation.

**Correction :**
- Séparer calculs de progression, règles de badges, agrégation et rendu UI.
- Déplacer les responsabilités dans use cases / services dédiés.
- Définir une convention unique pour providers, repositories et modules.
- Éviter une refonte globale : déplacer les responsabilités par domaine avec tests.

**Validation :** les règles de gamification doivent être testables sans widget Flutter ; les écrans doivent être principalement déclaratifs.

---

## 5. Sécurité et confidentialité — synthèse

| Sujet | Constat | Niveau |
|---|---|---|
| Firestore users/{uid} | Écriture intégrale autorisée au propriétaire, y compris champs sensibles | Critique |
| Firestore userStats/{uid} | Écriture client autorisée | Élevé |
| Suppression de compte | Suppression du document parent seulement démontrée | Critique |
| Rate limiting | Mémoire locale, X-Forwarded-For non vérifié, burst_size inutilisé | Élevé |
| Révocation JWT | Set en mémoire | Élevé |
| Sentry | send_default_pii=True | Élevé |
| Clé API mobile | .env déclaré comme asset et accès direct TMDb présent ; contenu réel non inspecté | À vérifier |
| Proxy TMDb | PR #8 de correction path traversal/SSRF fusionnée | Amélioration intégrée |
| En-têtes HTTP | PR #13 fusionnée ; test dédié ajouté | Amélioration intégrée, CI à revalider |
| Scan de secrets | Job Gitleaks présent dans CI et signalé comme réussi sur les runs consultés | Positif |

---

## 6. Historique Jules, emails supprimés et état réel des PR

### 6.1 Emails Gmail de google-labs-jules[bot]

Recherche Gmail effectuée dans toutes les catégories, y compris la corbeille.

- 72 conversations/messages ont été retournés par la recherche exacte.
- Les éléments retournés portaient le label TRASH.
- Les messages Jules consultés sont des accusés de prise en charge standard : ils annoncent que Jules va examiner la PR et pousser des changements après les commentaires.
- Ces emails ne prouvent pas que le correctif a été exécuté, validé ou fusionné.
- L’estimateur Gmail affichait 201+ résultats, mais l’API n’a fourni que 72 éléments et aucun jeton de page suivant. L’exhaustivité des 201 résultats estimés ne peut donc pas être certifiée depuis cette interface.

### 6.2 PR Collect Story repérées

**Fusionnées :**
- **#13** — en-têtes de sécurité et protection du cache, fusionnée le 10 novembre 2026.
- **#11** — optimisation du filtrage de collection, fusionnée le 10 novembre 2026.
- **#8** — correction path traversal/SSRF du proxy TMDb, fusionnée le 10 novembre 2026.

**Fermée sans merge :**
- **#2** — correctif SSRF/path traversal précédent ; ne pas la considérer comme la version intégrée.

**Encore ouvertes lors de la vérification :**
- **#12** — optimisation de l’agrégation des statistiques.
- **#10**, **#7**, **#5**, **#4** — PR proches sur l’agrégation des statistiques.
- **#9** et **#6** — optimisations de filtrage / statistiques.
- **#3** — optimisation ProgressionInsights et badges.

GitHub indiquait notamment plusieurs PR ouvertes avec mergeable=false. Ces propositions se chevauchent ; elles doivent être comparées et consolidées avant de fusionner d’autres changements.

### 6.3 Notifications CI associées

31 notifications de runs CI en échec ont été trouvées pour Collect Story. Les runs récents montrent plusieurs échecs du job Flutter Analyze + test. Sur le run 42693315648 du 10 novembre, Analyze échoue et Run tests est skipped. Sur le run 42690346895 associé à la PR #13, Analyze échoue également et les tests sont skipped.

Le backend apparaît en succès dans ces runs, mais le workflow neutralise les retours d’erreur de flake8, mypy et pytest avec || true. Il est donc incorrect d’interpréter ce succès comme une preuve de qualité backend sans réserve.

---

## 7. Feuille de route priorisée

### P0 — Sécurité des données et qualité de livraison

1. **Verrouiller les champs sensibles Firestore.**  
   Livrable : règles par champ, écritures serveur pour XP/niveau/badges/streak/premium.  
   Critère : les tests Firestore Rules rejettent toute tentative client de modification des champs autoritaires.

2. **Implémenter une suppression de compte réellement complète.**  
   Livrable : endpoint serveur et inventaire des données, sous-collections et documents liés.  
   Critère : aucun document ni sous-collection utilisateur ne subsiste après suppression de test.

3. **Rendre les gates CI fiables.**  
   Livrable : erreurs Flutter corrigées, suppression des || true, tests Flutter et backend bloquants.  
   Critère : chaque échec de lint, analyse ou test bloque le merge.

### P1 — Sécurité backend et intégrité métier

4. Remplacer le rate limiter en mémoire par un stockage partagé.
5. Persister la révocation des refresh tokens avec TTL et rotation.
6. Faire confiance uniquement aux reverse proxies déclarés pour X-Forwarded-For.
7. Désactiver la collecte PII automatique Sentry et ajouter des filtres.
8. Déplacer XP, badges, niveaux et premium vers une autorité serveur.
9. Clarifier et sécuriser l’usage des clés API côté Flutter.

### P2 — Complétude et robustesse fonctionnelle

10. Implémenter checkAndUnlockBadges, getXpHistory et recordActivity.
11. Corriger la fonction getNewReleases pour retourner de vraies sorties récentes.
12. Normaliser les erreurs TMDb/AniList et ajouter retry/circuit breaker.
13. Ajouter pagination et tests de contrats API.
14. Décomposer les gros écrans et déplacer les règles métier hors de l’UI.
15. Fusionner les PR d’optimisation redondantes en une seule séquence contrôlée.

### P3 — Évolutions produit

16. Recommandations IA avec préférences explicables.
17. Fonctionnalités sociales avec consentement et règles de confidentialité.
18. Historique cinématographique enrichi et export de données.
19. Accessibilité, instrumentation produit et tests de charge.

---

## 8. Note de maturité — méthode

| Dimension | Note |
|---|---:|
| Architecture et maintenabilité | 13/20 |
| Complétude fonctionnelle | 12/20 |
| Sécurité et confidentialité | 7/20 |
| Tests et CI | 4/15 |
| Performance | 10/15 |
| Documentation et opérations | 6/10 |
| **Total** | **52/100** |

La note reflète une architecture déjà structurée et plusieurs fonctions réelles, contrebalancées par des contrôles d’accès Firestore trop permissifs, une suppression de compte incomplète à démontrer, des méthodes métier non implémentées et une CI actuellement instable.

---

## 9. Critères de validation avant production

- Les champs XP, badges, niveaux, streaks et premium ne peuvent pas être modifiés directement par le client.
- La suppression de compte purge le document, les sous-collections, les collections racine, les données backend et les jetons.
- Les refresh tokens révoqués restent refusés après redémarrage et sur toutes les instances.
- Le rate limiting résiste aux faux X-Forwarded-For et aux déploiements multi-workers.
- Aucun identifiant ou token personnel n’est transmis par défaut à Sentry.
- Les clés privilégiées ne sont pas présentes dans l’APK/AAB.
- Flutter Analyze, format, tests Flutter, lint Python, mypy et pytest sont réellement bloquants.
- Les erreurs de CI observées sont corrigées et une exécution verte est obtenue avant merge.
- Les PR redondantes sont consolidées et aucun changement concurrent ne remplace silencieusement un correctif déjà validé.
- Les flux auth, collection, XP, badges, quiz, suppression de compte et reprise réseau sont couverts par des tests d’intégration.

**Périmètre de changement de cet audit :** création du rapport uniquement. Aucun fichier source, aucune règle Firestore, aucun workflow CI, aucune branche et aucune PR existante n’ont été modifiés par cet audit.
