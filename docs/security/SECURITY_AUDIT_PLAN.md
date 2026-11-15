# Plan d’audit et de sécurisation — Collect Story

**Portée :** application Flutter de suivi films/séries/anime/manga/comics, Firebase Auth/Firestore, backend FastAPI, TMDb, AniList, OMDb, collection personnelle, XP, niveaux, badges, streaks, statistiques et quiz.

## Priorités spécifiques

### P0 — Firestore et autorisations (issue #14)
- Auditer toutes les Firestore Security Rules, collections, sous-collections, requêtes et chemins alternatifs.
- Imposer l’isolation stricte par UID : un utilisateur ne lit ni ne modifie les données privées d’un autre.
- Interdire au client de s’attribuer XP, niveaux, badges, streaks, récompenses, Premium, scores ou statistiques sensibles.
- Déplacer toute attribution/réconciliation de récompenses dans un backend de confiance; valider identité, propriété, conditions métier et idempotence côté serveur.
- Examiner les accès Admin SDK : comptes de service, IAM, secrets, logs, endpoints privilégiés et contournements des Security Rules.
- Tester accès anonyme, utilisateur A/B, utilisateur supprimé, requêtes directes REST/SDK, sous-collections et champs inattendus.

### P1 — Authentification et API
- Vérifier Firebase Auth, gestion de session, révocation, réinitialisation, fournisseurs sociaux et routes protégées.
- Auditer FastAPI : authentification de chaque endpoint, validation Pydantic, autorisation objet par objet, CORS, TLS, rate limiting et erreurs.
- Protéger les clés TMDb et autres secrets; considérer les clés publiques comme non fiables et limiter leur exposition.
- Vérifier SSRF, injection, pagination, limites de requêtes et validation des URL externes.

### P1 — Données personnelles et intégrations
- Minimiser les données personnelles, sécuriser notes, tags, historique et statistiques.
- Vérifier Analytics/Crashlytics et consentement; ne jamais journaliser tokens ou données sensibles.
- Valider les réponses des fournisseurs externes, gérer les timeouts et limiter les données importées.
- Sécuriser les liens de redirection « où regarder » contre les open redirects.

## Tests exigés
Suite automatisée des règles Firestore (émulateur), tests négatifs multi-utilisateurs, tests backend API/auth/RBAC, tests de manipulation XP et Premium, tests d’intégration, scan secrets/dépendances et vérification des règles en production sans données réelles.

## Garde-fous
Ne jamais rendre les règles plus permissives pour faire passer un test. Ne pas supprimer de données, fonctionnalités ou comptes. Préserver l’architecture existante. Aucun déploiement de règles Firestore en production sans validation explicite et plan de rollback.

## Livrables
Inventaire des collections/endpoints; matrice UID/rôles/opérations; constats P0–P3 avec preuves; PR dédiée aux corrections; résultats des tests; liste des opérations Firebase/IAM manuelles; rapport **corrigé/testé/non vérifié**.
