# Collect Story — Audit initial de maturité et de préparation à la production

> **Référence initiale immuable pour le suivi de maturité**  
> Date : 14 décembre 2026 · Fuseau de référence : UTC−05:00  
> Dépôt : https://github.com/wenslyferdinand-Mudoo/Collect-Story  
> Branche inspectée : `main` · Commit observé : `f796f74e3d87a605b76515ea78d1919e998a8b9f`  
> Nature : inspection documentaire et statique du dépôt GitHub et des preuves CI consultées.  
> Modification du code, déploiement, fusion, test sur appareil réel et vérification de Firebase/Render/Play Console en production : **aucun**.

## 1. Statut de référence

**Préparation estimée à la production : 42/100 (estimation provisoire, non certification).**

Cette valeur est un indice initial de maturité, pas un pourcentage de code terminé ni une mesure automatisée. Elle sert de point de comparaison historique. Elle ne doit être augmentée que lorsque les contrôles correspondants disposent d'une preuve actuelle, reproductible et liée à un commit/environnement précis.

| Domaine | Estimation initiale | Réserve |
|---|---:|---|
| Architecture et socle | 75 % | Structure présente ; exécution complète non démontrée |
| Fonctionnalités produit | 58 % | Présence de code ≠ parcours fonctionnel validé |
| Backend et intégrations | 55 % | Dépendances et endpoints présents ; services externes/production à vérifier |
| Sécurité | 35 % | Firestore mieux encadré, mais issue #14 non clôturée et production non vérifiée |
| Qualité et CI/CD | 55 % | Plusieurs jobs passent ; au moins deux échecs bloquants observés |
| Infrastructure et publication | 15 % | Infrastructure de production et signature finale non démontrées |
| Conformité et exploitation | 20 % | Confidentialité, sauvegardes, support et exploitation à démontrer |

**Règle de recalcul :** conserver 42/100 comme baseline historique. Les mises à jour futures doivent afficher séparément la valeur initiale et la valeur courante, avec date, commit, contrôles ajoutés/retirés, pondération, preuve, statut et justification. Ne jamais modifier rétroactivement la baseline.

## 2. Légende obligatoire

- **VERT — VALIDÉ :** implémentation et comportement démontrés par tests pertinents réussis dans un environnement identifié.
- **ROUGE — ÉCHEC / PARTIEL :** défaut reproduit, test échoué, fonctionnalité incomplète ou contrôle insuffisant.
- **GRIS — ABSENT :** capacité non implémentée ou dépendance nécessaire non intégrée.
- **ORANGE — NON VÉRIFIÉ :** code/configuration repéré, mais preuve d'exécution insuffisante.

Un fichier, écran, endpoint ou package simplement présent ne peut pas être classé VERT. Une preuve ancienne ou attachée à un autre commit ne valide pas le commit courant.

## 3. Périmètre et limites

Éléments inspectés : dépôt GitHub public, branche `main`, arborescence, fichiers de configuration et de sécurité ciblés, fichiers Flutter/backend ciblés, historique récent des commits, PR et exécutions GitHub Actions consultées.

Non inspecté ou non accessible comme preuve directe : exécution complète sur appareils physiques, compte Firebase et règles réellement déployées, données de production, environnement Render, compte Play Console, facturation/API keys, tests de charge, pentest, publication publique et conformité juridique complète.

Les états ci-dessous ne doivent donc pas être interprétés comme une certification de fonctionnement en production.

## 4. Architecture et socle

