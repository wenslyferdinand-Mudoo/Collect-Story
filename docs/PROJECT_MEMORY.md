# Collect Story — Mémoire technique permanente

> Registre de référence du projet. Cette mémoire est versionnée dans Git et doit être consultée avant tout audit, diagnostic, amélioration ou décision technique.
>
> **Dépôt :** https://github.com/wenslyferdinand-Mudoo/Collect-Story  
> **Langue de travail :** français  
> **Principe :** AUDITER → STABILISER → SÉCURISER → TESTER → VALIDER → AMÉLIORER.

## 1. Règles de tenue de la mémoire

1. Consulter ce document et l'historique GitHub associé avant chaque nouvel audit ou modification.
2. Après chaque audit, amélioration, correction ou incident, ajouter une entrée datée dans le journal ci-dessous et un commentaire dans l'issue de suivi dédiée.
3. Chaque entrée doit distinguer les faits confirmés, les validations exécutées, les hypothèses, les problèmes, les éléments non vérifiés et les décisions.
4. Chaque constat technique doit inclure une preuve : chemin de fichier, lignes ou commit, issue/PR, run CI, résultat de test ou lien GitHub.
5. Ne jamais déclarer un test exécuté s'il ne l'a pas été. Ne jamais déclarer un contrôle VALIDÉ sans preuve reproductible.
6. Conserver les anciennes entrées. Corriger une erreur par une nouvelle entrée qui référence explicitement l'entrée précédente.
7. Documenter les changements avec : auteur ou acteur vérifiable, date/heure/fuseau, branche, commit, fichiers, motif, impact, tests et résultat.
8. Une mention d'un agent (dont Google Labs Jules) ne prouve pas qu'il a démarré. Exiger une confirmation, un commit, une PR ou un résultat vérifiable.
9. Ne pas exposer de secrets, jetons, clés privées, données personnelles ou informations sensibles dans ce document ou dans les commentaires GitHub.
10. Cette mémoire ne remplace ni les tests, ni les reviews, ni les protections GitHub, ni la preuve de l'état de production.

## 2. Statuts normalisés

- **CONFIRMÉ** : constat soutenu directement par une preuve consultée.
- **VALIDÉ** : critères d'acceptation démontrés par des tests ou contrôles réellement exécutés.
- **EN COURS** : activité en cours et vérifiable.
- **BLOQUÉ** : dépendance ou problème empêchant de progresser.
- **NON VÉRIFIÉ** : preuve insuffisante ou contrôle non exécuté.
- **FAIL / PASS / PENDING / ABSENT** : résultats CI tels que publiés par GitHub.

## 3. Identité et périmètre produit

Collect Story est une application culturelle de découverte et de suivi de contenus, organisée autour de quatre piliers :
- Découverte de contenus culturels.
- Bibliothèque personnelle.
- Intelligence et recommandations.
- Progression et gamification.

La stack connue à revérifier dans le code avant toute affirmation : Flutter/Dart, Riverpod, GoRouter, Dio, Firebase Authentication, Cloud Firestore, FastAPI, TMDb, AniList, YouTube Data API et Sentry.

## 4. Priorités et garde-fous permanents

### Priorité P0 — Issue #14 : sécurité Firestore
Vérifier et documenter :
- Le fichier de règles sélectionné par la configuration Firebase et, séparément, l'état réellement déployé.
- La divergence éventuelle entre `firestore.rules` et `backend/firestore.rules`, ainsi que tous les scripts qui pourraient utiliser le second.
- L'allowlist des champs modifiables du profil.
- L'interdiction des écritures client sur XP, niveau, badges, streak, Premium et autres données autoritaires.
- L'isolation entre utilisateurs, les chemins racine et sous-collections.
- Les tests Firebase Emulator / Rules Unit Testing.
- Les écritures Admin SDK et les flux backend correspondants.

### PR #15 / #16 / #18 / #19 et futures PR de sécurité
Ne jamais fusionner une PR liée à la sécurité avant validation opérationnelle complète de #14 et revue des critères de fusion. Ne jamais approuver au nom du propriétaire, contourner une protection ou fusionner sans autorisation explicite. Après toute fusion autorisée, vérifier le commit sur `main` et les contrôles post-merge.

### Préservation
Ne pas modifier code, règles Firebase, secrets, production ou données sans autorisation. Ne pas supprimer de données, fermer d'issue ou supprimer de branche sans autorisation et nécessité démontrée. Préserver l'architecture et les fonctionnalités existantes.

