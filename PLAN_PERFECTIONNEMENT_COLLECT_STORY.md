# COLLECT STORY — PLAN DE PERFECTIONNEMENT COMPLET

**Référence produit :** https://www.afterwatch.online/ (référence d'inspiration fonctionnelle uniquement ; ne pas copier son identité, son code ou ses éléments propriétaires).  
**Dépôt officiel :** https://github.com/wenslyferdinand-Mudoo/Collect-Story  
**Baseline de maturité :** [Audit initial du 14 décembre 2026](docs/audits/AUDIT_MATURITE_INITIALE_2026-12-14.md)  
**Score initial historique :** 42/100 — estimation provisoire, non certification.  
**Statut :** EN COURS — aucun contrôle ne devient terminé sans preuve vérifiable.

> Ce plan consolide le plan de perfectionnement antérieur et l'audit initial du 14 décembre 2026. Il ne constitue pas une autorisation de modifier le code, les règles Firebase, les secrets, les données, la facturation ou la production. Les étapes doivent être exécutées séparément, dans l'ordre des priorités, après autorisation explicite.

---

## 1. Mission et rôle

Agir comme une équipe senior réunissant architecture logicielle, Flutter/Dart, Firebase, FastAPI, données, QA automation, sécurité, UX/UI, accessibilité, DevOps et ingénierie produit IA.

Objectif : faire de Collect Story une application culturelle de découverte et de suivi fiable, performante, sécurisée, maintenable et évolutive, organisée autour de quatre piliers :
1. Découverte de contenus culturels.
2. Bibliothèque personnelle.
3. Intelligence et recommandations.
4. Progression et gamification.

## 2. Contexte technique à vérifier

Technologies connues à confirmer dans le dépôt avant toute conclusion :
- Flutter / Dart, Riverpod, GoRouter, Dio.
- Firebase Authentication, Cloud Firestore et Firebase Admin SDK.
- FastAPI.
- TMDb, AniList, YouTube Data API.
- Sentry.
- Redis et PostgreSQL uniquement si leur usage métier réel est démontré.
- Docker et GitHub Actions.

Ne jamais supposer qu'une dépendance, un fournisseur, une autorisation ou une fonctionnalité est opérationnel simplement parce qu'il figure dans un fichier.

## 3. Référence fonctionnelle et périmètre produit

Étudier les idées visibles sur AfterWatch sans copier son identité :
- catalogue, recherche et fiches de contenus ;
- bibliothèque personnelle et suivi de progression ;
- calendrier de sorties ;
- communauté et partage ;
- assistant IA et recommandations ;
- interface multilingue ;
- films, séries, anime, mangas, manhwas et light novels.

Pour chaque possibilité, classer : existant validé, existant partiel, défectueux, absent, à reporter ou dépendant d'une source/autorisation/budget. Ne pas présumer que TMDb, AniList ou YouTube couvrent toutes les catégories.

## 4. Règles impératives de préservation

- Ne supprimer aucune fonctionnalité existante simplement parce qu'elle est complexe.
- Ne remplacer aucun système fonctionnel par une version simplifiée.
- Ne créer aucun service, modèle, provider ou repository en doublon.
- Respecter les frontières architecturelles et ne pas contourner les repositories pour appeler Dio depuis les écrans.
- Ne jamais rendre Firestore permissif pour faire passer un test.
- Ne jamais désactiver les contrôles, masquer les erreurs ou neutraliser des tests.
- Ne jamais utiliser `|| true` pour rendre un contrôle obligatoire non bloquant.
- Ne jamais afficher, copier, modifier ou committer des secrets.
- Ne jamais supprimer des données, réinitialiser une base, modifier la facturation ou déployer en production sans autorisation explicite.
- Ne jamais fusionner une PR sans satisfaire la politique du dépôt.
- Si une commande échoue/interrompt, inspecter les logs, les changements partiels et l'état Git avant de relancer.
- Ne jamais déclarer une action, un test ou un déploiement réussi sans preuve.

## 5. Méthode obligatoire par étape

1. **Cadrer :** objectif, périmètre, critères d'acceptation et autorisation.
2. **Inspecter :** branche, commit, diff, dépendances, architecture et état Git.
3. **Diagnostiquer :** cause racine, gravité, impact, risques et preuves.
4. **Proposer :** fichiers concernés, changement minimal, alternatives et rollback.
5. **Attendre l'autorisation** lorsque le changement dépasse une mise à jour documentaire autorisée.
6. **Implémenter** uniquement le périmètre approuvé.
7. **Tester :** tests unitaires, intégration, Emulator, analyse statique, build ou recette selon le changement.
8. **Relire :** diff intégral, régressions, sécurité, secrets et compatibilité.
9. **Documenter :** résultats, logs, commit, environnement et limites.
10. **Mettre à jour le statut** seulement après preuve.