| Élément | État initial | Preuve / réserve |
|---|---|---|
| Flutter / Dart | ORANGE | Projet Flutter structuré ; exécution appareil non vérifiée |
| Riverpod | ORANGE | Dépendance et providers présents ; parcours complet non vérifié |
| GoRouter | ORANGE | Routes présentes ; tests de navigation complets non démontrés |
| Dio | ORANGE | Client réseau présent ; résilience complète à tester |
| Firebase Authentication | ORANGE | Intégration présente ; flux réels et fournisseurs à tester |
| Cloud Firestore | ORANGE | Services et règles présents ; environnement cible non vérifié |
| FastAPI | ORANGE | Application et endpoints présents ; API déployée non vérifiée |
| Firebase Admin SDK | ORANGE | Initialisation et opérations repérées ; IAM et flux réels à démontrer |
| TMDb / AniList / YouTube | ORANGE | Intégrations présentes ; clés, quotas, conditions et réponses réelles à vérifier |
| Sentry | ORANGE | Configuration repérée ; événements de production et filtrage PII non vérifiés |
| Docker | ORANGE | Configuration et résultat de job CI positifs ; déploiement réel non démontré |
| PostgreSQL / Redis | ORANGE | Dépendances/configurations repérées ; rôle et usage métier réels à confirmer |

## 5. État fonctionnel initial

Les catégories ci-dessous reflètent la présence de composants ou d'endpoints dans le dépôt, et non une recette fonctionnelle de bout en bout.

### Découverte culturelle
- **ORANGE :** catalogues films/séries via TMDb, anime/manga via AniList, recherche, tendances, détails et services vidéo.
- **ORANGE :** fournisseurs de streaming et couverture géographique à vérifier.
- **GRIS / NON DÉMONTRÉ :** moteur complet de recommandations personnalisées IA.
- **ORANGE :** recherche multi-source, gestion des erreurs, cache et résultats partiels à tester.

### Bibliothèque personnelle
- **ORANGE :** modèles, services et opérations de collection présents.
- **ORANGE :** ajout, modification, suppression, favoris, watchlist, notes, tags, historique et synchronisation à tester ensemble.
- **GRIS / NON DÉMONTRÉ :** import/export complet et synchronisation hors ligne avec reprise fiable.

### Gamification
- **ORANGE :** services backend XP, niveaux, historique et streaks présents.
- **ORANGE :** badges, quiz, statistiques et cohérence Flutter/backend à valider sur scénarios réels.
- **ROUGE :** classement identifié comme endpoint renvoyant une liste vide dans le code inspecté.

### Premium
- **ORANGE :** interface et provider Premium présents.
- **GRIS :** chaîne de paiement, validation serveur, webhooks, renouvellement, expiration, remboursement et restauration non démontrés.
- La présence d'un booléen `isPremium` ne constitue pas une preuve d'abonnement vérifié.

### Expérience utilisateur
- **ORANGE :** écrans et routes principaux repérés ; tests de parcours, petits écrans, accessibilité, états vides/erreurs et appareils réels à effectuer.
- **GRIS / NON DÉMONTRÉ :** système push complet et audit d'accessibilité formel.

## 6. Sécurité Firestore — priorité P0 / issue #14

Constats documentaires consultés :

- `firebase.json` sélectionne `firestore.rules` comme fichier de règles.
- `firestore.rules` contient des contrôles d'identité/propriété et une politique de champs de profil, ainsi que des protections des données autoritaires (XP, niveau, badges, streaks, Premium et statistiques identifiées).
- Le chemin `backend/firestore.rules` n'a pas été trouvé dans l'arborescence `main` consultée ; il n'existe donc pas de seconde copie à comparer dans cette branche au moment de l'inspection.
- La suite `tests/firestore.rules.test.js` existe.
- Le job Firestore Rules Emulator du run #230 a été rapporté en succès.
- L'issue #14 reste ouverte dans les informations consultées.
- Le déploiement effectif des règles sur le projet Firebase cible n'a pas été vérifié.
- Les écritures Admin SDK contournent les Security Rules par conception : leur contrôle repose sur IAM, la sécurité backend, l'authentification/autorisation des endpoints et les tests d'intégration. Le passage des règles Emulator ne valide pas à lui seul ces flux Admin SDK.

**Statut de sécurité Firestore : ORANGE — améliorations de code et tests présents, validation opérationnelle complète de #14 non démontrée.**