## 5. État de référence initial — 11 décembre 2026

> Cette section constitue un instantané historique établi lors de l'audit du 11 décembre 2026. Elle doit être revalidée lors de chaque reprise.

### Dépôt et branche
- Dépôt : `wenslyferdinand-Mudoo/Collect-Story`.
- Branche `main` observée au commit `2229ec4423660360d692baec289b97b934130a69`.
- Branche d'audit créée : `fix/audit-complet-20261211`.
- Lors de la vérification, la branche d'audit et `main` pointaient sur le même commit ; aucun changement n'avait été commité sur la branche d'audit.
- Cet état est un relevé daté, pas une affirmation sur l'état actuel futur du dépôt.

### Issue et PR
- Issue #14 : ouverte au moment de l'audit ; validation opérationnelle non acquise.
- PR #18 : ouverte en brouillon au moment de l'audit ; concerne `firestore.rules` et `tests/firestore.rules.test.js`.
- PR #19 : ouverte en brouillon au moment de l'audit ; migration de la progression/gamification vers FastAPI / Firebase Admin SDK.
- PR #15 avait été fusionnée antérieurement ; PR #16 avait été fermée sans fusion selon l'historique précédemment consulté. Revalider ces états au prochain audit.
- Aucune PR #18 ou #19 ne doit être fusionnée avant validation opérationnelle de #14.

### Sécurité Firestore — constats initiaux
- **CONFIRMÉ :** `firebase.json` sélectionne le fichier racine `firestore.rules`.
- **CONFIRMÉ :** `firestore.rules` et `backend/firestore.rules` divergent. Les consommateurs réels du fichier backend restent à identifier.
- **CONFIRMÉ :** les règles racine inspectées interdisent la suppression directe du document utilisateur.
- **RISQUE CONFIRMÉ dans la branche PR #19 :** `AuthRepositoryImpl.deleteAccount()` appelle `FirestoreUserService.deleteUserDoc(uid)`, intercepte l'échec Firestore puis continue la suppression Firebase Auth. Le document utilisateur peut rester orphelin. Le flux complet et son correctif sûr restent à analyser.
- **NON VÉRIFIÉ :** état réellement déployé des règles sur Firebase ; aucun accès probant à la configuration/projet de production n'a été établi.
- **NON VÉRIFIÉ :** fonctionnement réel des écritures Admin SDK et validation intégrale de tous les chemins.
- **NON VALIDÉ :** suite Firebase Emulator.

### CI/CD — constats initiaux
- **CONFIRMÉ :** le workflow `.github/workflows/ci.yml` de `main` contient des commandes neutralisées par `|| true`, notamment dans les contrôles de formatage/lint/mypy/pytest observés.
- **CONFIRMÉ :** run GitHub Actions #71 (ID `48611010137`) : quatre jobs en échec — Backend lint + pytest, Firestore rules emulator tests, Flutter analyze + test, Secret scan.
- **BLOQUÉ / NON VÉRIFIÉ :** détails des erreurs du run #71 ; les journaux détaillés n'étaient pas accessibles via l'intégration au moment de l'audit.
- **NON EXÉCUTÉ :** tests locaux Flutter, Python et Emulator.

### Google Labs Jules
- **NON VÉRIFIÉ :** aucune preuve suffisante d'un déclenchement de la tâche Jules spécifique à #14. Formulation à conserver en l'absence de preuve : « Déclenchement de la tâche Jules non démontré. »

## 6. Journal chronologique des audits et améliorations

### 2026-12-11 — Initialisation de la mémoire permanente
- **Type :** documentation / gouvernance projet.
- **Acteur :** assistant ChatGPT via intégration GitHub.
- **Commit de création :** `4651a191076a7ba1e380ef457c56a94fabf70344`.
- **Branche :** `fix/audit-complet-20261211`.
- **Périmètre :** création du registre central et définition du protocole de mise à jour.
- **Résultat :** fichier `docs/PROJECT_MEMORY.md` créé et confirmé par le commit GitHub ci-dessus (151 lignes ajoutées dans le commit initial).
- **Code applicatif modifié :** non.
- **Règles Firebase ou production modifiées :** non.
- **Tests :** non applicables à cette création documentaire.
- **Prochaine étape :** poursuivre l'audit #14 à partir des preuves CI détaillées et de la matrice complète des chemins Firestore.