Statuts autorisés :
- À analyser
- À faire
- En cours
- Implémenté, non validé
- Testé et validé
- Bloqué (raison obligatoire)
- Abandonné avec justification

## 6. Phase A — Audit initial et inventaire sans modification

Ne modifier aucun fichier pendant l'audit.

### Flutter
Inventorier modules, écrans, widgets, routes, providers Riverpod, repositories, services, sources de données, modèles, cache, pagination, synchronisation, auth, erreurs et dépendances.

### FastAPI
Examiner routes, validation, services métier, accès données, auth, autorisation, middleware, rate limiting, CORS, exceptions, tâches, pagination, cache et tests.

### Firebase
Vérifier Auth, Firestore, règles, index, lectures/écritures, permissions, structure, environnements, APIs nécessitant billing et procédure de déploiement.

### Qualité
Rechercher code mort, imports inutilisés, logique dupliquée, widgets monolithiques, logique métier dans l'UI, problèmes null safety, erreurs silencieuses, requêtes redondantes, fuites de ressources, concurrence et cycle de vie providers.

### Livrable
Pour chaque finding : identifiant, chemin, preuve, gravité, impact, statut vérifié/suspecté/non vérifiable, correction, dépendances, coût éventuel et critères d'acceptation. Présenter le diagnostic avant toute modification.

## 7. Phase B — Architecture et data layer

Architecture cible, sans abstractions inutiles :

Présentation Flutter → Riverpod/contrôleurs → cas d'utilisation si utiles → repositories → sources de données → backend/TMDb/AniList/Firebase.

Vérifier que :
- les écrans ne dépendent pas directement de Dio ;
- les providers ne concentrent pas toute la logique métier ;
- les repositories centralisent les accès ;
- les services ont des responsabilités nettes ;
- les modèles et contrats sont cohérents ;
- les erreurs sont normalisées et exploitables.

Auditer ContentRepository pour recherche, détails, recommandations, fournisseurs de visionnage, distribution et dates. Auditer CollectionRepository pour ajout, suppression, modification, favoris, statuts, historique, notes, progression, synchronisation et pagination. Ajouter des tests uniquement après diagnostic.

## 8. Phase C — Découverte et accueil

Évaluer tendances, films/séries populaires, anime si pris en charge, nouveautés, sorties à venir, recommandations, contenus similaires et reprise du suivi. Chaque section doit apporter une valeur réelle. Éviter carrousels redondants et requêtes inutiles. Utiliser des données autorisées et ne jamais présenter une donnée inconnue comme certaine.

## 9. Phase D — Recherche globale

Évaluer recherche unifiée des catégories réellement prises en charge, titres originaux/traduits, variantes linguistiques et filtres. Implémenter si nécessaire debounce, annulation/invalidation des requêtes obsolètes, pagination, chargement, résultats vides, erreurs réseau et résultats partiels. Une réponse ancienne ne doit jamais remplacer les résultats les plus récents. Ajouter des tests de concurrence.

## 10. Phase E — Fiches de contenus

Vérifier affiche, titre original, titres alternatifs, synopsis, genres, durée, année, distribution, réalisateur, notes avec source, bande-annonce, franchise, contenus similaires, disponibilité légale et actions personnelles. Les informations inconnues restent inconnues. Gérer images absentes, erreurs API et données partielles.

## 11. Phase F — Bibliothèque personnelle

Auditer les statuts existants sans créer de système concurrent. Évaluer : à regarder, en cours, terminé, en pause, abandonné, à revoir. Vérifier ajout/retrait, statut, note, annotations, historique, filtres, tri, recherche, progression et synchronisation multi-appareils.

Pour séries/anime, évaluer saisons, épisodes vus, progression, prochain épisode et épisodes restants uniquement si la source le permet. Garanties : persistance, gestion des conflits, pagination, absence de doublons et tests critiques.

## 12. Phase G — Calendrier et notifications

Évaluer calendrier quotidien/hebdomadaire/mensuel des sorties, épisodes et saisons suivis. Toute date doit avoir une source fiable. Gérer dates inconnues/provisoires, reports, fuseaux horaires, contenus diffusés et annulations sans inventer de dates.

Évaluer Firebase Cloud Messaging si utile. Notifications configurables, respect des préférences, déclenchement par événements fiables. Aucun déploiement sans autorisation.

## 13. Phase H — Recommandations

Évaluer genres appréciés, notes, contenus terminés/abandonnés, favoris, historique, préférences et similarités. Prévoir une expérience nouveaux utilisateurs. Distinguer recommandations fournisseur, calculées par Collect Story et générées par IA. Expliquer les recommandations autant que possible. Évaluer coûts, latence, confidentialité et maintenance avant tout modèle externe.