Critères requis avant clôture :
1. Confirmer le projet Firebase et la base ciblés par la configuration de déploiement.
2. Cartographier tous les chemins racine et sous-collections réellement utilisés.
3. Vérifier allowlist et types des champs de profil.
4. Prouver le refus des écritures client sur XP, niveau, badges, streak, Premium et autres données autoritaires.
5. Tester l'isolation UID A/UID B, utilisateurs non authentifiés, documents inexistants/supprimés et champs inattendus.
6. Tester les opérations backend Admin SDK avec autorisation et données de test.
7. Exécuter les tests Emulator sur le commit courant.
8. Vérifier le déploiement effectif et son résultat, uniquement avec autorisation explicite.
9. Documenter rollback et preuve de déploiement.
10. Ne pas clôturer #14 avant démonstration de tous les critères.

Liens :
- Issue #14 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/issues/14
- Règles : https://github.com/wenslyferdinand-Mudoo/Collect-Story/blob/main/firestore.rules
- Configuration : https://github.com/wenslyferdinand-Mudoo/Collect-Story/blob/main/firebase.json
- Tests : https://github.com/wenslyferdinand-Mudoo/Collect-Story/tree/main/tests

## 7. CI/CD et Pull Requests — snapshot consulté

Le run #230 associé à la PR #24 a été consulté. Les résultats rapportés pendant l'audit :

| Contrôle | Statut observé |
|---|---|
| Flutter analyse | PASS |
| Flutter tests | PASS |
| Backend lint | PASS |
| Backend mypy | PASS |
| Backend pytest | PASS |
| Firestore Emulator | PASS |
| Account deletion Emulator | PASS |
| Gitleaks | PASS |
| Docker build / healthcheck | PASS |
| pip-audit | FAIL |
| Android release — arm64 no-minify baseline APK | FAIL |
| Android smoke test | SKIPPED |
| Signature de production / AAB signé | NON DÉMONTRÉ |

Run : https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49264968819

Attention : un statut PASS du workflow ne vaut que pour le SHA et le job concernés. Il ne valide pas automatiquement la branche `main`, la production ou un autre commit. Le run #158 sur `main` était vert selon les éléments consultés, mais ne valide pas les modifications ultérieures non fusionnées de la PR #24.

### Pull Requests pertinentes
- PR #24 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/24 — CI avec échecs identifiés ; ne pas fusionner sur la seule base de mergeabilité GitHub.
- PR #18 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/18 — brouillon Firestore selon le snapshot consulté.
- PR #19 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/19 — brouillon gamification selon le snapshot consulté.
- PR #27 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/27 — brouillon d'audit selon le snapshot consulté.
- PR #15 et #16 : aucune fusion ne doit être autorisée avant validation opérationnelle de #14, conformément à la politique du projet.

L'état des PR et des runs évolue. Toute décision ultérieure doit relire les données GitHub au moment de l'action.

## 8. Constats techniques prioritaires

### P0 — bloqueurs de mise en production
1. **Issue #14 non validée opérationnellement.** Les règles et tests existent, mais preuve de déploiement et validation complète manquantes.
2. **Build Android arm64 en échec sur le run #230.** Récupérer le log exact, identifier l'étape et corriger uniquement la cause démontrée.
3. **pip-audit en échec sur le run #230.** Examiner le rapport complet, classifier chaque finding et corriger les dépendances selon le risque réel.
4. **Signature Android release non conforme au lancement.** Le fichier `android/app/build.gradle.kts` inspecté configure la release avec la signature debug ; une signature de production dédiée est nécessaire avant publication.
5. **Paiement Premium non démontré.** Le provider/UI ne remplace pas la validation d'achat serveur et le cycle d'abonnement.

### P1 — risques élevés à confirmer/corriger
- Révocation des refresh tokens stockée en mémoire dans le code inspecté : perte d'état possible au redémarrage et incohérence multi-instance.
- Rate limiting en mémoire : non partagé entre workers/instances.
- Confiance dans `X-Forwarded-For` à vérifier et limiter aux proxies de confiance.
- Configuration Sentry `send_default_pii=True` à examiner et minimiser.
- Classement vide.
- Synchronisation Flutter/backend et hydratation de tous les modèles à tester.
- Suppression de compte : vérifier la cascade de toutes les sous-collections et systèmes externes.
- Secrets, IAM, environnements et clés fournisseurs : vérifier sans jamais afficher ni modifier les secrets.