## 7. Modèle obligatoire pour chaque nouvelle entrée

Pour chaque nouvel audit, amélioration, correction ou incident, ajouter une section selon ce modèle :

```markdown
### AAAA-MM-JJ HH:MM UTC±HH:MM — Titre de l'événement
- **Type :** audit / amélioration / correction / incident / décision / release.
- **Acteur :** personne ou agent dont l'activité est prouvée.
- **Issue / PR :** liens GitHub.
- **Branche / commit :** noms et SHA exacts.
- **Fichiers concernés :** chemins et lignes si disponibles.
- **Constats CONFIRMÉS :** faits et preuves.
- **Validations VALIDÉES :** commandes/tests réellement exécutés, résultats et liens.
- **Problèmes détectés :** gravité, impact, preuve et état.
- **Éléments NON VÉRIFIÉS / BLOQUÉS :** raisons précises.
- **Décision :** acceptée / rejetée / en attente, avec justification.
- **Actions réalisées :** uniquement les opérations effectivement terminées.
- **Actions restantes :** responsable, priorité et dépendances.
- **Impact sur l'architecture, la sécurité et les données :** explicite.
```

## 8. Protocole de commentaire GitHub

Après chaque audit ou amélioration, publier un commentaire dans l'issue de suivi de la mémoire :
- Résumé de l'activité et horodatage.
- Liens vers commits, PR, issues et workflows.
- Ce qui est correct et démontré.
- Problèmes détectés avec gravité et preuves.
- Tests exécutés et résultats.
- Ce qui reste non vérifié ou bloqué.
- Prochaine action recommandée.

Les commentaires doivent être factuels, non redondants et ne jamais annoncer une opération avant sa réussite.

## 9. Liens de référence

- Dépôt : https://github.com/wenslyferdinand-Mudoo/Collect-Story
- Issue #14 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/issues/14
- PR #18 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/18
- PR #19 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/19
- GitHub Actions : https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions

---
**Règle finale :** cette mémoire est un registre d'observations prouvées, pas un substitut à la validation technique. Toute donnée périmée doit être recontrôlée avant d'être utilisée comme état courant.