## 14. Phase I — Assistant IA

Étudier un assistant pour recommander films/séries, trouver des contenus similaires, résumer les préférences et retrouver les contenus non terminés. Il doit s'appuyer sur des données réelles, respecter permissions, distinguer faits et suggestions, signaler l'incertitude, respecter l'anti-spoiler, protéger les données privées, gérer quotas/coûts et éviter les appels inutiles. Présenter coûts et alternatives avant toute dépendance payante.

## 15. Phase J — Communauté

Évaluer profils publics/privés, listes partageables, recommandations entre amis, critiques, commentaires, activité, abonnements et statistiques partageables. Ne pas implémenter automatiquement. Analyser valeur, complexité et risques. Si retenu : autorisations backend, confidentialité par défaut, signalement/blocage si nécessaire, modération, anti-spam et tests d'accès non autorisé. Aucune donnée privée ne devient publique par défaut.

## 16. Phase K — Gamification

Auditer le système existant avant modification : XP, badges, succès, streaks, progression, statistiques et historique. Les récompenses doivent correspondre à des actions vérifiables et être attribuées côté serveur. Vérifier idempotence, transactions, plafonds, anti-fraude, historique auditable et cohérence Flutter/backend. Si un écran est monolithique, cartographier puis séparer sans changement comportemental inutile.

## 17. Phase L — Design system et UX/UI

Conserver l'identité Collect Story. Auditer hiérarchie, navigation, composants, typographie, espacements, contrastes, petits écrans, chargement/erreur/vide, animations et transitions. Vérifier cartes, affiches, boutons, recherche, dialogues, bottom sheets, filtres et skeleton loaders. Ne pas altérer arbitrairement le thème ; maintenir l'usage sans image.

## 18. Phase M — Performance

### Flutter
Vérifier rebuilds, requêtes redondantes, cycle de vie providers, pagination, lazy loading, cache images, mémoire, listes longues, animations, ressources et annulation.

### Backend
Vérifier nombre de requêtes, lectures Firestore/SQL selon code, chargements excessifs, N+1 si applicable, cache, pagination, latence et concurrence.

### Synchronisation
Mesurer fréquence et volume des rechargements périodiques. Évaluer synchronisation différentielle sans sacrifier cohérence multi-appareils. Mesurer avant/après si possible ; ne jamais inventer un benchmark.

## 19. Phase N — Firebase et données

Examiner collections, documents, relations, index, requêtes, pagination, permissions, règles, cohérence, suppressions et coûts. Ne jamais ajouter de règle permissive. Si Billing/API bloque une opération : identifier erreur et ressource, vérifier configuration, expliquer conséquences financières, proposer une solution et attendre l'autorisation. Ne jamais prétendre avoir modifié le cloud sans preuve.

## 20. Phase O — Sécurité et confidentialité

Auditer authentification, autorisation, JWT, expiration, validation, permissions, secrets, variables d'environnement, clés API, routes, rate limiting, CORS, logs, données personnelles, liens externes et erreurs. Vérifier suppression de compte/données, export si pertinent, consentement et politique de confidentialité. Distinguer clés publiques et secrets. Ne pas affirmer la conformité juridique sans analyse suffisante.

## 21. Phase P — APIs, droits et quotas

Pour chaque fournisseur, documenter rôle, endpoints, authentification, quotas, cache, conditions d'utilisation, attribution, erreurs et dépendances.
- TMDb : recherche, détails, images, recommandations, fournisseurs de visionnage et attribution.
- AniList : usages et données effectivement accessibles.
- YouTube : usages, quotas et règles applicables.

Collect Story reste une application de découverte et de suivi, sauf autorisation explicite pour d'autres usages. Ne pas diffuser de flux vidéo protégés. Privilégier liens officiels et sources autorisées. Ne jamais inventer d'URL.

## 22. Phase Q — Accessibilité et internationalisation

Accessibilité : Semantics, lecteurs d'écran, taille texte, contrastes, navigation, focus, libellés, erreurs et zones tactiles.

Internationalisation : français/anglais, chaînes codées en dur, pluriels, dates, heures, nombres et textes tronqués. Ne pas traduire les titres officiels sans règle adaptée. Ne pas annoncer une langue prise en charge si l'interface ne l'est pas complètement.

## 23. Phase R — Tests

Flutter : tests unitaires, repositories, providers, widgets, navigation, chargement et erreurs réseau.

Backend : tests routes, validation, authentification, autorisation, pagination, synchronisation, erreurs et sécurité.