### P2 — améliorations produit à planifier après stabilisation
- Export/import bibliothèque.
- Recommandations personnalisées explicables.
- Notifications push configurables.
- Calendrier de sorties fiable.
- Accessibilité et internationalisation complètes.
- Tests de charge, mesures de performance et observabilité.
- Fonctions communautaires uniquement après étude produit, sécurité et modération.

## 9. Dépendances, comptes et autorisations

| Dépendance / service | Besoin | Statut de disponibilité |
|---|---|---|
| Firebase Auth / Firestore | Authentification, données, règles et index | Intégration repérée ; projet cible et production non vérifiés |
| Firebase Admin SDK / IAM | Écritures privilégiées serveur | Intégration repérée ; permissions minimales à auditer |
| TMDb | Catalogue films/séries, attribution, quotas | Intégration repérée ; clé/quotas/conditions à vérifier |
| AniList | Catalogue anime/manga et OAuth si requis | Intégration repérée ; quotas/permissions à vérifier |
| YouTube Data API v3 | Recherche et métadonnées vidéo | Proxy présent ; API activée, clé et quota à vérifier |
| FastAPI hosting / domaine HTTPS | API exploitable | Production non vérifiée |
| Redis | Rate limit, révocation et coordination distribuée | À confirmer/configurer si retenu dans l'architecture |
| PostgreSQL | Seulement si utilisé par les flux métier | Usage réel à confirmer ; ne pas ajouter par défaut |
| Sentry | Observabilité | Configuration repérée ; confidentialité et alertes à valider |
| Google Play Console | Publication Android, produits et test tracks | Compte et configuration non vérifiés |
| Keystore release | Signature AAB/APK | Signature de production non démontrée |
| RevenueCat ou Billing natif | Abonnements et achats intégrés | Non démontré ; décision produit requise |
| FCM | Notifications push | À intégrer/valider si inclus dans le périmètre de lancement |

Permissions Android : auditer le manifeste fusionné de release. N'ajouter que les permissions justifiées par une fonctionnalité effectivement retenue. Internet est nécessaire à l'application connectée ; notifications, photos, caméra et localisation doivent être conditionnelles et minimales.

Autorisations humaines : accès administrateur Firebase/Google Cloud, accès hébergement, Play Console et comptes fournisseurs. Toute modification de règles en production, secrets, facturation, données, déploiement ou publication requiert une autorisation explicite du propriétaire.

## 10. Plan d'action priorisé

### Étape 0 — Baseline et traçabilité
- Conserver ce rapport comme référence initiale.
- Créer un registre de contrôles avec identifiant, domaine, poids, statut, preuve, commit, environnement, date, propriétaire et prochaine action.
- Ne pas augmenter le score sur la base d'une déclaration ou d'une présence de code.

### Étape 1 — COLLECT STORY #14 : Firestore (P0)
- Achever la matrice collections/chemins/opérations/UID.
- Auditer les écritures Flutter et backend.
- Valider les champs autoritaires.
- Exécuter Rules Unit Testing/Emulator.
- Tester les opérations Admin SDK.
- Vérifier le projet et le déploiement cible.
- Clôturer uniquement après preuves complètes.

### Étape 2 — CI/CD et Android (P0)
- Télécharger les logs du run #230.
- Corriger la cause exacte de l'échec arm64.
- Examiner et corriger pip-audit sans mise à jour aveugle.
- Relancer les jobs sur un commit déterminé.
- Exécuter smoke test Android.
- Générer et vérifier AAB signé avec secrets de signature protégés.
- Vérifier checks obligatoires, reviews, conversations et protections de branche.