### 2026-12-11 10:45 UTC-05:00 — Revue initiale de la PR #21
- **Type :** revue documentaire / contrôle préalable à intégration.
- **Acteur :** assistant ChatGPT via intégration GitHub.
- **Issue / PR :** [PR #21](https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/21) ; [issue #20](https://github.com/wenslyferdinand-Mudoo/Collect-Story/issues/20).
- **Branche / commit inspecté :** `fix/audit-complet-20261211` / `4651a191076a7ba1e380ef457c56a94fabf70344`.
- **Fichier concerné :** `docs/PROJECT_MEMORY.md`.
- **Constats CONFIRMÉS :** PR #21 est ouverte en brouillon, cible `main`, avec un seul fichier documentaire ajouté (151 insertions, aucune suppression). La branche est en avance d'un commit et n'est pas en retard sur `main` au moment du contrôle. Aucun commentaire, aucune review et aucun thread de revue n'étaient enregistrés.
- **Corrections documentaires :** correction de la coquille sur le nom de branche `main` et remplacement des mentions provisoires du commit de création par le SHA vérifié.
- **CI :** run #72 (ID `48732790165`) associé au commit de la PR : FAIL. Les quatre jobs rapportés en échec sont Flutter analyze + test, Backend lint + pytest, Firestore rules emulator tests et Secret scan. Les journaux détaillés des jobs n'ont pas pu être récupérés (réponse GitHub 404 BlobNotFound) ; les causes précises restent NON VÉRIFIÉES.
- **Validations VALIDÉES :** contrôle du diff et comparaison de branche uniquement. Aucun test applicatif, Emulator ou test documentaire automatisé n'a été exécuté.
- **Problèmes / blocages :** CI rouge ; logs détaillés indisponibles ; PR encore en brouillon ; approbation indépendante requise si les protections du dépôt l'exigent.
- **Décision :** intégration à `main` différée. Aucun contournement de protection et aucune approbation au nom du propriétaire.
- **Actions réalisées :** corrections du seul document de mémoire sur la branche de la PR ; aucun code applicatif, aucune règle Firebase, aucun secret ni environnement de production modifié.
- **Actions restantes :** contrôler le nouveau commit et ses checks, obtenir les reviews requises, vérifier l'absence de conversations bloquantes et confirmer les protections avant toute intégration.
- **Impact sur l'architecture, la sécurité et les données :** aucun impact applicatif ou production ; documentation uniquement.


### 2026-12-11 10:46 UTC-05:00 — Passage de la PR #21 en revue
- **Type :** gouvernance de pull request / suivi CI.
- **Acteur :** assistant ChatGPT via intégration GitHub.
- **Issue / PR :** [PR #21](https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/21) ; [issue #20](https://github.com/wenslyferdinand-Mudoo/Collect-Story/issues/20).
- **Branche / commit contrôlé :** `fix/audit-complet-20261211` / `03645d982f4a75a36c55fedaa82c754926e368b8`.
- **Constats CONFIRMÉS :** PR #21 passée de brouillon à ouverte pour revue. Elle reste non fusionnée et cible `main`. Aucun reviewer demandé, aucune review et aucun thread de revue n'étaient enregistrés au dernier contrôle.
- **CI :** run #73 (ID `48817168970`) : FAIL sur les quatre jobs — Backend lint + pytest, Firestore rules emulator tests, Secret scan et Flutter analyze + test. L'API de récupération des étapes a renvoyé des listes vides ; les causes précises restent NON VÉRIFIÉES.
- **Statut de fusion :** non autorisée à ce stade. La PR ne possède pas de validation CI verte et les reviews requises ne sont pas démontrées. Le statut GitHub `mergeable` était `true`, ce qui indique seulement l'absence de conflit détecté à cet instant ; cela ne remplace pas les checks ni les reviews.
- **Validations VALIDÉES :** état PR, SHA de tête, diff documentaire, comparaison avec `main`, jobs CI et absence de reviews vérifiés via GitHub.
- **Actions réalisées :** passage de la PR en état « prête pour revue ». Aucun code applicatif, aucune règle Firebase, aucun secret ni environnement de production modifié.
- **Actions restantes :** obtenir une revue indépendante, comprendre/résoudre les quatre échecs CI, puis recontrôler checks, conversations, protections et branche avant toute intégration.
- **Impact :** documentation et gouvernance uniquement ; aucune modification applicative ou production.


---

### 2026-12-15 — Mise à jour de suivi : Lot 3 et LOT 4A

- **Type :** journal de progression technique, sécurité, CI et gouvernance.
- **Acteur :** assistant ChatGPT via intégration GitHub ; actions GitHub vérifiées dans cette conversation.
- **Dépôt :** `wenslyferdinand-Mudoo/Collect-Story`.
- **Branche de travail sécurité :** `fix/security-hardening-batch-1`.
- **Issue prioritaire :** [#14 — sécurité des écritures Firestore](https://github.com/wenslyferdinand-Mudoo/Collect-Story/issues/14), toujours ouverte.

#### Lot 3 — VALIDÉ côté CI

- **PR :** [#32](https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/32), Draft, non fusionnée.
- **Commit :** `04d6f48ceb1301e6981136f02f7f298aeee2c707).
- **Fichier du cinquième commit :** `tests/firestore.rules.test.js) uniquement.
- **Couverture :** profil historique initialisé via `withSecurityRulesDisabled) ; update du propriétaire `legacy) sans toucher `favoriteGenres) ; refus de modification par `alice) ; purge vers `[]) ; refus de transition vers une liste non vide ; transition effective vers `[]) dans un update multi-champs.
- **CI :** run [#241](https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49463882505), 5/5 jobs PASS ; Firestore Emulator 19/19.
- **Limite :** Emulator uniquement ; déploiement des règles en production non vérifié.

#### LOT 4A — Sujet 1 Sentry — VALIDÉ côté CI

- **Commit :** `49b989427a38dcf080b8b6ce8ceb75808a824534).
- **Fichiers :** `backend/main.py), `backend/test_sentry_privacy.py).
- **Implémentation :** `send_default_pii=False) ; `before_send) retire les en-têtes sensibles et équivalents, les corps de requête et les champs IP pris en charge par le filtre.
- **Tests :** deux tests dédiés.
- **CI :** run [#242](https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49464534531), cinq jobs PASS. Suites : Firestore 19 réussis ; Flutter 10 réussis ; account deletion 3 réussis ; backend 56 réussis et 3 ignorés. Total des tests recensés : 88 réussis, 0 échec, 3 ignorés.
- **Réserve :** le test du callback confirme les champs ciblés par son fixture ; il ne constitue pas une preuve de configuration Sentry effective en production.

#### LOT 4A — Sujet 2 dépendances — BLOQUÉ

- La sortie d'installation Backend du run #241 montre `google-cloud-firestore 2.34.3) avec `firebase-admin 6.2.0). La commande `pip freeze) n'a pas été explicitement exécutée ; ne pas présenter ce relevé comme son résultat.
- Version candidate à épingler : `google-cloud-firestore==2.34.3), à confirmer lors de la modification et de la CI.
- `package-lock.json) absent. Tentative `npm install --package-lock-only --ignore-scripts --no-audit --no-fund) interrompue par délai maximal de 120 secondes ; aucun lockfile généré.
- Aucun pin Python, lockfile npm ou changement workflow sujet 2 n'a été commis. `npm ci) non exécuté. Arrêt conformément à la consigne ; aucun fallback silencieux.