Scénarios critiques : utilisateur déconnecté, session expirée, réseau/API indisponible, valeurs nulles, réponse mal formée, résultats vides, doublons, conflits, accès interdit et quota dépassé.

Firebase : Emulator, Rules Unit Testing, utilisateurs A/B, champs sensibles, chemins racine/sous-collections, suppressions et opérations Admin SDK. Ne pas modifier les tests pour faire passer artificiellement un contrôle.

## 24. Phase S — CI/CD et gouvernance GitHub

Examiner installation, analyse statique, formatage, tests, build, secrets, erreurs, artefacts, versioning et branches. Repérer les mécanismes masquant les échecs, notamment `|| true`. La CI doit échouer si une étape obligatoire échoue. Ne supprimer aucune vérification difficile à corriger.

Toute PR : diff intégral relu, périmètre acceptable, critères démontrés, tests réellement exécutés, checks verts et à jour, aucune review bloquante, aucune conversation non résolue, approbations requises, branche à jour et protections respectées. Ne jamais approuver au nom du propriétaire ni contourner les protections.

## 25. Phase T — Analytics et observabilité

Vérifier crash reporting, erreurs réseau/backend, temps de réponse, taux d'échec, parcours, usage et performance écrans. Respecter confidentialité, minimiser données personnelles et éviter de multiplier les outils. Les événements doivent soutenir des décisions produit.

## 26. Phase U — Monétisation future

Évaluer abonnements et achats intégrés uniquement après stabilisation. Vérifier besoin utilisateur, coûts, règles plateformes, validation serveur, webhooks, renouvellement, expiration, remboursement et restauration. Comparer RevenueCat et alternatives avant intégration. La monétisation ne passe jamais avant sécurité et stabilité.

## 27. Ordre d'exécution général

1. Diagnostic sans modification et baseline.
2. Firestore, sécurité et intégrité des données.
3. Stabilisation CI/CD et Android.
4. Sécurité backend et sessions.
5. Recette fonctionnelle de l'application.
6. Architecture/data layer et cohérence des contrats.
7. Performance et synchronisation.
8. UX, accessibilité et internationalisation.
9. Exploitation, observabilité, sauvegardes et publication.
10. Monétisation et évolutions produit (calendrier, IA, communauté, notifications).

Ne pas lancer toutes les phases en une seule opération. Les priorités de sécurité et de fiabilité priment sur les fonctionnalités nouvelles.

## 28. Critères d'acceptation

Une phase est terminée seulement si :
- le changement existe réellement et respecte le périmètre autorisé ;
- les fonctions concernées restent opérationnelles ;
- les tests pertinents passent sur le commit concerné ;
- les nouvelles fonctions sont testées ;
- l'analyse statique et le build applicable sont satisfaisants ;
- les erreurs importantes sont résolues ;
- les limites restantes sont documentées ;
- les preuves sont accessibles et datées.

Pour chaque contrôle, utiliser : **VALIDÉ**, **ÉCHEC**, **NON TESTÉ**, **ABSENT**, **BLOQUÉ** ou **NON VÉRIFIÉ**. Si un test n'a pas été exécuté, expliquer pourquoi.

## 29. Rapport après chaque phase

### État initial
Problèmes, fichiers, risques et dépendances.

### Modifications
Fichiers créés/modifiés/supprimés, justification, architecture et fonctionnalités concernées.

### Tests
Commandes, environnement, commit, résultats, échecs et tests non exécutés.

### Impact
Stabilité, performance, sécurité, maintenabilité et UX.

### Travail restant
Problèmes non résolus, dépendances, risques et prochaines étapes.

### Statut
À analyser ; À faire ; En cours ; Implémenté, non validé ; Testé et validé ; Bloqué ; Abandonné avec justification.

## 30. Première mission obligatoire

Commencer par le diagnostic. Inspecter dépôt, corrections depuis le précédent audit, fonctionnalités, architecture, tests, sécurité, performance et déploiement. Présenter :
1. ce qui fonctionne et a été vérifié ;
2. ce qui est partiel ;
3. ce qui ne fonctionne pas ;
4. ce qui est incomplet ;
5. ce qui manque ;
6. ce qui est redondant ;
7. priorités ;
8. éléments pouvant attendre ;
9. risques de régression ;
10. dépendances et coûts.

Aucune modification de code pendant cette première phase. Aucun nouveau développement avant validation du diagnostic et du plan priorisé.

---

# MISE À JOUR DU 14 DÉCEMBRE 2026 — BASELINE ET PLAN D'EXÉCUTION

Cette section complète le plan antérieur sans déclarer terminée une tâche dont la preuve n'existe pas. Elle se rapporte à l'audit [AUDIT_MATURITE_INITIALE_2026-12-14.md](docs/audits/AUDIT_MATURITE_INITIALE_2026-12-14.md).