### Étape 3 — Sécurité backend (P1)
- Stockage distribué/persistant de révocation JWT.
- Rate limiting distribué et atomique.
- Proxy de confiance explicite.
- Minimisation PII Sentry et filtrage des logs.
- Audit authentification/autorisation de chaque endpoint.
- Tests de suppression complète du compte et de ses données.

### Étape 4 — Recette fonctionnelle
- Authentification, récupération de compte et session.
- Recherche, détails, sources externes et erreurs partielles.
- CRUD collection, favoris, statuts, notes, tags et pagination.
- Synchronisation multi-appareils et conflits.
- XP, niveaux, badges, streaks, quiz et classement.
- États UI chargement/vide/erreur et petits écrans.
- Tests sur appareils Android réels.

### Étape 5 — Exploitation et publication
- Vérifier environnement de production, HTTPS, secrets et IAM.
- Sauvegardes, restauration et rétention.
- Alertes, logs, métriques et procédure d'incident.
- Politique de confidentialité, conditions, Data Safety et suppression de compte.
- Tests internes Play, test fermé et critères de rollback.
- Ne publier qu'après validation du propriétaire.

### Étape 6 — Évolutions non bloquantes
- Paiements Premium si modèle commercial confirmé.
- Notifications et calendrier.
- Recommandations et assistant IA après estimation des coûts et risques.
- Communauté après design de confidentialité/modération.
- Import/export, accessibilité, langues et améliorations UX.

## 11. Règles de calcul du score de préparation

Le score global doit être calculé à partir d'une grille stable de contrôles pondérés, pas par moyenne subjective des écrans.

Pour chaque contrôle :
- **VALIDÉ :** poids complet si preuve actuelle et test réussi.
- **PARTIEL / ÉCHEC :** poids nul ou partiel uniquement si la grille définit explicitement un sous-critère indépendant.
- **ABSENT :** poids nul.
- **NON VÉRIFIÉ :** poids nul tant que la preuve manque.
- **BLOQUÉ :** poids nul, avec dépendance documentée.

Les contrôles P0 de sécurité, intégrité, signature et release sont des gates. Même si le score arithmétique augmente, l'état global reste **NON PRÊT POUR PRODUCTION** tant qu'un gate P0 échoue ou reste non vérifié.

Publier chaque évolution avec :
1. score initial : 42/100 (immuable) ;
2. score courant recalculé ;
3. date, commit et environnement ;
4. contrôles passés/échoués/absents/non vérifiés ;
5. preuves directes (run CI, test, fichier, logs, résultat de déploiement) ;
6. changements de pondération justifiés ;
7. blocages et actions suivantes.

## 12. Politique de changement et préservation

- Aucun changement de code, règle Firebase, secret, configuration de production, donnée, facturation ou déploiement sans autorisation.
- Aucune fusion des PR #15/#16 avant validation opérationnelle de #14.
- Ne pas contourner les protections GitHub.
- Ne pas approuver au nom du propriétaire.
- Ne pas fermer une issue sans autorisation.
- Ne pas déclarer une tâche Jules lancée sans confirmation explicite, commit, PR ou preuve vérifiable.
- Préserver architecture, fonctionnalités, données et historique.
- Pour toute modification autorisée : diff relu, tests exécutés, CI verte, reviews/conversations résolues, branche à jour et contrôle post-merge.

## 13. Conclusion de référence

Au 14 décembre 2026, Collect Story présente un socle Flutter/FastAPI/Firebase et plusieurs fonctionnalités substantielles. Il n'est pas démontré prêt pour la production. Les blocages immédiats sont la validation opérationnelle de Firestore #14, les échecs CI du run #230, la signature Android release et l'absence de preuve d'une chaîne complète de monétisation Premium si celle-ci fait partie du lancement.

**Décision initiale : poursuivre la stabilisation et la sécurisation ; ne pas lancer de publication publique.**

Ce rapport est un instantané historique. Toute évolution doit être étayée par des preuves nouvelles ; aucune valeur de maturité ne doit être modifiée automatiquement.