#### LOT 4A — Sujet 3 CI — NON COMMENCÉ

- Aucun changement de `.github/workflows/ci.yml).
- Flake8 et dart format n'ont pas encore été rendus bloquants.
- Mypy conservé sans changement. Run #242 : 84 erreurs rapportées dans quatre fichiers ; le relevé historique de 63 erreurs est dépassé par cette observation. Ne pas modifier Mypy hors autorisation.
- Flutter 3.50.3 observé ; `--enforce-lockfile) est supporté par Pub, mais la commande n'a pas encore été ajoutée.

#### Risques et suivis

- Redis réel : NON VÉRIFIÉ.
- IP des proxies Render : NON VÉRIFIÉES.
- Image Docker : non construite dans la CI examinée.
- PR #30 : run [#232](https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49418696416) PASS ; vérification de la base Firestore `default) en production non faite.
- PR #31 : ouverte, empilée sur #30 ; aucun run associé au SHA observé retourné au contrôle, CI du HEAD NON VÉRIFIÉE.
- PR #24 : run #230 FAIL ; contrôles Android de publication non validés.
- Issue #14 toujours ouverte ; validation opérationnelle globale non acquise.
- Google Labs Jules : « Déclenchement de la tâche Jules non démontré. »

#### Gouvernance et prochaines étapes

- `main) n'a pas été modifiée par les commits de lot 3 et LOT 4A.
- Aucune fusion, aucun force-push, aucun déploiement, aucune modification de secrets.
- LOT 4A arrêté après le sujet 1 ; sujet 2 BLOQUÉ, sujet 3 NON COMMENCÉ.
- Prochaine action : rétablir un environnement de résolution npm, générer un lockfile réel, vérifier `npm ci), puis attendre le feu vert CI avant de poursuivre.


#### Résultat CI des mises à jour documentaires