## 31. Baseline de maturité

- **Score initial historique : 42/100.**
- **État de lancement : NON PRÊT POUR PRODUCTION.**
- Le score est provisoire et ne mesure pas le pourcentage de code écrit.
- La baseline 42/100 est immuable. Les prochaines révisions afficheront un score courant séparé et un journal des changements.
- Aucun pourcentage ne sera augmenté sur la seule présence d'un écran, d'un endpoint, d'une dépendance ou d'un fichier.
- Chaque contrôle doit être associé à un identifiant, un poids, un commit, un environnement, une date, une preuve reproductible et un statut.

## 32. Registre des priorités issues de l'audit

| ID | Priorité | Contrôle / tâche | État initial | Critère de sortie |
|---|---|---|---|---|
| CS-SEC-014 | P0 | Issue #14 — Firestore | NON VALIDÉ | Matrice complète, Emulator, Admin SDK, déploiement cible vérifié et critères d'acceptation démontrés |
| CS-CI-ANDROID | P0 | Build arm64 no-minify run #230 | ÉCHEC | Log exact analysé, cause corrigée, job relancé et PASS sur SHA identifié |
| CS-CI-PYTHON | P0 | pip-audit run #230 | ÉCHEC | Rapport lu, findings classés, correctifs justifiés, audit repassé |
| CS-ANDROID-SIGN | P0 | Signature release | NON CONFORME / NON VALIDÉ | Keystore release dédié, secret protégé, AAB signé et vérifié |
| CS-PREMIUM | P1 | Paiements Premium | ABSENT / NON DÉMONTRÉ | Achat, validation serveur, webhook, renouvellement, expiration, remboursement et restauration testés si Premium requis au lancement |
| CS-AUTH-SESSION | P1 | Révocation refresh JWT | À CORRIGER / REVALIDER | Révocation persistante et partagée, test après redémarrage et multi-instance |
| CS-RATE-LIMIT | P1 | Rate limiting distribué | À CORRIGER / REVALIDER | Redis/stockage partagé, TTL/atomicité et proxies de confiance testés |
| CS-PRIVACY-SENTRY | P1 | PII Sentry/logs | À AUDITER | Collecte minimale et test prouvant l'absence de secrets/PII non nécessaires |
| CS-LEADERBOARD | P1 | Classement vide | ÉCHEC | Résultats réels paginés, autorisés et testés, ou fonction explicitement différée |
| CS-FUNCTIONAL | P1 | Recette des parcours principaux | NON VÉRIFIÉ | Tests end-to-end auth, découverte, collection, progression et erreurs réseau |
| CS-OPS | P1 | Production, sauvegardes, monitoring | NON VÉRIFIÉ | Environnements, alertes, sauvegardes et restauration démontrés |
| CS-PLAY | P1 | Publication Android | NON VALIDÉ | AAB release signé, conformité Play et test track validés |

## 33. Ordre impératif des travaux immédiats

### Étape 33.1 — COLLECT STORY #14 : sécurité Firestore (P0)
1. Reconfirmer la branche, le commit et les fichiers de règles sélectionnés par Firebase CLI.
2. Inventorier tous les chemins racine et sous-collections réellement utilisés.
3. Cartographier les lectures/écritures Flutter, backend et Admin SDK.
4. Vérifier l'allowlist des champs profil et les champs autoritaires.
5. Tester les accès anonymes, utilisateur A/B, champs supplémentaires, types incorrects et mutations sensibles.
6. Vérifier les opérations Admin SDK côté backend avec IAM minimal et autorisation endpoint.
7. Exécuter Rules Unit Testing / Emulator sur le commit actuel.
8. Vérifier projet/base Firebase ciblés et statut de déploiement ; aucune commande de déploiement sans autorisation explicite.
9. Documenter résultat, rollback, fichiers et SHA.
10. Clôturer #14 uniquement après satisfaction cumulative de tous les critères.

### Étape 33.2 — CI Android et audit dépendances P0
1. Récupérer le log complet du job Android en échec du run #230.
2. Identifier l'étape exacte et la cause racine avant tout changement.
3. Examiner le rapport complet pip-audit et distinguer vulnérabilités, faux positifs, dépendances directes/transitives et compatibilités.
4. Corriger uniquement les causes démontrées, sans désactiver les contrôles.
5. Relancer les workflows et rattacher chaque résultat au SHA.
6. Exécuter le smoke test Android réellement, sans le considérer validé s'il est SKIPPED.
7. Vérifier build R8/no-minify et AAB release signé.

### Étape 33.3 — Politique de fusion
- Ne pas fusionner PR #15 ou #16 avant validation opérationnelle de #14.
- Ne pas considérer GitHub `mergeable=true` comme une approbation de sécurité.
- Pour chaque PR : relire le diff intégral, vérifier scope, tests, checks, reviews, conversations, approbations, branche à jour et protections.
- Après toute fusion autorisée, vérifier commit sur `main` et checks post-merge.
- Ne pas approuver au nom du propriétaire et ne contourner aucune protection.

### Étape 33.4 — Backend et confidentialité
- Remplacer les états de révocation JWT et rate limiting en mémoire si l'architecture multi-instance est retenue.
- Ne faire confiance à `X-Forwarded-For` qu'à travers une chaîne de proxies explicitement approuvés.
- Examiner `send_default_pii` et filtrer Authorization, cookies, tokens, emails et payloads sensibles.
- Tester la suppression complète des données d'un utilisateur, y compris sous-collections et systèmes annexes.
- Ne pas déployer sans validation.

### Étape 33.5 — Recette produit et publication
- Tester tous les parcours principaux sur appareils réels.
- Tester les intégrations API, quotas, timeouts et données partielles.
- Vérifier synchronisation, pagination, conflits, mode hors ligne et reprise.
- Vérifier sauvegardes/restauration, monitoring et réponse incident.
- Vérifier politique de confidentialité, conditions, Data Safety et suppression de compte.
- Configurer la signature release et Play Console.
- Organiser test interne puis test fermé avant toute production publique.

## 34. Dépendances et autorisations à suivre

Pour chaque fournisseur, maintenir un registre des environnements, clés (sans valeur secrète), propriétaires, scopes, quotas, conditions, facturation, rotation, alertes et procédure de révocation.

| Service | Utilisation | Contrôles requis |
|---|---|---|
| Firebase Auth / Firestore | Comptes et données | Projet cible, fournisseurs Auth, règles, index, IAM, sauvegarde |
| Firebase Admin SDK | Écritures serveur | Service account, IAM minimal, secrets serveur, logs et autorisation |
| TMDb | Catalogue films/séries | Clé, attribution, quotas, conditions et cache |
| AniList | Anime/manga | API GraphQL, OAuth si nécessaire, limites et conditions |
| YouTube Data API v3 | Métadonnées vidéo | API activée, clé restreinte, quotas et conditions |
| Hébergement FastAPI | API publique | HTTPS, domaine, secrets, réseau, healthcheck et alertes |
| Redis | Sessions/rate limit/cache si retenu | TLS, authentification, TTL, haute disponibilité et coût |
| PostgreSQL | Uniquement si métier l'utilise | Schéma, migrations, sauvegardes, accès et justification |
| Sentry | Observabilité | DSN par environnement, filtrage PII, rétention et alertes |
| Google Play Console | Distribution Android | Compte, fiche, Data Safety, test tracks et conformité |
| Signature Android | AAB/APK | Keystore protégé, secrets CI, rotation et procédure de récupération |
| RevenueCat / Play Billing | Premium si retenu | Produits, clés, webhook signé, validation serveur et restauration |
| FCM | Notifications si retenues | Configuration projet, consentement, tokens et préférences |

Ne demander que les permissions Android nécessaires. Auditer le manifeste fusionné release. Photos, caméra, localisation et notifications sont conditionnelles à un besoin fonctionnel démontré.

## 35. Règles de calcul et de mise à jour de maturité

### Statuts
- **VERT / VALIDÉ :** preuve actuelle, reproductible, commit et environnement identifiés, tests pertinents réussis.
- **ROUGE / ÉCHEC-PARTIEL :** défaut reproduit, job échoué, fonctionnalité incomplète ou critère non satisfait.
- **GRIS / ABSENT :** fonction ou dépendance non intégrée.
- **ORANGE / NON VÉRIFIÉ :** présence de code sans preuve d'exécution suffisante.
- **BLOQUÉ :** dépendance externe ou permission manquante, cause documentée.

### Calcul
- Les contrôles VALIDÉS obtiennent le poids défini dans une grille versionnée.
- ÉCHEC, ABSENT et NON VÉRIFIÉ ne rapportent aucun point, sauf sous-critère indépendant documenté.
- Un contrôle BLOQUÉ ne rapporte aucun point tant que la preuve manque.
- Les gates P0 sont bloquants : aucun score global ne peut faire passer l'état en « prêt production » si un P0 sécurité, intégrité ou release est en échec ou non vérifié.
- Tout changement de pondération doit être documenté et ne peut pas réécrire la baseline historique.

### Journal obligatoire
À chaque mise à jour, consigner :
- date/heure et fuseau ;
- dépôt, branche, SHA ;
- score initial immuable et score courant ;
- identifiants des contrôles modifiés ;
- ancien statut → nouveau statut ;
- liens des preuves ;
- tests réellement exécutés ;
- limites et contrôles non vérifiés ;
- raison de toute variation de score.