- Le commit de ce registre `9c83dd359401b3377fcca17084d8707b3ef7c301` a été contrôlé par le run [#244](https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49465228059) : 5/5 jobs PASS.
- Le commit du plan de perfectionnement `512eb668a9de6e44d6d33504b04150c266dda704` a été contrôlé par le run [#243](https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49465224115) : 5/5 jobs PASS.
- Cette réussite CI porte sur les commits documentaires et ne démontre pas le déploiement en production des règles Firestore.

### 2027-01-01 — Lot A : contrat XP serveur (candidat en branche)

- Autorisation du propriétaire à 21 h 31 (Haïti) après audit en lecture seule.
- Base vérifiée : `360fe0b491bc1aa0c1c1b791d2190c67fff67cd7` ; #34 conservée séparément.
- Référence : [contrat serveur de collection v1](COLLECTION_CONTRACT_V1.md).
- Le barème 0/10/12 est appliqué à l'état persisté. Les clés historiques
  d'événements restent stables ; les récompenses existantes ne sont pas
  recalculées et les bonus de métadonnées sont protégés par transaction.
- La wishlist ne déclenche pas la progression via les routes collection.
  Compatibilité du champ memoryTag canonique (chaîne) et historique (liste).
- Validation locale : 14 contrôles HTTP de contrat et deux tests de
  transactions réelles sur émulateur isolé (demo, boucle locale, pas de
  Firebase réel) ont réussi. Le test initial a reproduit six échecs de
  conformité sur neuf cas. L'ancienne CI smoke #34 est un faux vert connu ;
  ni le lot A ni la CI historique ne valide une release.
- Aucune fusion, règle Firebase publiée, migration, utilisation de données
  réelles, modification Android Native ou dépense. #14 demeure ouverte.

Validation consolidée du lot A : 52 tests pytest réussis avec 5 ignorés
(3 Auth/Firestore Emulator historiques et 2 tests opt-in du lot A). Les
2 tests opt-in ont été exécutés séparément avec succès sur Firestore Emulator
1.19.8, projet demo et base nommée `default`. Quatre contrôles HTTP locaux
historiques également reproduits avec vérification explicite de leurs retours.
Flake8 complet app/main : succès. Mypy historique : 62 erreurs sur la base,
62 sur le candidat, comparaison normalisée : aucune nouvelle erreur.
Aucune activation de workflow ni recette sur appareil revendiquée.

### 2027-01-01 — Lot C : sécurité des limites de requêtes
- Parent : lot A `d0919c1308c72e3e93f90370649b3e9328b4a419`. Le middleware ancien lisait directement X-Forwarded-For, permettant de changer de compartiment de quota ; une exception HTTP levée dans un middleware externe produisait 500 au lieu de 429. Deux défauts reproduits en ASGI local.
- Correctif : identité réseau issue de l'ASGI ; réponse 429 JSON avec Retry-After, headers de sécurité, CORS et identifiant de requête ; fenêtre glissante monotone, expiration des compartiments, maximum 4096 clients par processus et refus des nouveaux compartiments lorsqu'ils sont tous actifs. Les vérifications de santé restent disponibles. Les préflights CORS autorisés ne déclenchent pas la vérification Firebase.
- Validation : 6/6 tests ciblés ASGI, suite backend 62 réussis/5 tests optionnels sautés, lint flake8 réussi. Mypy historique reste non vert (63 diagnostics en 6 fichiers, aucun dans middleware.py). Aucun réseau tiers ou données réelles.
- Limites : protection par processus uniquement ; quota distribué, configuration de confiance du proxy ASGI/serveur et réelle charge multi-instance à tester avant production. Ne jamais faire confiance à tous les proxies (`*`). Si aucun proxy n'est reconnu, limiter selon l'adresse du proxy au lieu de permettre un contournement. Aucun déploiement ou changement Firebase.

### 2027-01-01 — Lot D1 : identité Firebase et sécurité des jetons
- Parent : lot C `d5e6f0410fb32fdab7c0b0d61d4a20183bd29bce`. Reproductions : SDK invalid token renvoyait une erreur interne (mauvaises classes d'exceptions), vérification de révocation non demandée, refresh signé sans JTI admis, échange après disparition du compte, JWT d'accès valable après révocation Firebase. Cinq tests rouges devenus verts.
- Correction : classes réelles Firebase Admin 6.2.0, `check_revoked=True`, validation compte actif et ancrage à l'heure d'émission du token Firebase sur l'échange/access/refresh, JTI et claims obligatoires, propagation de l'ancrage lors de la rotation, rejet du refresh d'un autre compte lors du logout. Les anciens JWT sans ancrage doivent être renouvelés par un nouvel échange Firebase (compatibilité Flutter à recetter).
- Garde admin : seul le claim booléen signé top-level d'un token Firebase permet ce privilège. Les accès JWT backend restent refusés sur les routes exclusivement Firebase.
- Tests : 10 contrôles auth ciblés + quatre anciens contrôles HTTP convertis de retours booléens silencieux en assertions ASGI ; suite backend 72 réussis, 5 tests optionnels sautés ; flake8 réussi. Les mocks Firebase sont synthétiques, aucun compte réel ni réseau tiers.
- Limites : la révocation/rotation JTI est encore en mémoire dans ce lot, à remplacer par un registre transactionnel persistant. Recette Firebase Auth Emulator/Flutter et validation de production non effectuées. Aucun déploiement, changement Firestore réel, fusion ou dépense.

### 2027-01-01 — Lot D2 : rotation persistante et révocation des sessions
- Parent : D1 `e47549129900acf5712877e3d66e02320c345f6a`. Le registre JTI en RAM ne survivait ni aux redémarrages ni aux différents workers. Remplacé par une session Firestore par connexion, sous `users/{uid}/authSessions/{sid}` avec SID aléatoire et empreinte SHA-256 du JTI courant ; aucun JWT brut stocké.
- Rotation compare-and-set transactionnelle : vérifie l'état non révoqué, l'ancrage Firebase et l'expiration avant de remplacer l'empreinte. Les JWT d'accès vérifient aussi la session persistée, le logout la révoque, le live account Firebase reste exigé. Indisponibilité du stockage : 503 sans nouvelle session émise. Le cascade delete récursif existant couvre les sessions. Règles candidates explicitement interdites aux clients, propriétaire compris.
- **VALIDÉ en émulateur Firestore local** : 4 refresh concurrents, 1 succès/3 refus ; rejet du replay dans une nouvelle application ASGI ; accès valide avant logout, refus après ; opération récursive de suppression sur données synthétiques ; indisponibilité stockage refusée 503. Suite backend avec deux suites Firestore optionnelles activées : 76 réussis / 3 tests Auth+Firestore sautés. Lint réussi.
- **VALIDÉ règles isolées** : 10/10 Node (Firebase 11.10.0, rules-unit-testing 4.0.1). Propriétaire, tiers et anonyme ne peuvent ni lire/lister ni créer/modifier/supprimer les enregistrements de session. Ces tests portent sur la base d'émulateur sélectionnée par rules-unit-testing ; backend transactionnel testé sur base nommée `default`. Aucun service réel ni donnée réelle touchés.
- Limites : pas de recette Firebase Auth Emulator réelle, pas de validation Flutter de l'échange et reprise, ni quota de lecture hébergé. Anciens JWT dépourvus de SID/ancrage nécessitent une réauthentification. Politique de purge des sessions expirées/révoquées à concevoir sans TTL payant ; pas de stockage créé en production.
- CI candidate : réutilisation du job émulateurs existant pour déclencher les tests transactionnels collections/sessions avec leurs flags. YAML analysé, aucun run distant lancé ; intégration complète sous GitHub Actions non vérifiée.

### 2027-01-01 — Lot E : stabilisation Flutter, sessions et toolchain
- Parent : D2 `2890197729c6c7b61dda335f9a238f617c85e919`. Le test reproduit trois rotations concurrentes pour trois retours 401. Le backend D2 impose désormais un refresh à usage unique : sans correction client, ces courses invalident des sessions.
- Correction ciblée : un Dio partagé pour les services backend, une rotation single-flight par jeton d'accès rejeté, un seul rejeu, exclusion des routes d'échange/refresh et des routes Firebase-only, validation stricte de la réponse, protection d'origine et conservation des jetons sur indisponibilité temporaire. Le stockage est sérialisé entre instances ; compare-and-set empêche une réponse tardive d'annuler un logout ou de remplacer une autre connexion. La suppression de compte comprend les réponses API `error` et `detail`.
- **VALIDÉ Flutter réel local** : 12 nouveaux contrôles (concurrence, 401, panne, réponse invalide, logout/changement de compte, protection d'origine, Firebase-only, migration et CAS), suite 22/22 réussie, analyse 0 erreur/0 avertissement et 131 informations. Aucun compte, serveur, appareil ou API tiers réel utilisé.
- Toolchain Flutter 3.50.3 / Dart 3.14.3 comme PR #34 (archive officielle SHA-256 `2e33e549e2dc61593bad95296ca55da2bae072c2d84e9c010d80a982037364ce`). Les 287 archives des locks SDK/main/#34 ont été vérifiées par SHA-256. Ancien lock incompatible avec flutter_test/vector_math ; résolu hors ligne conservant les dépendances directes de pubspec, 8 changements de graphe (six versions SDK compatibles, listen ajouté transitivement, entrée flutter_dotenv obsolète retirée ; aucune importation). Verrou reproduit en mode `--enforce-lockfile`, workflow candidat épinglé à 3.50.3.
- Limites : les anciens tokens sans SID/ancrage nécessitent nouvel échange Firebase (déconnexion/reconnexion selon UX). Stockage sérialisé au niveau processus, crash entre écritures non simulé sur appareil. Pas de build APK ni de recette Android physique. PR #34 distincte : consolidation ciblée encore nécessaire, ne pas fusionner aveuglément.
- Contre-analyse de main exact (copie, même SDK et lock compatible) : 132 informations, contre 131 candidat ; aucune nouvelle erreur ou avertissement.