## 36. Tableau de suivi initial (14 décembre 2026)

| Domaine | État de départ | Action immédiate |
|---|---|---|
| Architecture Flutter | ORANGE — code présent, runtime à valider | Recette sur appareil |
| Authentification | ORANGE — intégration présente | Parcours complet et session |
| Découverte culturelle | ORANGE — services présents | Tests API réels et erreurs |
| Bibliothèque | ORANGE — services présents | CRUD, sync et conflits |
| Gamification | ORANGE — services présents | XP/badges/streaks/quiz end-to-end |
| Firestore | ROUGE/ORANGE — #14 ouverte | Validation P0 |
| Backend | ORANGE — structure présente | Authz, sessions, rate limit, privacy |
| Premium | GRIS — paiement non démontré | Décision et intégration si requis |
| Notifications | GRIS/ORANGE — opération non démontrée | FCM si requis |
| CI/CD | ROUGE — run #230 en échec | Android + pip-audit |
| Android release | ROUGE — signature/build à valider | AAB release signé |
| Production API | ORANGE — non vérifiée | Vérifier hébergement et domaine |
| Sauvegardes | ORANGE — non vérifiées | Restaurabilité démontrée |
| Monitoring | ORANGE — config présente | Vérifier événements et alertes |
| Google Play | GRIS/ORANGE — publication non validée | Préparer fiche et tests |
| Conformité | ORANGE — non validée | Privacy, Data Safety et suppression |

## 37. Règle de clôture

Une étape n'est pas terminée parce que le code a été écrit, qu'une PR existe, qu'un agent a été mentionné ou qu'une tâche a été assignée. Elle est terminée uniquement après preuve du résultat attendu.

**Principe directeur : AUDITER → STABILISER → SÉCURISER → TESTER → VALIDER → AMÉLIORER.**

La sécurité, l'intégrité des données, la fiabilité et la préservation des fonctionnalités priment sur la vitesse de développement.


---

## 38. Mise à jour de suivi — 15 décembre 2026 (UTC−05:00)

> Mise à jour fondée sur les commits et runs GitHub disponibles dans la conversation du 15 décembre 2026. Cette entrée complète le plan sans réécrire la baseline de maturité du 14 décembre.

### 38.1 Sécurité Firestore — Lot 3

- **VALIDÉ côté CI :** lot 3 sur la branche `fix/security-hardening-batch-1`, PR [#32](https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/32), commit de cinquième correction `04d6f48ceb1301e6981136f02f7f298aeee2c707`.
- Le cinquième commit est limité à `tests/firestore.rules.test.js). Il corrige le fixture historique en créant `users/legacy` avec `withSecurityRulesDisabled`, puis utilise le contexte authentifié `legacy` pour les modifications propriétaires.
- Couverture confirmée : modification d'un autre champ sans toucher les genres historiques ; refus de l'accès croisé par `alice` ; purge `favoriteGenres` vers `[]) ; refus d'une liste non vide ; transition effective vers `[]` en mise à jour multi-champs.
- Run [#241](https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49463882505) : **5/5 jobs PASS** ; tests Firestore Emulator **19/19 PASS**. La suite backend de ce run : 54 réussis, 3 ignorés.
- **Limite :** validation Emulator uniquement. Le déploiement effectif des règles dans le projet Firebase de production n'est pas démontré. L'issue [#14](https://github.com/wenslyferdinand-Mudoo/Collect-Story/issues/14) reste ouverte et la validation opérationnelle globale n'est pas acquise.
- La règle `validFavoriteGenres()` n'a pas été modifiée dans le cinquième commit.

### 38.2 LOT 4A — Sujet 1 : confidentialité Sentry

- **VALIDÉ côté CI :** commit `49b989427a38dcf080b8b6ce8ceb75808a824534`, message `security: scrub sensitive data from Sentry events`.
- Fichiers : `backend/main.py` et `backend/test_sentry_privacy.py`.
- `send_default_pii=False) ; callback `before_send` retire les en-têtes d'authentification/jetons/cookies, les corps de requête et les champs d'adresse IP traités par le filtre.
- Deux tests dédiés vérifient la configuration et la suppression des champs sensibles.
- Run [#242](https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49464534531) : **5/5 jobs PASS** ; Firestore 19 réussis ; Flutter 10 réussis ; intégration suppression de compte 3 réussis ; backend 56 réussis et 3 ignorés.
- Total des suites de tests recensées : **88 réussis, 0 échoué, 3 ignorés**. Le scan de secrets est un contrôle distinct, pas un test unitaire.

### 38.3 LOT 4A — Sujet 2 : dépendances — BLOQUÉ

- La sortie d'installation du job Backend du run #241 indique `google-cloud-firestore 2.34.3) avec `firebase-admin 6.2.0`. Il s'agit de la version effectivement installée, pas d'une sortie `pip freeze` explicitement exécutée.
- Version candidate pour le pin futur : `google-cloud-firestore==2.34.3`, à confirmer dans le diff et la CI dédiée avant de la considérer verrouillée.
- `package-lock.json` est absent de la branche examinée. La génération avec `npm install --package-lock-only --ignore-scripts --no-audit --no-fund` a dépassé le délai maximal de 120 secondes ; aucun lockfile n'a été produit.
- **Aucun changement** n'a été commis dans `backend/requirements.txt), `package.json), `package-lock.json) ou le workflow pour ce sujet. `npm ci` n'a donc pas été testé.
- Arrêt respecté : pas de retour silencieux à `npm install`, pas de lockfile fabriqué.

### 38.4 LOT 4A — Sujet 3 : garde-fous CI — NON COMMENCÉ

- `flake8) conserve encore `|| true) ; `dart format) reste à contrôler dans le workflow.
- La commande Mypy n'a pas été modifiée. La sortie du run #242 indique **84 erreurs dans 4 fichiers** ; le nombre historique de 63 erreurs est donc dépassé par le dernier relevé disponible. Le contrôle demeure non bloquant.
- Flutter 3.50.3 est la version observée dans les runs récents ; `flutter pub get --enforce-lockfile` est compatible avec Pub, mais n'a pas encore été ajouté au workflow.
- Aucun fichier de workflow n'a été modifié au titre du sujet 3.

### 38.5 Autres suivis et risques transverses

- **Redis réel : NON VÉRIFIÉ.** Les tests de repli/middleware ne démontrent pas le comportement avec l'instance Redis de production.
- **Adresses IP des proxies Render : NON VÉRIFIÉES.** La liste et la confiance des proxies ne sont pas validées depuis l'environnement réel.
- **Image Docker : NON CONSTRUITE dans la CI examinée.** Les tests backend ne remplacent pas un build d'image.
- **PR #30 :** run [#232](https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49418696416) associé au commit `fd4f95e04586c0ebf696b37462b2d82735d8968d), CI terminée **success**. Vérification en production du ciblage de la base Firestore nommée `default) toujours en attente.
- **PR #31 :** ouverte, non fusionnée, empilée sur #30 ; HEAD observé `f29867a7a9828a42e5d55e0ef2b85b087a78ee4a). Aucun run CI associé à ce SHA n'a été retourné lors du contrôle ; validation CI du HEAD **NON VÉRIFIÉE**.
- **PR #24 :** run #230 en échec ; validation Android/API29/API34 et image Docker restent à établir selon les critères de la PR.
- **PR #21 (mémoire) :** ouverte, non fusionnée ; les checks historiques #73/#74 étaient en échec. Toute mise à jour documentaire sur sa branche reste à soumettre à une nouvelle CI et à une revue indépendante.
- Google Labs Jules : « Déclenchement de la tâche Jules non démontré. »

### 38.6 Décision et prochaines actions

1. Résoudre l'environnement de génération npm et produire un lockfile réel cohérent avec `package.json), puis démontrer `npm ci) avant de poursuivre le sujet 2.
2. Après validation du sujet 2, traiter le sujet 3 dans son périmètre autorisé : flake8 et dart format bloquants, commentaire TODO Mypy sans modifier sa commande, `flutter pub get --enforce-lockfile).
3. Maintenir l'issue #14 prioritaire jusqu'à preuve de déploiement/configuration des règles, matrice complète des accès, validation Emulator et opérations Admin SDK.
4. Ne pas fusionner #15/#16 ni les PR dépendantes de #14 avant validation opérationnelle, checks verts à jour, revues et protections GitHub.

**État LOT 4A au 15 décembre 2026 : sujet 1 VALIDÉ côté CI ; sujet 2 BLOQUÉ ; sujet 3 NON COMMENCÉ. Aucun statut de production n'est déduit des tests CI.**


### 38.7 Vérification CI des mises à jour documentaires

- Le commit du plan `512eb668a9de6e44d6d33504b04150c266dda704` a été contrôlé par le run [#243](https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49465224115) : 5/5 jobs terminés avec succès.
- Le commit de mémoire `9c83dd359401b3377fcca17084d8707b3ef7c301` a été contrôlé par le run [#244](https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49465228059) : 5/5 jobs terminés avec succès.
- Ces checks valident les workflows sur les commits documentaires concernés ; ils ne valident ni un déploiement de production ni les contrôles opérationnels Firestore.
