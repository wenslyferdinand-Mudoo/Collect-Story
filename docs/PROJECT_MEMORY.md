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


---

### 2026-12-27 — QA sur Samsung S9+ et début de parité avec `collect-story-android`

- **Type :** journal de correction et d'alignement fonctionnel.
- **Acteur :** Devin (agent CLI), à la demande du propriétaire.
- **Branche :** `local/integration` (locale, **non poussée**). Elle intègre les PR #30, #31, #32 et #24 pour test ; aucune n'est fusionnée dans `main`.
- **Référence fonctionnelle :** dépôt `collect-story-android` (Kotlin/Compose).

#### CONFIRMÉ — corrections commitées
- `2804f06` : retry après 401 Firebase, réinitialisation du filtre de collection, titre et état vide des ajouts récents, `/videos` en 503.
- `6fa4163` : outillage local, heap Gradle ramené à 4 Go.
- `9f0dc01` : écran d'ajout (édition, recommandations, favori, « À regarder ») ; insights (Collection Score à 4 piliers, 4 objectifs, progression des badges, `streak_7`).

#### Vérifications exécutées
- Backend `pytest` : 58 réussis, 3 ignorés (avant les commits du jour, code backend inchangé depuis).
- Règles Firestore (émulateur) : 21/21.
- `flutter analyze` sur `9f0dc01` : aucune erreur ni warning, remarques de niveau info uniquement.

#### NON VÉRIFIÉ / EN COURS
- Build APK debug et essai sur appareil de `9f0dc01` : **EN COURS**.
- Le mode édition est branché sur la route, mais aucun écran ne l'ouvre encore.

#### Écarts restants avec la référence
Liste/édition/suppression de la collection ; accès au Quiz et Quiz Hub ; badges réels ; accueil (progression, watchlist, filtre genre) ; profil et tableau de bord ; catalogue hors ligne.

#### BLOQUÉ / décisions attendues
- PR #24 : signature release non configurée, `pip-audit` et validation du workflow en échec.
- Fusion de toute PR : autorisation explicite du propriétaire requise (#33 est la première candidate, checks verts).

---

### 2026-12-28 — Premier APK debug construit et lancé sur S9+ ; parité liste Collection

- **Type :** journal d'avancement et de validation appareil.
- **Acteur :** Devin (agent CLI), à la demande du propriétaire.
- **Branche :** `local/integration` (locale, **non poussée**).

#### CONFIRMÉ — commits du jour
- `e68c6d5` : backend — `recommendation` conservé dans `CollectionItemUpdate`/`CollectionItemIn` (les recommandations n'étaient plus perdues à la mise à jour ; 5 tests backend ajoutés).
- `8ae45ea` : liste de collection en parité Kotlin — section « Titres », bascule grille/éditorial, cartes collections intelligentes filtrantes, modifier/supprimer par tuile ; correction `copyWith` (filtre réinitialisable), normalisation `updateCollection` ; `EnvConfig.fastApiBaseUrl` = `http://localhost:8000` en debug (prod inchangée).

#### Vérifications exécutées
- `flutter build apk --debug` : **réussi** (~11:40) après résolution des blocages hôte — verrous Gradle corrompus, daemon Kotlin tué sous le build, saturation du commit mémoire (daemons Java de l'IDE ~5,6 Go), disque plein (0 → 12 puis 4 Go libres), panne DNS transitoire.
- `adb install -r` + lancement sur Samsung S9+ (`4845304e564f3098`) : auth OK → `/home`, zéro crash.
- `flutter analyze` sur les fichiers parité : aucune erreur ni warning.
- Backend `pytest` : 63 réussis, 3 ignorés.

#### CORRIGÉ EN VOL (dans le même build)
- APK sans `dart-define` appelait `api.collectstory.app` (DNS échoué) → défaut debug `localhost` + flag `PHYSICAL_DEVICE` conservé ; rebuild lancé avec `--dart-define=PHYSICAL_DEVICE=true`.

#### NON VÉRIFIÉ / EN COURS
- Validation visuelle de la liste Collection par le propriétaire (grille/liste, filtres smart, suppression).
- Analyse des écarts restants (quiz, media, search, profil, home, premium) — inventaire sous-agent en cours.

#### BLOQUÉ / décisions attendues
- Inchangé : PR #24 bloquée (signature release, pip-audit, workflow) ; fusion de toute PR soumise à autorisation explicite.

---

### 2026-12-28 (soir) — Quiz Studio, badges réels, rail personnel et filtres Collection

- **Type :** journal d'avancement et d'alignement fonctionnel.
- **Acteur :** Devin (agent CLI), à la demande du propriétaire.
- **Branche :** `local/integration` (locale, **non poussée**).

#### CONFIRMÉ — commits du jour
- `f36875b` : **Quiz Studio complet** en parité Kotlin —
  - Backend : `GET /quiz/available` enrichi (catégorie, difficulté, durée, poster), nouveau `GET /quiz/history`, `complete_verified_quiz` retourne `question_results` + `max_combo` persistés dans `userQuizResults`.
  - Seed : `backend/scripts/seed_quizzes.py` — **15 quiz / 75 questions importés dans Firestore** (catalogue Kotlin converti, `correct_answer` conservé côté serveur uniquement).
  - Flutter : `/quiz` hub (KPIs Joués/Précision/Parfaits/XP, filtres par type, badges de record), `QuizScreen` réécrit (barre segmentée, chip difficulté, chrono, anneau de score, grades Kotlin, correction détaillée, rejouer), bouton « Lancer le Quiz » sur la fiche média, carte « Quiz Studio » dans l'onglet Statistiques.

#### En cours de validation (APK en test sur S9+)
- `BadgesScreen` réelle : grille 2 colonnes connectée aux badges backend (remplace les 12 tuiles factices), filtres de l'onglet Badges fonctionnels, « Voir tous » / « Vue grille » → `/badges`.
- Accueil : `_ProgressionStrip` (niveau, XP restant, CTA Quiz) et `_PersonalRail` (« À voir bientôt » watchlist ou « Récemment ajoutés ») — parité `ProgressionEditorialStrip` + rail personnel Kotlin.
- Collection : sheet d'actions par item (`⋮` → watchlist, rewatch +5 XP serveur, favori, modifier, quiz, partage, supprimer).
- Collection : filtres Kotlin complets — SmartFilter `watched`/`custom`/`abandoned` ajoutés, lignes de progression cliquables, filtre par genre (cartes genre tapables), tri `Année`, `isAbandoned`/`isWatched`/`isToWatch` et `numericRating` (note utilisateur prioritaire) en parité.
- Backend : `+5 XP` par rewatch incrémenté (idempotent, événement `collection_rewatch:{item}:{n}`).

#### Vérifications exécutées
- Backend `pytest` : 63 réussis, 3 ignorés.
- `flutter analyze` (collection + gamification + discovery) : 0 erreur.
- APK rebuild + install + relance sur S9+ : OK, backend joignable (200 sur les endpoints collection/gamification/quiz).

#### NON VÉRIFIÉ / EN COURS
- Validation visuelle du Quiz (hub → gameplay → résultat → correction) sur le S9+.
- Écarts restants : profil données réelles, paramètres (sauvegarde/export), rails classés accueil, catalogue hors ligne.

#### BLOQUÉ / décisions attendues
- Inchangé : PR #24 bloquée ; toute fusion nécessite l'autorisation du propriétaire (#33 candidate, checks verts).
- Clé TMDB absente du `.env` backend → `/content/trending` et `/content/top-rated` en 503 (attendu).

### 2026-12-28 (suite) — Profil réel et rail classé accueil

- `ProfileScreen` réécrit en parité Kotlin : identité (avatar, PRO/PRIVÉ, email,
  « Niveau X • titre »), bouton « Modifier le profil », carte XP (« X XP » /
  « Série N j » + « Encore N XP avant le niveau X+1 »), résumé 3 métriques
  (Œuvres/Badges/Temps vu), carte Premium, **activité récente réelle**
  (`insights.recentActivities`), menu Compte (Tableau de bord, Notifications,
  Confidentialité, Aide, À propos → dialogue), déconnexion avec confirmation.
  Remplace les cartes factices « Film préféré » / « 😕 Humeur ».
- Accueil : rail « Tendances » → **`_RankedRail` « Top tendances »** (numéros
  1…N + poster, parité `RankedContentRail` Kotlin).
- `AppConstants.levelTitles` : ajout du titre niveau 50 « Immortel du Cinéma ».
- APK rebuild + install + relance sur S9+ : auth → `/home`, zéro erreur au lancement.

### 2026-12-28 (fin) — Paramètres sauvegarde, « Mon souvenir », héro interactif

- Paramètres : section « Sauvegarde & données » (export/partage JSON via
  share_plus — collection + préférences ; purge de l'historique de recherche
  confirmée). Import JSON non implémenté (nécessite `file_picker`).
- Fiche média : carte « Mon souvenir » (humeur/tag/recommandations/review,
  « Modifier » → édition) ; bouton « ⋮ » mort supprimé (absent de la référence).
- Héro accueil : boutons « Découvrir » et « Ma liste »/« Dans ma liste »
  (ajout watchlist direct, parité HeroShowcase).
- Humeur « bof » ajoutée aux options ; titre niveau 50 « Immortel du Cinéma ».
- APK rebuild + install + relance S9+ OK.

### 2026-12-29 — Fix images accueil : catalogue de secours backend

- **Bug rapporté** : images absentes de l'accueil. Cause réelle : une instance
  uvicorn **Python système** (PID 18816) squattait :8000 avec des requêtes TMDB
  en timeout (7-45 s → 503), alors que le venv était sain. Instance tuée,
  backend relancé avec `venv/Scripts/python -m uvicorn` (PID sain).
- **Résilience** : `_catalog_fallback_results()` dans `content.py` — en cas
  d'échec TMDb, trending/popular/top-rated/discover servent le cache
  Firestore `contentCache` (périmé accepté) + anime populaires AniList
  (API sans clé), triés par popularité, `media_type` cohérent pour le clic.
  Marqueur `fallback: true` dans la réponse. Commit `2ed1489`.
- Vérifié : 34 items pour `all` (14 cache + 20 anime), 13 films pour `movie` ;
  63/63 tests backend ; TmdbService direct OK (clés `.env` valides).
- **Attention** : ne plus démarrer uvicorn avec le Python système — toujours
  via `backend/venv/Scripts/python`.

### 2026-12-29 (suite) — Parité Confidentialité / Paramètres Kotlin

- `privacy_settings_screen` : nouveau toggle **« Profil privé »** (pref
  `privacy_private_profile`, badge « PRIVÉ » affiché sur le profil à côté de
  « PRO »), note sur la conservation locale des données, bouton « Effacer
  l'historique de recherche (N) » avec dialogue de confirmation — parité
  `PrivacySettingsScreen` Kotlin.
- `settings_screen` : sous-titres dynamiques — Notifications liste les alertes
  actives (« Streak • Badges • Recommandations » ou « Désactivées »),
  Confidentialité affiche « Profil privé »/« Profil standard » ; nouvelle
  ligne **« Réinitialiser les préférences »** (thème→sombre, langue→fr,
  notifications & confidentialité→défauts) — parité `SettingsScreen` Kotlin.
- Commit `b6c783e`. À valider au prochain build S9+.

### 2026-12-29 (suite) — Thèmes dark/light en parité Kotlin

- `CollectPalette` (39 champs : fonds, surfaces, hairline, CTA, accents iOS,
  stat*, chartPalette, heatmapPalette) + `kDarkCollectPalette` /
  `kLightCollectPalette` = valeurs exactes `Color.kt` Kotlin.
  Accès : `CollectTheme.of(context)` / `context.palette`.
- `AppColors` resynchronisé sur la palette sombre Kotlin (#08080A fond,
  #121216 surface, accents #F5C518/#9E7BFF/#409CFF…) — const-compatibles.
- `AppTheme._buildTheme(palette)` unique → darkTheme + lightTheme
  (colorScheme complet : containers, outline=border, outlineVariant=hairline,
  tertiary gold dark / orange light). Remplace l'ancien seed M3 light.
- Barre de navigation = `FlatCinemaBottomBar` Kotlin : plate, fond bottomBar,
  hairline supérieure, icônes 21dp, sélection textPrimary (plus de pill glass
  flottant ni teinte rouge). Barres système suivent le thème.
- **Limite connue** : les écrans gardent leurs `AppColors` sombres codés en
  dur ; le mode clair affiche correctement le cadre Material (scaffold,
  appbar, nav, dialogs, boutons) mais le rendu clair complet des écrans
  nécessite la migration progressive AppColors → `context.palette`.
- Commit `2fcf51e`.

### 2026-12-29 12:20 UTC−05:00 — Clés fournisseurs, checklist et inventaire de la référence
- **Type :** correction / audit.
- **Acteur :** Devin (session Devin Desktop).
- **Issue / PR :** consultées : #21, #25, #29, #30, #33 (CLEAN, 5 checks verts), #31 (CLEAN, aucun check car elle cible #30), #24 (UNSTABLE, 6 échecs). Aucune PR créée ni fusionnée.
- **Branche / commit :** `local/integration` (non poussée), `d6cd53d`.
- **Fichiers concernés :** `backend/app/services/{tmdb,youtube}_service.py`, `backend/test_secret_redaction.py`, `SECURITY_CHECKLIST.md`.
- **Constats CONFIRMÉS :** sans jeton de lecture, l'erreur httpx TMDb (URL avec `api_key`) partait au client via `detail=str(e)` ; l'échec de `videos.list` journalisait la clé YouTube. Référence Kotlin avancée de 7 commits (`9c55ab1`) : vérification d'e-mail, corbeille de collection avec restauration et photo de profil depuis la galerie manquent côté Flutter ; conflits de synchronisation et stockage chiffré local sont propres au natif ; palette inchangée.
- **Validations VALIDÉES :** deux tests rouges puis verts ; suite backend `65 passed, 3 skipped`.
- **Problèmes détectés :** des réponses renvoient encore `str(e)` au client (non audité).
- **Éléments NON VÉRIFIÉS / BLOQUÉS :** rotation des clés ; fusion des PR en attente d'autorisation (plan §33.3).
- **Décision :** corrections acceptées localement ; push et fusion en attente.
- **Actions réalisées :** correction, tests, 4 points de la checklist développeur cochés avec preuve.
- **Actions restantes :** auditer `str(e)`, porter les 3 écarts de la référence, finaliser les PR.
- **Impact :** aucune donnée ni schéma modifiés ; les erreurs TMDb n'exposent plus l'URL amont.

### 2026-12-29 16:00 UTC−05:00 — Poussée GitHub, fusions de PR et rendu thème vérifié
- **Type :** release locale / décision.
- **Acteur :** Devin (session Devin Desktop).
- **Issue / PR :** fusionnées en squash : #33 (CI Flake8/timestamps), #30 (base Firestore nommée), #31 (bugs runtime, repointée vers main), #21 (mémoire technique), #25 (tableau de bord). Créée : **PR #34** `feature/kotlin-parity-integration` → `main`. Restées ouvertes : brouillons #32, #29, #27, #19, #18 ; #24 avec 6 jobs en échec.
- **Branche / commit :** `local/integration` → `origin/feature/kotlin-parity-integration` (`d0ba120`, merge d'`origin/main` résolu : gardé les versions locales pour mémoire, écran Collection, middleware, TMDb, règles test).
- **Fichiers concernés :** 5 conflits résolus (HEAD retenu : section « Films récemment ajoutés » et `_RecentCard` supplantés par la liste Collection interactive).
- **Constats CONFIRMÉS :** captures S9+ en sombre (5 onglets lisibles, « Année 2026 », pastille XP Kotlin) et en clair (fonds clairs, textes lisibles, barre plate). Défauts vus et corrigés : « Contenu #id » (titre de l'élément stocké ignoré, réf. `itemTitle`), étiquettes KPI sur deux lignes, padding hérité des grilles, année figée 2024, onglets Progression dégradé → `ctaContainer`/`ctaContent` Kotlin.
- **Validations VALIDÉES :** `flutter analyze` 0 erreur/0 warning ; `flutter test` 16/16 ; `backend pytest` 65 passés ; APK installée (`app-debug.apk`, build 565 s) ; captures clair+sombre ; CI #34 : MERGEABLE, 9 jobs lancés.
- **Problèmes détectés :** blocage du build causé par le disque C: plein (pagefile gonflé + caches Gradle ~2,9 Go) — résolu en tuant les démons Gradle inactifs ; backend local tué par `kill_shell`, relancé proprement.
- **Éléments NON VÉRIFIÉS / BLOQUÉS :** écran Recherche capturé au lieu d'une fiche média (parcours auto) ; thème téléphone laissé en `dark` entre deux passes — restauré `system` ; résultat des 9 checks CI #34 en attente ; fusion #34 en attente de checks verts + autorisation.
- **Décision :** travail local publié via branche dédiée plutôt que push direct sur main (protection) ; les brouillons et #24 (rouge) non finalisés par prudence.
- **Actions réalisées :** 5 PR fusionnées, 1 PR créée, 2 commits locaux (`e804d47`, `61b13d7`), correctifs titre/KPI/palette.
- **Actions restantes :** surveiller les checks #34, traiter #24 (6 échecs) et les brouillons avec le propriétaire, porter les écarts restants de la référence (corbeille, avatar galerie, vérification e-mail).
- **Impact :** aucune donnée ni schéma modifiés ; main reçoit les corrections sécurité/build des PR fusionnées.

### 2026-12-30 — Réparation CI PR #34 : lockfile, shellcheck, LOT 4A dépendances
- **Type :** correction CI / dette.
- **Acteur :** Devin (session Devin Desktop).
- **Issue / PR :** PR #34 — 4 checks en échec diagnostic : `Validate workflows` (7 shellcheck), `Flutter analyze + test` (`duplicate_definition`), `Android release` (`--enforce-lockfile`), `pip-audit` (178 vulns).
- **Branche / commit :** `feature/kotlin-parity-integration` (correctifs à pousser).
- **Fichiers concernés :** `lib/core/constants/env_config.dart` (doublon `firestoreDatabaseId` supprimé — artefact du merge de main), `.github/workflows/ci.yml` (SC2086 quoting, SC2034 boucle arithmétique, 4×SC2012 `ls`→`find`/`stat`, SC2009 `ps|grep`→`pgrep`, `--ignore-vuln PYSEC-2025-183`), `pubspec.lock` (régénéré sous Flutter **3.50.3** : `clock` 1.1.3, `stack_trace` 1.12.2, `test_api` 0.7.14, **+ `listen` 1.0.1** nouvelle transitive du framework), `backend/requirements.txt` (modernisation complète), `main.py` (`send_default_pii` retiré — supprimé dans sentry-sdk 3.x, PII off par défaut), `test_sentry_privacy.py`, `app/api/v1/endpoints/{content,search,youtube}.py` (`Query(enum=)` supprimé upstream → `Literal[...]` ×9 sites).
- **Constats CONFIRMÉS :** `test_api` est pinné en version exacte des deux côtés (0.7.12 sous 3.47.9 / 0.7.14 sous 3.50.3) — un seul lockfile ne peut servir les deux SDK → SDK local épinglé sur **3.50.3** (checkout du tag, `C:\src\flutter`). `python-jose`, `aiohttp`, `python-multipart`, `slowapi`, `fastapi-limiter` inutilisés dans le code → supprimés (élimine aussi `ecdsa` transitif et ~15 vulns). `firebase-admin 7.8.0` épingle `httpx==0.28.1`. CVE-2025-45768 (PyJWT) **disputée**, aucune version corrigée → ignore justifié dans le job.
- **Validations VALIDÉES :** pip-audit local : **« No known vulnerabilities found »** ; flake8 clean ; pytest sur pile neuve : **68 passés, 3 ignorés** (venv audit + venv prod) ; backend relancé sur la nouvelle pile, `/health` 200.
- **Problèmes détectés :** disque C: à 99 % pendant le build ; avertissements Gradle 9.3.1/AGP 9.1.1/Kotlin 2.4.10 « bientôt abandonnés » (non bloquants).
- **Éléments NON VÉRIFIÉS / BLOQUÉS :** résultat CI après push ; build APK sous 3.50.3 en cours.
- **Décision :** LOT 4A (dépendances, documenté BLOQUÉ §38.3) débloqué et appliqué dans cette branche plutôt qu'une PR dédiée — les vulns bloquaient le check #34.
- **Actions réalisées :** 3 échecs corrigés (doublon, lockfile, shellcheck×7), pile Python modernisée (13 paquets vulnérables → 0 vuln).
- **Actions restantes :** pousser, surveiller les checks, installer l'APK 3.50.3 sur S9+, bump Gradle/AGP/Kotlin (avertissements de dépréciation), traiter #24 et les brouillons.
- **Impact :** `requirements.txt` changé en profondeur — déployer nécessite `pip install -r`; aucune donnée ni schéma modifiés ; `Query(enum=)` → `Literal` conserve la validation 422.

### 2026-12-30 (suite) — CI #34 : 8/9 verts, Android release itéré jusqu'au vert
- **Type :** correction CI.
- **Acteur :** Devin (session Devin Desktop).
- **Issue / PR :** PR #34 — après les correctifs lockfile/shellcheck/dépendances, 8 checks verts ; le job `Android release build + merged manifest audit` a révélé 3 échecs successifs.
- **Branche / commit :** `feature/kotlin-parity-integration` (`f32f6c3`, `0e61c0d`, `08c8759`, `c3dcdee`).
- **Fichiers concernés :** `.github/workflows/ci.yml`, `android/app/build.gradle.kts`.
- **Constats CONFIRMÉS :**
  1. `find -printf '%f\n'` inséré via script Python a écrit un **vrai saut de ligne** → YAML cassé (`could not find expected ':'`) → remplacé par `-exec basename`.
  2. `-exec basename {} +` groupe tous les chemins en un appel → `basename: extra operand` → corrigé en `{} \;`.
  3. `-Pdart-defines=$(base64 du fichier entier)` → `e30K` décode en `{}` → **`Improperly formatted define flag: {}`** sous Flutter 3.50 → encodage par entrée `base64(KEY=VALUE)` jointes par virgule, flag omis si `{}`.
  4. APK smoke arm64 contenait **3 ABIs** (`libflutter.so` armeabi-v7a/x86_64) malgré `-Ptarget-platform=android-arm64` → Flutter 3.50 ne filtre plus les natives → mapping explicite `target-platform` → `ndk.abiFilters` dans `defaultConfig`.
- **Validations VALIDÉES :** `flutter analyze`+test, pip-audit (« No known vulnerabilities found »), lint, secret scan, Firestore rules, Docker healthcheck, account deletion, workflow validation — tous verts ; builds smoke réussis avant l'échec ABI.
- **Éléments NON VÉRIFIÉS / BLOQUÉS :** résultat du job Android après `c3dcdee` en attente.
- **Actions restantes :** confirmer le vert du job Android, puis fusion #34 avec autorisation ; brouillons et #24 toujours ouverts.
- **Impact :** `build.gradle.kts` filtre les ABIs seulement quand `-Ptarget-platform` est passé — les builds locaux/release conservent tous les ABIs.

### 2026-12-30 (suite 2) — abiFilters : `+=` insuffisant, le plugin Flutter pré-remplit le set
- **Type :** correction CI.
- **Acteur :** Devin (session Devin Desktop).
- **Issue / PR :** PR #34 — job Android release encore rouge après `c3dcdee`.
- **Branche / commit :** `feature/kotlin-parity-integration` (`2e40000`).
- **Fichiers concernés :** `android/app/build.gradle.kts`.
- **Constats CONFIRMÉS :** après `c3dcdee`, `copyJniLibsflutterBuildSmoke` passait bien en arm64-only (`libapp.so` armeabi-v7a/x86_64 « removed ») mais l'APK audité gardait 3 ABIs — ce sont les **`libflutter.so`** des autres archs. Cause racine : le plugin Gradle Flutter **pré-remplit `ndk.abiFilters`** avec toutes les ABIs → `abiFilters += "arm64-v8a"` n'ajoutait qu'un doublon dans le set. Diagnostic prouvé localement : `printAndroidDiagnosticConfig` affichait `ANDROID_ABI_FILTERS=[armeabi-v7a, arm64-v8a, x86_64]` malgré `-Ptarget-platform=android-arm64`.
- **Fix :** `abiFilters.clear(); abiFilters += abi` (la propriété est un `val`, non réassignable en KTS) — résultat vérifié local : `ANDROID_ABI_FILTERS=[arm64-v8a]` ; sans `-Ptarget-platform`, défaut Flutter inchangé (tous ABIs — builds locaux/release intacts).
- **Validations VALIDÉES :** reproduction + fix validés localement via `:app:printAndroidDiagnosticConfig` (valeurs `ANDROID_TARGET_PLATFORM` / `ANDROID_ABI_FILTERS` désormais imprimées pour le debug CI).
- **Actions restantes :** attendre le job Android ; si vert → PR #34 complètement verte → fusion sur autorisation.

### 2027-01-01 — Lot B : verrou de recette Android (CI #34)
- Base auditée : PR #34, SHA `3e9c4e14843d0eae9f493107e35517bfba101be3`. Preuve CI : [run 52837528740, job 163570137320](https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/52837528740/job/163570137320).
- **ÉCHEC RUNTIME PRÉEXISTANT** : API29 R8 instable (2/3, marqueur fatal) ; trois autres variantes passent le contrôle basique. API34 : quatre variantes instables (1/3). Le script affichait malgré tout un code global 0 : l'affectation du statut dans le pipeline `tee` se faisait dans un sous-shell.
- **CORRECTIF VALIDÉ EN SIMULATION** : décision dans le shell parent, échec si preuve logcat/effacement manquante, vérification indépendante des huit résultats API/variante, cible ADB explicitement épinglée à un émulateur. Aucun lancement sur téléphone physique. Les diagnostics demeurent accessibles.
- Tests Bash : 10/10 scénarios (succès, crash, processus absent, installation, APK absent, collecte de logs en erreur/vide, nettoyage de logs en erreur, effacement en erreur, refus d'un appareil physique). Contrôles indépendants : fichiers manquants, doublons et absence d'une API refusés ; huit preuves valides acceptées. YAML analysé. Aucun APK réel ni nouvelle CI exécutés dans ce lot.
- **NON VÉRIFIÉ** : cause racine des crashs R8 et API34, nouveau run CI, recette Galaxy S9+. Aucun changement de code applicatif ou Firebase, aucune fusion ni déploiement. Ne pas considérer #34 comme prête pour publication.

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

### 2027-01-01 — Lot F : candidat de consolidation de PR #34
- **Base exacte** : PR #34 `3e9c4e14843d0eae9f493107e35517bfba101be3`, puis lot B `29ce8397774bb737bb1830d78604a9f79bde5838`. Port ciblé de la chaîne A–E culminant à `0bddae947058ff316e426124870f0c0f2899b2b0`. Les 26 chemins modifiés sur ce lot ont été comparés à main et à la base #34 ; chaque fichier source a été vérifié par SHA Git. 13 recouvrements explicitement réconciliés. Pas de fusion des PR, pas de changement de branche principale.
- Préservés : écrans Home/thème et fonctions #34, validation de champs, historique des quiz et rewatch, limites Redis/token bucket, configuration Firebase et règles plus strictes, reprise Firebase ID token (un essai et même UID). Portés : accès et refresh persistants D1/D2, stabilité Flutter E, règles sessions, barème 0/10/12 et protections A, vérification CI B. Mémoire ancienne conservée.
- Rewatch : conservation du bonus existant +5 de #34 ; seulement incrément +1 d'un élément déjà regardé, jamais À voir ni saut arbitraire de compteur. Marqueur pending fixé transactionnellement avec le compteur, récupération après interruption, un seul événement par index et suppression du marqueur dans la transaction de récompense. Un échec réel de verrou de lecture Firestore sous contention a été reproduit ; nouvelles tentatives bornées sur ABORTED explicite, nouvelle transaction, 503 réessayable à l'épuisement (pas de rejeu d'erreur métier). Les mises à jour identiques ne réécrivent pas les documents.
- Reproductibilité : Firebase Admin 7.8.0 et Firestore 2.34.3 déclarés par #34 installés en environnement local isolé. CLI Firebase 13.29.2 ; correction minimale de package-lock (override netmask 2.0.2 déjà déclaré, dépendance de pac-resolver mal placée, firebase-tools exact). npm ci hors ligne réussi. Flutter 3.50.3 lock vérifié hors ligne. CI candidate utilise les projets demo et conditions loopback pour les tests de suppression.
- **VALIDÉ** : 111 tests backend en exécution complète Auth+Firestore emulators (0 échec/0 sauté, les faux comptes restent locaux) ; 22/22 règles ; Auth réel émulateur : échange, rotation, rejet replay, logout et révocation de Firebase ; suppression cascade / isolation / reprise après échec, y compris authSessions. Règles de session inaccessibles aux clients. Code de sortie CLI 0 et fermeture des émulateurs. Flutter 28/28, analyse 0 erreur/0 avertissement, 230 informations (même nombre que #34+B de référence). Bash smoke 10/10, flake8 et YAML réussis. Aucune donnée utilisateur réelle.
- **NON VÉRIFIÉ** : Redis réel, déploiements et quota fournisseur, rules effectivement publiées, runs GitHub CI du nouveau candidat, APK signé et stabilité réelle Android/API29/API34/S9+, intégration Kotlin native (AI Studio), compatibilité physique des sessions et UX. Aucun déploiement, fusion ni dépense.

### 2027-01-01 — Lot G : quiz atomique et non falsifiable
- Parent lot F `52a65c1f6a24aeb1c422341486f36230f67d1aed`. Deux anomalies reproduites sur Firestore demo : deux soumissions simultanées aux réponses différentes obtenaient des scores contradictoires ; un ancien événement XP sans résultat pouvait inventer un résultat inédit.
- Correctif : lecture du quiz et du résultat, scoring serveur, création du résultat immuable, événement XP et mise à jour du profil dans **une transaction**. La première soumission validée reste autorité ; les suivantes renvoient son résultat et l'XP réellement attribué. Un ancien résultat est préservé ; événement historique orphelin → 409, sans reconstruction ou nouvel XP. Les réponses client ne peuvent être ni booléens, chaînes ni flottants ; un corrigé de quiz hors options est refusé.
- Validation locale : deux scénarios rouges devenus verts, résultat historique conservé, tests de validation stricts. Suite backend avec vrais émulateurs Auth/Firestore demo : **116 réussis, aucun saut ni échec** ; CLI exit 0. CI candidate inclut test opt-in quiz dans job existant, aucun run distant. Flake8/YAML contrôlés. Aucun quiz/donnée réelle, règle ou production modifié.
- Les streaks et badges restent traités par fonctions idempotentes existantes après la transaction de résultat et XP ; la recette UX du quiz, ainsi que le catalogue et la génération (non implémentée) restent à valider.

### 2027-01-01 — Lot H : accueil cinématographique premium, responsive
- Parent G `c4c2700faf3bc9ab322b028920e8caac62715142`. Sur le véritable écran Home Flutter en test widget, trois défauts reproduits : IDs numériques partagés entre catalogues pris pour la même œuvre, débordement horizontal des CTA/entêtes compactes (jusqu'à 339 px avec texte agrandi), double tap sur « Ma liste » déclenchant deux ajouts. Une catégorie débordait aussi verticalement lors du défilement à l'échelle texte 2.
- Correction : composant héro cinématographique réutilisable, hauteur adaptative, dégradé de contraste, hiérarchie titre/métadonnées et actions Material accessibles de 48dp ; palette Collect Story et contenu existants préservés. Fallback image cohérent, largeur décodée plafonnée, motion réduite respectée. Titres des rails, catégories et CTA adaptés aux petites tailles et au texte agrandi. Identité normalisée par type + ID (série→tv), ajout verrouillé pendant la requête, feedback authentification/erreur non sensible, confirmation seulement après succès. Aucun changement des règles métier ni ajout de dépendance.
- **VALIDÉ** : cinq tests widget ciblés sur véritable Home avec données synthétiques ; 33/33 tests Flutter complets, analyze sans erreur ni avertissement, 226 informations contre 230 avant. Capture réelle Flutter de l'écran Home en 390dp avec polices de test chargées (Roboto/MaterialIcons), titres fictifs et fallback médias, sans aucun appel catalogue. Ce n'est pas une capture d'appareil physique ni une image promotionnelle.
- Limites : affiche réseau, navigation vers détails, téléphones et lecteurs d'écran réels restent à recetter ; conserver les écrans natifs AI Studio non modifiés. Aucun APK produit/signé, aucune nouvelle règle ni mise en ligne.

### 2027-01-01 — Lot J : séparation des caches de collection par compte
- Parent H `d6d1b88385fbf1dc179c54e8c39786c70cb0c527`. Reproduction locale avec Hive dans répertoire temporaire : cache historique global `items_v1` hydraté hors ligne et affichant une collection d'un autre compte, y compris après recréation du notifier.
- Correction : clé `items_v2:<UID>` et notifier recréé sur changement d'identité Auth Riverpod, aucun accès cache ou réseau sans identité, contrôle de propriétaire sur les résultats et les écritures, garde contre réponse tardive et expiration de notifier; cache historique conservé sans lecture/import automatique. Les données canoniques backend réalimentent le cache par compte. Les maps imbriquées Hive sont normalisées avant décodage.
- Les requêtes de collection et statistiques de ce notifier sont liées à l'UID Firebase attendu; annulation avant réseau en absence/changement d'identité, et nouveau contrôle après récupération du jeton. Aucun jeton, identifiant réel ou donnée réelle inspectés.
- Tests ciblés : 6 contrôles cache/provider et 1 barrière Dio (aucun appel adapter en absence de Firebase), ensemble Flutter 40/40, analyze 0 erreur/0 avertissement, 222 informations historiques (226 parent H). Le test de fuite est rouge avant correction, vert après.
- Risques résiduels : isolation de l'historique de recherche, transitions concurrentes du notifier Auth/écoute Firestore, optimisme de certaines écritures collection et validation des sessions réelles sur appareil à traiter. Les données legacy restent intactes; la protection n'est pas un chiffrement du stockage local. Aucune fusion, production, migration réelle, modification de code natif AI Studio ou dépense.

### 2027-01-01 — Lot K : confidentialité de l'historique de recherche
- Parent J `0a8989b916506c56afe1007c54a5232095d2c800`. Défaut reproduit avec SharedPreferences de test : historique global `search_history_v1` disponible à un autre compte sur le même appareil.
- Historique maintenant lié à l'UID (`search_history_v2:<UID>`), sans lecture ni suppression du cache historique non attribué ; le notifier change avec l'identité Auth. Aucune persistance en absence de compte ; les opérations patientent derrière le chargement et sont sérialisées, les réponses tardives sont écartées. Dédoublonnage insensible à la casse, plafond 20, effacement ciblé sur le compte courant. Aucun log de requête personnelle.
- Les deux dialogues de confidentialité attendent la confirmation réelle de l'enregistrement, et annulent l'opération si le compte change entre ouverture et confirmation. Un stockage indisponible ne peut plus être annoncé comme effacé. L'historique non attribué reste préservé et inaccessible à l'interface ; aucune purge réelle autorisée.
- Validation : 1 reproduction rouge puis 5 tests locaux sur stockage simulé (isolation, effacement d'un seul compte, ordre clear/add/remove, état anonyme et changement d'identité). Suite Flutter 45/45, analyse 0 erreur/0 avertissement, 222 informations (identique J). Aucune donnée réelle, dépense, fusion ou publication. Reste à recetter l'interface sur appareil et le cycle d'authentification complet.

### 2027-01-01 — Lot L : cycle de vie des écouteurs Auth et profil
- Parent K `31dcb5d99a9fa6c78c02bf4fbb5a1af03828c443`. Reproduction avec flux Auth/Firestore synthétiques : passage rapide A→B→C pendant l'annulation du premier abonnement installait deux écouteurs, puis la progression XP 999 de B était fusionnée dans l'état du compte C. L'abonnement Auth n'était pas conservé pour la destruction du notifier.
- Correctif : détachement synchrone de l'écoute précédente, génération de profil par identité, vérification avant/après bootstrap et avant traitement des événements ; les résultats tardifs, propriétaire explicite contradictoire et données invalides sont ignorés. Annulation des deux abonnements au dispose ; une erreur du flux Auth n'est plus avalée par le repository et invalide le profil. Bootstrap limité à l'UID Firebase exact, activité serveur liée à l'UID attendu par Dio. État Auth/loading initial conservé selon comportement de connexion existant.
- Tests : reproduction rouge XP inter-compte puis quatre scénarios verts (switchs, bootstrap tardif, dispose, erreur du flux). Suite Flutter 49/49, analyse 0 erreur / 0 avertissement, 222 informations. Firebase réel, appareil et déploiement non exécutés ; aucun compte réel ni secret ni mutation externe.
- Risques résiduels P0 : contrôler séparément les réponses tardives des opérations de connexion/déconnexion et échange JWT, et l'UID de la demande de suppression de compte à travers la réauthentification. Ne pas déclarer ces parcours intégralement sécurisés avec ce seul lot.

### 2027-01-01 — Lot M : suppression de compte liée à l'identité confirmée
- Parent L `df9a4efd6eefe4bff7d6361debcdddc71a060815`. Reproduction uniquement sur Firebase/API simulés : si A confirme la suppression puis que l'identité devient B pendant la récupération du jeton, l'ancien repository appelle l'endpoint avec B comme compte courant ; le test a enregistré une demande ciblant B. Aucune suppression réelle n'a été exécutée.
- Correction : UID attendu capturé avant le dialogue, conservé jusqu'à la requête/requêtes de réauthentification, validé dans le notifier et le repository avant/après les attentes. DELETE exige l'UID attendu dans les options Dio, vérifié par l'intercepteur avant/en sortie de récupération du token (aucun rejeu automatique). Le serveur doit confirmer HTTP 200 et `deleted: true`; un faux succès ne nettoie ni session ni compte. CAS efface uniquement le refresh initial ; le nettoyage local ne déconnecte pas un autre compte après changement d'identité. Le besoin de mot de passe préserve le profil courant et le message de réauthentification au lieu de rediriger vers login. Les doubles opérations sont refusées ; la navigation post-suppression ne redirige pas un nouveau compte.
- 6 contrôles simulés du repository/notifier + 1 contrôle Dio sans Firebase attestent la séparation d'identité, la confirmation serveur, le chemin de succès, le refus du retry périmé et l'erreur réauth. Suite Flutter 56/56, analyze 0 erreur / 0 avertissement, 221 informations historiques contre 222 en L. Le backend de L/F/G reste inchangé (116 tests historiques avec vrais émulateurs locaux). Aucun endpoint, compte, jeton ou donnée réelle utilisé.
- Limites : bootstrap/auth sur appareil, échange JWT tardif entre login et logout, nettoyage local des caches UID après suppression confirmée, et comportement du SDK en présence de changement de compte externe pendant les nettoyages restent à vérifier. Aucun déploiement, aucun changement Firebase en production, aucun APK distribué.

### 2027-01-01 — Lot N : échange JWT initial et déconnexion concurrents
- Parent M `7c5023af99d5ac4a912858a4db64e3e2b5745184`. Reproduction avec Firebase/API et stockage secure mockés : une réponse d'échange de JWT A reçue après logout réécrivait `fake-refresh-a` en stockage pourtant vidé. Défaut authentique du flux client, aucune session réelle utilisée.
- Correction : tentative d'authentification monotone partagée entre instances TokenManager, invalidée par chaque login/logout/effacement/suppression (confirmée dans tests). Écriture/effacement atomiquement sérialisés au niveau processus, contrôle du lease et de l'UID avant et après stockage, nettoyage d'une écriture devenue obsolète sans concurrente. L'échange est lié à l'utilisateur Firebase précis, exige HTTP 200, user_id exact, bearer, tokens non vides et expiry positif, ne laisse pas les anciens JWT en cas de nouvel échange. Logout garde l'ancien access token attendu et ne rejoue pas un 401 ; aucune déconnexion/nettoyage du nouveau compte. AuthNotifier protège les réponses d'opérations anciennes et préserve le profil hydraté courant.
- 4 tests échange/login/logout, 2 tests TokenManager, 2 tests Dio logout, 2 tests de notifier ; **66/66 Flutter** suite complète, analyze 0 erreur/0 avertissement, 220 infos contre 221 M. Les tests stockage utilisent le mock officiel secure storage, API/Firebase synthétiques. Tous les courts-circuits des guards ont été vérifiés selon ce périmètre ; aucune preuve d'appareil réel, déploiement ou accès réseau tiers.
- Limites : le stockage multi-écriture résiste aux courses en processus, pas encore à une panne physique entre écritures ni à la restauration d'une ancienne session après redémarrage. SDK Firebase réel, sessions backend créées puis abandonnées (expiration), mise à jour profil concurrente, purge locale UID après suppression et validation Android sont encore à traiter. Aucun compte/token/donnée réel touché, aucune fusion ou dépense.

### 2027-01-01 — Lot O : profil utilisateur, identité et progression
- Parent N `739f83c5be539c2ba533e588634b7a511bd673e6`. Défaut reproduit avec notifier et Firebase synthétiques : enregistrer le nom retournait un profil Auth sans progression et remplaçait un état hydraté de 123 XP, niveau 3 et Premium par ses valeurs par défaut.
- Modification ciblée : éditeur lié à l'UID de son ouverture (formulaire masqué si changement d'identité), vérifications du propriétaire et de génération dans notifier et repository, refus de double modification et données du compte suivant, validation du nom et URL HTTPS, mise à jour exclusive nom/avatar. L'état hydraté serveur conserve XP/niveau/badges/Premium/préférences ; une réponse Auth ne réinitialise plus la progression. Un miroir Firestore non confirmé déclenche un message explicite d'échec partiel, pas un faux succès ; les champs de progression ne sont jamais écrits depuis le client.
- 7 contrôles locaux synthétiques, dont test widget réel du changement de compte dans l'éditeur, conservation progression, changement avant/après attente, échec miroir et URL refusée. Suite Flutter 73/73, analyse 0 erreur/0 avertissement, 221 informations (incluant une information d'API Material déjà utilisée dans le projet, nouveau test widget). Aucun compte/donnée réel, mutation Firebase, déploiement, modification native AI Studio ni dépense.
- **NON VÉRIFIÉ** : intégration réelle Firebase/Firestore sur appareil, reprise UX d'erreur, synchronisation multi-appareils et avatar réseau. La prochaine priorité reste de confirmer les écritures collection exclusivement côté backend (optimisme de certains toggles/suppression/modification), puis la recherche et navigation concurrentes.

### 2027-01-01 — Lot P : collections et confirmations serveur
- Parent O `0fbe0b68de3c63978228e150ad76dcc7f76d3d79`. Défaut reproduit avec API hors ligne et vrai cache Hive temporaire : suppression optimiste supprimait immédiatement l'élément du cache puis ignorait l'échec réseau, et le Future se terminait avec un faux succès. Risques similaires pour les toggles et réponses de pagination incomplète.
- Correction : mutations sérialisées, attente de confirmation backend HTTP 200 et identité exacte ; suppression exige `item_id` correspondant. Échec laisse le dernier snapshot confirmé, remonte erreur à l'interface. Toggles patchent seulement le champ voulu ; rewatch envoie uniquement le compteur suivant et exige un titre déjà regardé. Formulaire d'édition n'envoie pas des récompenses/compteurs anciens, normalise série→tv et est lié au compte de son ouverture. Les lectures incomplètes ou en retard ne remplacent pas une collection récente, la pagination invalide est refusée, le cache est écrit séquentiellement avec révision. Les champs XP/quiz/source en lecture seule sont conservés dans le snapshot mais non envoyés en écriture. Confirmation explicite dans les interfaces ; erreurs de détail/favoris sont interceptées, le bonus XP non vérifié n'est plus affiché comme obtenu.
- 6 contrôles nouveaux (échec suppression/favori, pagination/fausse réponse, double toggle séquentiel, lecture tardive, suppression confirmée, conservation cache XP/quiz et faux ajout). 79/79 Flutter, analyze 0 erreur/0 avertissement, 217 informations contre 221 en O. Stockage Hive temporaire et API mockés ; aucune bibliothèque ou données réelle modifiée. Backend G/F historique 116 tests, non modifié en P.
- Limites : arbitrage d'édition de métadonnées multi-appareils reste dépendant du contrat serveur, recettes réelles et état hors ligne après crash à compléter. Les actions de détail (Ma liste/Favori/Déjà vu) et l'historique d'expérience doivent maintenant être réconciliés avec 0/10/12 XP et une identité liée au compte ; aucune fusion ou publication.

### 2027-01-01 — Lot Q1 : actions média et récompenses (QA isolée)
- Base vérifiée : `788bd54769103bfb4321c6bb546bd238fcbcff24`. Trois régressions reproduites (0/3) : Favori et Ma liste créaient un item regardé ; les indicateurs de la fiche ne suivaient pas la collection ni le changement de compte.
- `lib/features/media/presentation/providers/media_actions_provider.dart` : Ajout sans visionnage par défaut (0 XP côté serveur), état regardé distinct, écoute de la collection, filtrage UID/type, doublons et actions concurrentes évités. Le bouton À regarder est idempotent et ne valide pas de visionnage. Un visionnage explicite confirme la collection avant l'historique ; la date choisie est transmise. Après succès collection / erreur historique, une nouvelle tentative ne répète pas la transition.
- `collection_provider.dart` : patches explicites markForLater/markWatched ; autorité XP conservée au backend. `media_details_screen.dart` : confirmation avant retrait, contrôle du compte après fenêtre de saisie, indication partielle si historique non confirmé.
- Validation locale : 8/8 tests ciblés (dont changement de compte durant écriture, échec serveur, reprise), 87/87 suite Flutter exit 0. Flutter analyze exit 1 uniquement 217 informations, 0 erreur/avertissement.
- NON VÉRIFIÉ : API historique isolée par UID, déduplication d'historique après réponse perdue, tests réels multi-appareils et recette appareil ; prochain lot Q2. Aucun backend modifié, aucune fusion, modification de données réelles ou production.

### 2027-01-02 — Lot Q2 : confidentialité des expériences et historique (QA)
- Parent Q1 `4dd963e4ed0fad363c2816a84f6b2c11b6bf156c`. Deux défauts reproduits sur tests locaux (0/2) : les quatre verbes de l'API historique omettaient le UID attendu, et la réponse plus ancienne remplaçait la plus récente.
- `backend_api_service.dart` : contexte du compte ajouté aux quatre opérations. `viewing_history_provider.dart` : instance liée au UID, filtre titre/type/id confirmé par serveur, rejette réponses invalides / ambiguës, protège des réponses obsolètes et changements de compte, modifie uniquement après HTTP 200 et preuve de réponse, ne supprime pas en cas de faux succès. Édition envoie uniquement champs modifiables et permet leur effacement explicite. UI : modales liées au compte d'origine, réessai visible, erreurs non sensibles. Normalisation série→tv.
- Dates : expérience réaffiche la vraie date choisie ou sa période, formulaire restaure date exacte, et l'état regardé ne fabrique plus une date exacte lorsque la date est inconnue. Pas de changement de schéma.
- Validation locale : 7 nouveaux tests ciblés sur Q2 (UID, lectures tardives, changement de compte, réponse d'autre UID, erreurs mutation / confirmation, lecture chevauchante, date indéterminée) ; 94/94 suite Flutter exit 0 ; analyse exit 1 sur 215 infos seulement, aucune erreur ni avertissement. Aucun appel aux données réelles.
- Limites : idempotence de création historique après réponse perdue et vérification atomique d'autorisation serveur restent à traiter ; recette physique, Firestore en production et multi-appareils non vérifiés. Aucune fusion, publication ou déploiement.

### 2027-01-02 — Lot Q3A : autorisation atomique de l'historique
- Parent Q2 `1ea643a95cf001449af042536c08b74b30987a15`. Deux échecs reproduits sur un document de test remplacé entre contrôle non transactionnel et écriture : modification/suppression pouvaient atteindre une autre identité ; le test d'un propriétaire refusé passait déjà.
- `backend/app/core/firebase.py` contrôle et écriture/suppression dans la même transaction Firestore, réservés au UID courant ; liste blanche des champs modifiables, nouvelle vérification propriétaire avant réponse post-commit. `viewing_history.py` délègue à ce service et déplace opérations SDK bloquantes vers routes synchrones (pool FastAPI). DELETE retourne aussi entry_id ; Flutter exige preuve exacte, ne supprime jamais après réponse fausse.
- Suite backend complète avec Auth + Firestore démo et données exclusivement synthétiques : **120/120**, code 0, éteints après exécution ; comprend le test réel de concurrence avec 200 propriétaire / 404 tiers / 404 suppression tiers. Deux tests supplémentaires de garde post-commit et de champs internes exécutés ensuite dans les 5/5 tests ciblés. Analyse de syntaxe Python et lint fatal exit 0. Flutter suite 94/94 exit 0 ; analyse 215 infos uniquement (0 avertissement/erreur).
- Limites : idempotence de POST expérience en cas de réponse perdue reste à traiter ; pas de preuve de déploiement, appareil ou CI du candidat. Aucune donnée réelle, fusion, publication, dépense ou configuration Firestore réelle.

### 2027-01-02 — Lot Q3B : idempotence de création des expériences (QA)
- Parent Q3A `2bfe04ff6366eb70ba8b817703022ef271f6e1e0`. Deux échecs reproduits sur vrai Firestore démo : trois POST simultanés avec même clé créaient trois entrées et une même clé pouvait être réutilisée pour un autre titre. Test Flutter rouge : aucune clé envoyée.
- Backend accepte `clientRequestId` UUID v4 optionnel, identifiant opaque déterministe lié au UID et clé. Une transaction vérifie compte, marqueur et entrée, puis crée les deux si absents. Rejeu retourne l'entrée existante ; clé réutilisée pour autre contenu ou après suppression donne 409 (pas de résurrection). Les anciens clients sans clé conservent leurs comportements distincts. Aucun champ privé dans le marqueur `users/{uid}/viewingHistoryRequests/{requestId}` (uniquement entryId opaque) ; lecture/écriture interdite aux clients, suppression de compte récursive vérifiée. Un compte absent ne peut pas créer une nouvelle expérience avec clé.
- Flutter conserve une clé aléatoire par contenu de tentative non confirmée dans une mémoire bornée à 16, isolée par compte et titre, jamais persistée ni journalisée ; réutilisation pour même saisie, nouvelle clé après confirmation. Conflit 409 n'est pas rejoué automatiquement. Aucun changement de dépendance (uuid déjà présent).
- Validation : 124/124 backend sur Auth + Firestore démo (exit0), puis 3/3 tests ciblés réels dont compatibilité sans clé et rejet de clé invalide ; 23/23 tests règles sur émulateur (base par défaut de l'outil), 95/95 Flutter exit0, analyse 215 infos, 0 erreur/avertissement. Démo locale, aucune donnée réelle, aucune fusion ou règle déployée.
- Ratification à prévoir : durée de conservation des marqueurs minimaux (actuellement jusqu'à suppression du compte) et politique de reprise après redémarrage (mémoire volatile). Les clients Android Native doivent adopter le même contrat sur autorisation/coordination AI Studio ; aucune modification concurrente de leur code. Recette multi-appareils, CI et production non vérifiées.

### 2027-01-02 — Lot R : découverte/recherche fiable et navigation
- Parent Q3B `10106b09cc890a7b751479e9ca9e750553f16198`. Trois tests rouges reproduits : ancienne recherche écrasait la nouvelle, effacement laissait revenir une réponse tardive, panne réseau était traitée comme résultat vide.
- `discovery_provider.dart` sépare chargement/erreur Accueil et Recherche, générations indépendantes, effacement invalide les requêtes, changement de compte efface la recherche ; réponse d'échec est explicitement distinguée des zéro résultats. Normalisation series→tv, conservation des sections Accueil.
- `search_screen.dart` annule debounce et ignore suggestions périmées après saisie/validation/effacement/changement de compte ; résultat affiché seulement si requête et catégorie correspondent. Les tendances/récents alimentent réellement le champ, recherche indisponible propose réessai, saisie non validée n'affiche plus faux zéro résultats. Highlight littéral Unicode-safe, texte lisible avec palette. Le paramètre type de la route d'accueil sélectionne la catégorie de recherche, favoris reste Collection. Aucun nouvel appel IA ni service.
- 7 nouveaux tests Flutter dont 4 widget (type series→tv, sélection tendance, suggestions tardives/effacement, compte changé, chaîne Unicode et ponctuation), suite 102/102 exit 0 ; Flutter analyze final exit 1 uniquement 215 infos, 0 erreur/avertissement. Tests réseau mockés ; aucun appel de fournisseur ni données réelles. Backend et règles inchangés depuis Q3B.
- Restent non vérifiés : catalogue réel, navigation/appareil physique, performances avec grands volumes, CI et production. Aucune fusion, déploiement ou dépense.

### 2027-01-02 — Lot S : fiche média résiliente et disponibilité régionale
- Parent R `d11abbe8d171c87507a66b12e22fda85e3236d5d`. Trois défauts reproduits : panne d'une vidéo masquait tout le titre, une région différente était utilisée comme repli streaming, réponse d'un rafraîchissement antérieur écrasait le nouveau.
- `media_details_provider.dart` charge compléments en parallèle sans bloquer la fiche principale ; base confirmée affichée immédiatement, génération empêche réponse périmée/disposée, erreur principale traduite sans exposer détails réseau. Réponse ID/type et titre validés, compléments vérifient forme et identité lorsqu'elle est fournie. Région exacte, aucun repli pays arbitraire, lien offre limité à HTTPS TMDb et vidéos YouTube aux identifiants valides.
- `media_details_model.dart` et écran distinguent chargement, compléments indisponibles et disponibilité régionale (ex. FR, région actuellement configurée non nécessairement celle de l'utilisateur). Affichage non vérifié plutôt qu'une fausse absence, réessai proposé sans masquer le titre en cas d'échec partiel. Suppression du double chargement lors de l'ouverture.
- 5 tests ciblés (3 défauts, base disponible avant endpoint lent, lien suspect et identité incorrecte). Suite 107/107 Flutter exit0 ; analyse exit1 210 infos, 0 erreur/avertissement. API mockée, aucune donnée réelle, backend inchangé depuis Q3B.
- Prochaine vérification : normalisation des fiches et affichage des images TMDb / AniList (genres, dates, scores, synopsis) ; région à faire choisir par l'utilisateur, recettes services réels/physiques et CI non vérifiées. Aucune fusion, production ou dépense.

### 2027-01-02 — Lot T : fidélité du catalogue TMDb / AniList et affiches
- Parent S `e353fd01acaaa20bbf5510cc25150617e198baa8`. Quatre régressions reproduites : métadonnées AniList perdues, série envoyée vers mauvais type et genres non lus, ligne invalide cassant tout catalogue, URL absolue AniList préfixée par TMDb.
- `content_repository_impl.dart` normalise les contrats connus sans inventer : score AniList /10, genres par nom, synopsis texte (markup simple nettoyé), bannière, épisodes/saisons, durée TV, date complète seulement si réelle (préserve année si mois/jour absents ; ignore date artificielle historique January 1 quand start_date existe). Canonical série→tv, identité et titre vérifiés, résultats mixtes valides conservés et dédupliqués par type/ID, faux succès/échec distingués, erreurs sans contenu sensible. Types de catalogue non démontrés restent à auditer.
- `tmdb_image.dart` préserve URL HTTPS absolue valide et convertit chemins TMDb relatifs, rejette HTTP, schémas non réseau, autorités relatives, chemins traversants et URI malformées. `PosterCard` normalise tous les appels, y compris recherche ; recommandations et ancien détail ne double-préfixent plus AniList. Pas de nouvelle dépendance.
- 6 tests ciblés (4 rouges initialement, réponse invalide vs vide et identité/date/score), suite finale 113/113 Flutter exit0, analyse exit1 206 infos seulement (0 erreur/avertissement). Données synthétiques et API simulée ; pas de fournisseur réel. Backend inchangé depuis Q3B, catalogue fallback côté serveur encore à revoir.
- Non vérifiés : visuels sur appareil, catalogue réel, format comics, données anciennes du modèle collection, API production et CI. Aucune fusion/publication/dépense.

### 2027-01-02 — Lot U1 : contrat de recherche serveur et suggestions
- Parent T `6fdfdc3bfe2df6cdbc80b20fb6da54762166ea20`. Trois tests rouges : panne du fournisseur retournait un succès vide, recherche partielle sans indication, suggestions AniList perdues car le titre transformé est une chaîne et non un objet ; filtres avancés n'étaient pas appliqués.
- `app/services/catalog_search.py` factorise les deux routes de recherche et suggestions, sélection correcte TMDb/Anime/Manga, sources simultanées pour tous types, validation des formes/identités, résultat dédupliqué par type/ID. 503 si toutes sources demandées échouent, succès vide seulement si réponse valide, partial/unavailable_sources explicites si autre source réussit, sans erreur upstream sensible. Filtres année/genre/note conservateurs (uniquement données confirmées, pas de donnée inventée), note AniList /10.
- `anilist_service.py` rejette les erreurs GraphQL même HTTP 200 et forme de recherche invalide. Suggestions catégorie optionnelle backward compatible ; Flutter envoie type choisi, évite fournisseurs inutiles et valide longueurs saisie 2–100 (suggestions max 50). Titre normalisé correctement.
- Tests: 5/5 ciblés API simulée, backend complet 130/130 avec Auth+Firestore démo (exit0, arrêt propre), Flutter 114/114 exit0, analyse exit1 206 informations, 0 erreur/avertissement. Lint Python erreurs fatales exit0. Aucune requête réelle aux fournisseurs, aucune règle Firebase déployée.
- Limites : catalogue fallback non borné et filtres discovery en cas de panne à traiter en U2 ; filtres avancés n'incluent pas un titre dont la donnée n'est pas disponible ; production, appareil, CI et coûts réels non vérifiés. Aucune fusion/deploiement/dépense.

### 2027-01-02 — Lot U2 : repli du catalogue borné et transparent
- Parent U1 `92b76b8c7be79cd2d73417039391ca908742f1ee`. Quatre tests rouges : lecture intégrale du cache, faux succès cache vide ou page 2, filtres discovery ignorés lors du repli, date AniList artificielle du 1er janvier.
- `content.py` filtre type et limite à 100 documents Firestore avant stream, exécute SDK synchrone en pool de travail, déduplique identité type/id, valide les données et limite à 50 titres retournés. Cache vide/panne totale donne 503 ; demandes de page non première ou de filtres non garantis ne sont jamais remplacées par résultats sans rapport. Date AniList exacte seulement si composants connus et valides.
- Flutter transporte le marqueur éphémère isCatalogFallback (non persisté), Accueil affiche clairement catalogue temporaire et évite un classement faussement actualisé, rail sans numéros si repli ; films/séries alias tv cohérent.
- Tests : 4/4 ciblés backend (Firestore mock vérifie filtre/limite, panne, filtre, date), backend complet 134/134 Auth+Firestore démo (exit0), 2 nouveaux tests Flutter dont libellé widget, suite 116/116 exit0 et analyse exit1 206 infos, aucune erreur/avertissement. Lint fatal Python exit0. Aucune requête réelle fournisseur, règles déployées inchangées.
- Restent non vérifiés : requête de cache sur base nommée réelle/index, consommation cache en charge réelle, fournisseurs, CI, appareil et production. Aucune fusion, publication, paiement ou donnée réelle.

### 2027-01-02 — Lot X : confidentialité des diagnostics
- Parent U2 `59c6f69d96ba0fc9c4222332948a50290f750e14`. Défaut P0 : manifeste Crashlytics automatique true, callbacks Dart enregistraient erreurs brutes et switch local sauvegardait true par défaut sans agir sur SDK. Deux tests rouges (nouvelle installation et ancien true ne constituent pas un consentement).
- Android manifeste et iOS Info.plist désactivent collection Crashlytics automatique ; Android performance automatique désactivée. `CrashReportService` n'active jamais l'envoi automatique, vérifie disponibilité/collection SDK désactivée, requiert nouveau consentement local v2 explicite pour diagnostics, ignore l'ancienne valeur, efface rapports en attente avant nouvel opt-in, enregistre uniquement catégorie générique + stack lorsqu'autorisé. Envoi manuel uniquement après confirmation UI ; révocation invalide une vérification en vol, défaut SDK fail closed. Réinitialisation préférences revient à OFF. Les SDK peuvent conserver des rapports localement ; aucune garantie d'effacement d'un rapport déjà transmis.
- UI distingue préférence locale/visibilité serveur non confirmée, personnalisation avancée non active, et transmission aux services de compte/catalogue. Pas de promesse absolue non vérifiée de confidentialité.
- Référence officielle [Firebase Flutter opt-in](https://firebase.google.com/docs/crashlytics/flutter/customize-crash-reports) : une désactivation runtime d'automatique peut attendre le prochain lancement ; [Firebase Android API](https://firebase.google.com/docs/reference/android/com/google/firebase/crashlytics/FirebaseCrashlytics) documente envoi manuel et effacement des rapports en attente. Le service refuse de confirmer prêt si SDK rapporte toujours automatique.
- 5 nouveaux tests (défauts rouges, nouveau consentement et envoi distinct, révocation concurrente, SDK non prêt) ; 121/121 Flutter exit0, analyse exit1 206 infos, 0 erreur/avertissement ; 3 assertions de configuration Android/iOS indépendantes. Aucun rapport réel envoyé, SDK réel/recette réseau/appareil non exécutés. Backend et règles inchangés depuis U2 ; aucune fusion ni production.
- Risques : vérifier manifeste fusionné et SDK réel sur appareil avant release, en particulier ancienne installation, redémarrage, activation manuelle et confidentialité/Google Play Data Safety. Ne pas affirmer qu'un envoi est livré sur simple retour SDK. La politique publique demeure à valider.

### 2027-01-02 — Lot Y : progression fiable, isolée par compte
- Parent X `0ca168bbebc09e519428416480e95e7e8242d927`. Trois défauts reproduits : certaines requêtes XP/badges/streak/quiz n'étaient pas liées au UID attendu, l'ancienne réponse écrasait la nouvelle, un corps malformé remplaçait un XP vérifié par zéro.
- Les réponses privées de `gamification.py` incluent le UID dérivé de l'authentification (compatibilité additive), les appels Flutter utilisent l'UID attendu. L'ancien type leaderboard incorrect est aligné à la réponse map (classement serveur non implémenté, ne pas afficher de données fictives).
- `gamification_provider.dart` instance et mémoire séparées par compte, initialise à partir du profil du même compte et demande les stats serveur ; actualisation lors du changement des données profil pertinentes. Stats/badges inclus et historique XP chargés en parallèle deux appels, confirmation HTTP/UID/format, génération de requête, conservation dernière preuve en cas d'échec, pas d'XP inventé. Niveau restant non négatif, interface Accueil/Profil/Progression signale l'état non actualisé. Actions de progression/quiz du provider vérifient compte/réponse.
- Validation : 5 nouveaux tests Flutter (3 régressions, changement de compte et réponse d'un autre UID), 126/126 suite finale exit0 ; analyse exit1 207 informations seulement (0 erreur/avertissement). Test backend propriétaire 1/1 synthétique ; suite 135/135 Auth + Firestore démo (exit0 et arrêt propre) ; lint fatal Python exit0. Aucun compte réel ni production, règles inchangées.
- Restent à traiter : catalogue quiz et écran QuizScreen utilisent un autre fournisseur de données non lié au compte (lot suivant) ; adapter les anciens clients au contrat additif lors de recette, CI/appareil et serveur réel non vérifiés.

### 2027-01-02 — Lot Z : identité des quiz et confidentialité du résultat
- Parent Y `102affc39c26bacc5ebf89dc0d55ca7a31ab32e3`. Deux tests reproduisent la sélection du mauvais quiz lors d'une collision numérique film/série, ainsi que l'absence du UID attendu dans les quatre requêtes quiz.
- Catalogue et historique sont isolés par compte, contrôlent UID dérivé de l'auth et HTTP, ignorent les actualisations tardives. Le type canonique fait partie des correspondances et de la route ; série/tv alias, aucun choix ambigu ni quiz par défaut arbitraire. Repli TMDb réservé film/série. Feuille collection attend catalogue et protège contre double ouverture.
- Le serveur ne transmet qu'une liste blanche de champs de question et refuse un quiz malformé au lieu de déplacer silencieusement les index. Réponses, correction et explication disponibles après validation seulement. Les API incluent le UID authentifié (additif). L'écran fixe le propriétaire, supprime les réponses/résultat et arrête le chronomètre au changement de compte, ignore la soumission tardive. Il vérifie l'identité et la forme du résultat avant de l'afficher.
- Le résultat du premier quiz reste immuable : un rejeu renvoie explicitement un résultat déjà enregistré, sans présumer d'un nouveau score ni de nouveaux XP, sans afficher une correction des nouvelles réponses avec des résultats anciens. Les explications sont conservées dans les nouvelles corrections serveur. Aucun changement de barème.
- Validation : 4/4 Flutter ciblés dont widget changement de compte pendant soumission ; 130/130 suite complète exit0, analyse exit1 211 informations, aucune erreur/avertissement. 21/21 tests backend ciblés, 136/136 suite backend complète Auth + Firestore démo (exit0, arrêt propre), lint Python erreurs fatales exit0. Aucun accès aux données réelles ni règles déployées.
- Restent à vérifier : seeds réelles et questions historiques, tests de charge/pagination du catalogue et historique, intégration clients plus anciens, CI, appareils physiques et backend de production. Aucun merge, déploiement ou achat.

### 2027-01-02 — Lot AA : progression indépendante de la collection
- Parent Z `ea2e6db5a4ceb875ba3da0a2367a8af412047d54`. Test rouge : une réponse progression vide écrasait 42 XP vérifiés par zéro ; réponse d'un autre UID également non contrôlée. L'appel progression bloquait la fin du chargement de la collection et des mutations confirmées.
- `CollectionNotifier` calcule les métriques locales immédiatement et actualise les XP de façon indépendante. Il accepte uniquement un entier positif ou nul et le UID courant, conserve les dernières données en cas d'erreur avec `hasConfirmedXp=false`, ne présente pas zéro XP avant preuve. Les réponses tardives sont ignorées et les erreurs indépendantes de la collection préservées. L'alias série/tv est comptabilisé.
- `GamificationEngine` exige un HTTP 200 et un corps de statistiques, et ne journalise plus les messages bruts d'erreurs réseau.
- Validation : 21/21 tests collection, dont deux nouveaux contrôles (réponse incorrecte, chargement malgré progression suspendue et réponse tardive) ; 132/132 tests Flutter exit0 ; analyse exit1 212 informations, 0 erreur/avertissement. Backend et règles inchangés depuis Z (136/136 backend démo et 23/23 règles depuis Q3B).
- CI, charge réelle, appareil et production non vérifiés. Aucune fusion, dépense, publication ou manipulation de données réelles.

### 2027-01-02 — Lot AB : confidentialité des diagnostics d'authentification Flutter
- Parent AA `0df5f864426d78715cbd993e71c864b22fd0542d`. Test rouge sur adresse de réinitialisation de mot de passe journalisée en clair (adresse factice). Audit statique : erreurs SDK brutes, détails PlatformException, UID et chemins réseau privés également transmis aux diagnostics, et exceptions non contrôlées affichées à l'utilisateur.
- `auth_repository_impl.dart` conserve codes Firebase reconnus, catégories/étapes et HTTP status, sans e-mail, messages bruts, détails ou pile jointe. Les cas connus sont mappés explicitement (dont session ancienne et erreur réseau); rejet non reconnu générique. Le signal de suppression partielle connue reste explicite, mais corps serveur arbitraire jamais affiché.
- `auth_provider.dart` ne journalise pas UID, erreur brute ou message d'échec ; messages d'exception contrôlés, représentation d'état sans donnée personnelle. `dio_client.dart` diagnostics debug limités à méthode, statut et catégorie, sans chemin, requête ni message d'exception. Préservation des comportements d'auth et des barrières de compte.
- Validation : 39/39 auth/réseau, dont trois nouveaux tests (adresse/erreur SDK, exception Google, chemin et corps synthétiques). 135/135 suite Flutter exit0, analyse exit1 219 infos et zéro erreur/avertissement. Backend/règles inchangés (136/136 et 23/23). Aucun rapport réel ni connexion réelle exécutés.
- Limites : audit non exhaustif des autres loggers, collecte SDK réelle/interface fournisseur et CI/appareil non vérifiés. Le logging backend et les bibliothèques HTTP font l'objet du prochain lot. Aucun changement production, fusion ou dépense.

### 2027-01-02 — Lot AC : confidentialité des journaux backend
- Parent AB `03886761b4ade549255f32469a9205a82d5329ff`. Deux défauts reproduits sur données factices : identifiant de requête et informations privées injectables dans logs HTTP ; corps d'erreur amont YouTube journalisé. Les URL HTTPX (clés API dans query), traces Redis et exception ASGI brutes pouvaient aussi exposer des informations.
- Journaux requête limités à méthode reconnue, route déclarée (template), durée et statut. ID de corrélation généré côté serveur au lieu de réutiliser la valeur arbitraire reçue; pas d'IP, User-Agent, query, chemin concret ni texte d'exception. Le code de limitation des requêtes conserve sa logique IP sans la journaliser. Erreur 500 générique, même en développement.
- HTTPX/HTTPCore logs URL désactivés par niveau; Uvicorn access log désactivé dans configuration, exécution directe, Docker et Compose. Les exceptions ASGI ne sérialisent plus leur texte brut dans le logger filtré. YouTube conserve le statut numérique sans corps ni exception brute ; Redis et AniList n'exposent pas les détails SDK/configuration.
- Validation : 21/21 backend ciblés (4 nouveaux contrôles confidentialité, rate limiter, test redaction historique). Première suite complète a signalé un test de format du logger ; conservé le statut numérique sans données privées et relancé. Suite finale 140/140 Auth+Firestore démo exit0, arrêt propre, lint Python fatal exit0. Flutter inchangé depuis AB (135/135) ; règles 23/23 depuis Q3B.
- Limites : Sentry, autres endpoints exposant des exceptions, infrastructure et anciens logs réels non audités ici; aucun rapport ni requête fournisseur réelle. Le comportement Docker/Compose est contrôlé statiquement, images et hébergement réels non testés. Aucune fusion, déploiement ou dépense.

### 2027-01-02 — Lot AD : fiabilité des réponses de catalogue et confidentialité
- Parent AC `3be9839b67e9ea32650d28f0debe8dea45e30098`. Trois tests rouges : erreur du cache bloquant le titre disponible, cache mauvais ID retourné comme bon titre, panne fournisseur rapportée comme 404 et exception brute potentiellement sensible.
- Détails films/séries/anime/manga : cache Firestore consulté dans pool de travail et facultatif; on valide ID, titre, type applicable et absence de marqueur adulte avant d'utiliser/cacher la réponse. Panne du cache ne masque pas une réponse fournisseur valide. Corps provider malformé/identité différente rejetés, jamais cachés.
- Erreurs content et proxies : réponses génériques ; 404 réservé à HTTP 404 fournisseur ou absence AniList explicite (null Media dans réponse data structurée), 503 autres pannes. Requête proxy invalide 400 générique. Routes YouTube ne transmettent plus les exceptions brutes. Aucun nouveau service ni déploiement.
- Validation : 16/16 tests ciblés, 5 nouveaux tests sur panne cache, collision ID, erreur sensible, donnée provider invalide, distinction AniList explicite. 145/145 backend avec Auth et Firestore démo exit0, arrêt propre, lint fatal Python exit0. Flutter inchangé 135/135, règles 23/23.
- Limites : réponse provider réelle, contenu cache historique et quotas non vérifiés. YouTube peut toujours transformer une indisponibilité en résultat vide et le format détails vidéo reste à corriger dans lot dédié ; proxies legacy et Sentry à réviser. Aucune donnée réelle, fusion, paiement ni publication.

### 2027-01-02 — Lot AE : fiabilité et maîtrise du cache YouTube
- Parent AD `a0a38bfa570367de51b6b6e338e1a1b095d47aee`. Quatre tests rouges : panne search présentée comme 200 vide, détails vidéo individuels échouant car dict indexé comme liste, statistiques absentes transformées en zéro, cache montant à 600 entrées sans borne.
- Panne upstream et format invalide déclenchent indisponibilité contrôlée (503 au niveau route). Recherche vide confirmée mise en cache. Détail individuel renvoie un objet vidéo conforme, identifiant 11 caractères validé avant appel. Une panne d'enrichissement préserve recherche confirmée, marque `detailsConfirmed=false`, statistiques non connues null, pas de cache de résultat partiel. Aucun faux not-found sur panne.
- Cache mémoire LRU plafonné à 256 entrées par processus, TTL basé sur monotone, expiration purgée lors insertion. Aucune tâche périodique ou achat de quota. Les tests historiques de redaction sont adaptés au contrat d'indisponibilité explicite, et continuent de contrôler l'absence de clé/corps brut.
- Validation : 17/17 ciblés, 6 nouveaux contrôles YouTube, 151/151 suite backend Auth+Firestore démo exit0, arrêt propre ; lint fatal Python exit0. Flutter inchangé 135/135 ; règles 23/23. Aucune requête réelle YouTube, aucun débit, aucune licence ou accès aux vidéos modifié.
- Limites : cache distribué et limites de quota fournisseur réelles non vérifiées; ancienne route détails Flutter lance quatre catégories parallèles et mérite une recette dédiée. Sentry et proxies legacy restent à traiter. Aucune fusion/production.

### 2027-01-02 — Lot AF : Sentry backend, consentement opérationnel et données minimales
- Parent AE `929545e075951f882c08ba9024e4bfa1bcb92acd`. Test rouge : l'ancien filtrage Sentry supprimait quelques en-têtes mais conservait URL/query, utilisateur, breadcrumbs, erreur brute, variables et contextes de pile.
- `SENTRY_ENABLED=false` par défaut ; DSN seul ne déclenche pas collecte. Initialisation requiert les deux paramètres, échec n'empêche pas l'API. Intégrations automatiques, traces, sessions et breadcrumbs désactivés, collecte SDK des corps/en-têtes/URL/identité/variables désactivée, hooks log/métrique/check-in abandonnent les événements. Capture d'erreur explicite uniquement si activée.
- Filtre final reconstruit une liste blanche minimale (ID événement, timestamp valide, environnement/version contrôlés, type d'exception et coordonnées de code applicatif validées) sans message brut, chemin local, utilisateur, contenu requête, extra ou valeurs de variables. Conservation de la capacité à diagnostiquer une erreur sans exposer de données personnelles brutes.
- Compatibilité réelle de la configuration vérifiée avec SDK Python 3.1.0 instancié sans DSN ni transport ; opt-in testé avec initialiseur simulé, aucun appel Sentry réel. Documentation exemple/README alignée, aucun DSN ni secret ajouté.
- Validation : 9/9 tests ciblés, dont 3 nouveaux contrôles ; 154/154 backend Auth+Firestore démo exit0, arrêt propre, lint fatal Python exit0. Flutter 135/135 et règles 23/23 inchangés. Envoi réel, CI, hébergement, conformité/consentement final non vérifiés. Aucun déploiement/activation/dépense.

### 2027-01-02 — Lot AG : disponibilité réelle des dépendances et diagnostics de développement
- Parent AF `967f6fcd3d404efa0b6b5329b0c336f5d3cea16c`. Trois défauts reproduits : readiness déclarée malgré Firestore inaccessible (SDK seulement initialisé), tentative Redis inutile en mode mémoire, Redis obligatoire défaillant considéré prêt hors production.
- `/health/ready` lit un seul document technique fixe (sans écriture ni lecture de données utilisateur) dans la base explicitement configurée, avec timeout et aucun retry, via pool de travail ; SDK initialisé affiché distinctement. Redis uniquement si configuré comme stockage de limitation, timeouts connect/lecture et ping/fermeture bornés. En production, readiness refuse stockage mémoire ou fallback permissif; l'API n'est pas déclarée prête avec dépendance obligatoire inaccessible.
- Probe en lecture seule mutualisée par verrou et cache 30 secondes par processus (état contrôlé horodaté, coût potentiel après activation de production; quota à valider avant déploiement). Ne constitue pas une validation Firebase Auth réelle ou des règles déployées.
- Diagnostic dev de clé interne ne renvoie plus aucun préfixe. Diagnostic Sentry exige clé interne et opt-in; routes restent enregistrées uniquement en développement. Aucun appel réel Sentry ou Redis.
- Validation : 30 tests ciblés réussis et 1 opt-in emulator non exécuté dans ce lot ciblé ; suite complète 161/161 Auth+Firestore démo exit0, incluant l'essai lecture sentinelle loopback sans écriture, arrêt propre, lint fatal Python exit0. Flutter 135/135 et règles23/23 inchangés.
- Limites : quota et base réelle, Redis réel et reprise du limiter après panne, CI et production non vérifiés. Aucun déploiement, dépense ou manipulation des données réelles.

### 2027-01-02 — Lot AH : limitation de requêtes résiliente et confidentielle
- Parent AG `1e7cad9879ca8c07eb38a965b6af5fa136500787`. Trois régressions reproduites : fallback Redis permanent même après retour du service, clés Redis exposant UID/IP, configuration mémoire en production acceptant trafic malgré readiness négative.
- Limiter reprend Redis après un délai de 30 secondes, une seule tentative de reprise simultanée, évaluation et format de réponse bornés ; après panne, fail-closed si fallback interdit, sinon mémoire bornée uniquement hors production. En production, stockage partagé Redis sans fallback exigé : une erreur de config refuse le trafic non infrastructure par 503. La logique quota/refill existante reste intacte. Les sondes publiques ne déclenchent pas validation Firebase à cause d'un en-tête arbitraire ; /health/auth reste soumis au quota.
- Les clés quota utilisent HMAC SHA-256 avec domaine de séparation et secret JWT, scope user/IP distinct; pas d'UID ni d'IP en clair. Nouvelle version de clé et rotation du secret réinitialisent les compteurs éphémères (TTL limité), pas de données utilisateur migrées.
- Validation : 26/26 ciblés, 1 opt-in Firestore non exécuté dans ciblé ; cinq nouveaux tests (recouvrement, pseudonyme, config production, single-flight, sondes). Suite complète 166/166 Auth+Firestore démo exit0, arrêt propre, lint fatal Python exit0. Redis est simulé (binaire Redis non disponible ici), Lua/distribution et charge réelle restent non vérifiés. Flutter 135/135 et règles23/23 inchangés.
- Aucun provisionnement, aucun accès Redis/Firebase réel, aucune fusion, déploiement ni dépense. Validation de quota et d'un service réparti restent prérequis avant production.

### 2027-01-02 — Lot AI : preuve d'authentification unique par requête et quota légitime
- Parent AH `39374de44db6176eb5f473d91d0011b3885dbb2b`. Trois régressions reproduites : double validation Firebase par middleware+dépendance, JWT signé mais révoqué sélectionnant le quota d'un compte, erreur d'infrastructure Firebase présentée comme token invalide.
- Résolution commune : un JWT backend doit encore correspondre à compte et session actifs, seuls tokens access admis; Firebase vérifie révocation comme avant. La preuve (ou l'erreur) n'est réutilisée que dans le contexte de la requête et pour l'empreinte exacte du bearer, jamais entre requêtes. Middleware assigne UID quota uniquement après authentification complète, pas d'email dans état quota. Firebase-only rejette toujours JWT backend, garde admin Firebase top-level conservée.
- L'échec SDK/initialisation Firebase renvoie 503 contrôlé sans détail brut, invalidité/révocation connue 401. Auth optionnelle ne transforme plus panne 503 en absence d'identité. Pas de changement du barème de progression ni production.
- Validation : 40/40 ciblés, cinq nouveaux tests (vérification unique, token révoqué, panne, digest lié au bearer, JWT session unique/Firebase-only). Des erreurs de construction intermédiaires ont été corrigées, contrôles admin et clé interne historiques réexécutés. Suite 171/171 Auth+Firestore démo exit0, arrêt propre, lint fatal Python exit0. Flutter 135/135 et règles23/23 inchangés.
- Limites : mitigation admission avant authentification et charge réseau Redis/Firebase réels à vérifier, ainsi que CI et production; aucune donnée réelle, dépense, fusion ni publication.

### 2027-01-02 — Lot AJ : proxies de catalogue hérités à périmètre contrôlé
- Parent AI `2fdc753bad73adc2ec4bd60436f87131542208a8`. Trois tests rouges : endpoints TMDb non-catalogue et paramètres sensibles passaient, search ne forçait pas include_adult=false, documents GraphQL AniList arbitraires transmis sans révision. Aucun appel legacy raw proxy trouvé par recherche dans le client Flutter actuel ; clients anciens/Android Native non certifiés sur ce contrat.
- TMDb limite le chemin aux familles de lecture catalogue explicitement listées, paramètres reconnus et bornés (page, query, langue, années, filtres, champs append sûrs), sans doublon ni credential fourni par client, include_adult false sur recherche/discovery. Cas catalogue historiques vérifiés conservés.
- AniList conserve l'endpoint legacy mais refuse par défaut les documents : `ANILIST_PROXY_QUERY_HASHES` vide. Un document query exact SHA-256 révisé par propriétaire est requis, taille query/variables bornée, variables type/valeur contrôlées, mutation refusée même hash présent. Aucun hash réel approuvé ou ajouté. Utiliser les endpoints catalogue typés pour le flux normal.
- Validation : 16/16 tests ciblés, quatre nouveaux contrôles (chemins/params interdits, lecture valide, garde query/variables et mutation), tests AD adaptés au proxy approuvé simulé; 175/175 backend Auth+Firestore démo exit0, arrêt propre, lint fatal Python exit0. Flutter 135/135, règles23/23 inchangés.
- Limites : compatibilité des anciens clients et contrats réellement nécessaires à décider avant release, quota provider réel, CI et production non vérifiés. Aucun appel fournisseur réel, aucune activation de hash, aucun changement Native, aucune fusion/dépense/déploiement.

### 2027-01-02 — Lot AK : détails Flutter hérités, réactivité et vidéos à la demande
- Parent AJ `6f7ffcf2662cd4125c350d19e5293965bc20b70f`. Deux tests rouges : panne crédits effaçait le titre valide ; ouverture de la route legacy déclenchait quatre recherches YouTube sans action. Navigation actuelle utilise surtout MediaDetailsScreen ; route /details conservée, aucune fonctionnalité supprimée.
- Titre confirmé par ID/type affiché dès sa disponibilité; crédits et similaires indépendants, réponse ancienne ignorée par génération, route rechargée si identité change. Erreurs brutes non journalisées. Les quatre onglets visibles restent accessibles, recherche seulement suite au tap/CTA; état distinct non demandé/chargement/erreur/vide/données, pas de double appel ni résultat rattaché au mauvais titre. Les données vidéos confirmées restent exposées dans l'ancien modèle pour compatibilité.
- Identifiant YouTube 11 caractères et titre requis, doublons ignorés, URL et miniature limitées à une origine vidéo attendue et fallback fiable. Aucun appel provider réel. Les erreurs de catégorie n'effacent pas les autres onglets ou le titre.
- Validation : 5/5 tests nouveaux (panne optionnelle, zéro recherche automatique, double/requête tardive et retry, widget interaction, validation vidéo/thumbnail), 140/140 tests Flutter suite exacte après lint exit0 ; analyse exit1 225 infos, zéro erreur/avertissement. Backend 175/175 et règles23/23 inchangés.
- Limites : CI, Android 10 réel, trafic/quota fournisseur et capture finale sur appareil non vérifiés. Aucune fusion, publication, achat ou requête réelle.

### 2027-01-02 — Lot AL : progression Quiz et objectifs sans récompenses fictives
- Parent AK `9efe3fe635f49e1e0916fc7681d257b85945ebda`. Deux tests rouges : objectifs personnels annonçaient des paiements XP qui n'existent pas côté serveur ; anciens champs quiz d'une collection étaient comptés comme tentatives actuelles, contrairement à l'historique serveur.
- Les trois vues Accueil/Profil/Progression utilisent le même catalogue/historique quiz scoped UID, une seule instance par compte. Les scores reposent uniquement sur une liste confirmée d'ID uniques et scores 0–100 ; historique absent/malformé explicitement non actualisé, sans moyenne/record inventés. Quiz Studio ne prétend plus « 15 quiz » ni « +60 XP ». Suggestions personnelles déterministes et objectifs locaux clairement distincts des récompenses server ; pas de bonus vitesse non implémenté.
- Le catalogue backend transmet `max_xp` dérivé de la règle serveur actuelle, sans changement de barème ; carte quiz détail montre le maximum seulement confirmé et non déjà terminé, résultat déjà acquis identifié via historique. Les objectifs restent visibles sans XP fictifs.
- Validation : 17/17 tests ciblés après adaptation du test widget pour utiliser un faux catalogue (l'ancienne suite avait des timers Dio pendants du nouveau provider) ; 144/144 suite Flutter exacte exit0, analyse exit1 227 infos, 0 erreur/avertissement. 21/21 backend ciblés et 175/175 suite Auth+Firestore démo exit0, arrêt propre, lint fatal0 ; règles23/23 inchangées. Aucun appel réel.
- Limites : pagination bornée du catalogue/historique à traiter avant release, badge progress et durée/rating locaux à auditer séparément, CI/appareil et données réelles non vérifiés. Aucune fusion, publication ni dépense.

### 2027-01-02 — Lot AM : pagination Quiz et historique incomplet explicite
- Parent AL `9b6949731711ba608540ee9aa828c8006e22f9c9`. Défaut reproduit : le serveur ignorait limit, chargeait tout le catalogue/historique et retournait zéro pour score absent. La consultation plus fréquente depuis Accueil/Profil imposait une borne de lecture.
- Les deux endpoints utilisent page ordonnée par ID, limit 1–100 (50 défaut), lecture limit+1, curseur existant et lié à la collection (historique par UID), SDK en pool de travail, timeouts et retry off. Pagination has_more/next_cursor explicite. Score, XP et compteurs historiques non valides sont null, pas zéro inventé.
- Flutter vérifie HTTP/UID, taille, IDs uniques et progression du curseur à chaque page, maximum 10×50 par flux, ignore pages de compte/époque ancienne. Signale catalogue/historique partiel ; sélection implicite refusée si catalogue incomplet, titres encore visibles au Hub avec état indisponible si quiz non exploitable. Pas de précision/XP totale ni de récompense prétendue si preuve insuffisante. Méthodes legacy refusent liste partielle plutôt que faux succès.
- Validation : 22/22 backend ciblés + 1 test opt-in démo, suite complète 177/177 Auth+Firestore démo, lecture et pagination réelles d'une base nommée démo avec propriétaires synthétiques isolés (création/cleanup de données factices), exit0, arrêt propre et lint fatal0. 11/11 Flutter ciblés (dont garde 10 pages), 145/145 suite exacte exit0, analyse exit1 233 infos 0 erreur/avertissement.
- Limites : le cache navigable reste borné à 500 documents par flux (pagination interactive au-delà à concevoir) ; clients anciens qui ignorent metadata doivent être recettés. Index/quota base réelle, appareil, CI et production non vérifiés. Aucune donnée réelle, fusion, déploiement ou dépense.

### 2027-01-02 — Lot AN1 : mesures de collection sincères
- Parent AM `fe464e5d2c3390b8111bc1199f54096e6273686d`. Deux tests rouges : durées inventées pour films sans métadonnées/A voir (240 min au lieu de zéro), durée d'épisode série ajoutée à la durée de film (130 min au lieu de 90).
- Durée des films vus calculée uniquement à partir des métadonnées positives renseignées ; aucune durée imputée aux séries, livres ou liste A voir. Périodes seulement à partir de la date de visionnage explicite, locale, non future, limites calendaires inclusives. Valeur indisponible explicite sans durée confirmée. Ce n'est pas du temps de lecture mesuré.
- Notes catalogue valides uniquement, humeur séparée ; origine déclarée uniquement, langue non assimilée à un pays. Activité de collection sans date inventée, libellé d'événement non déduit de statut favoris/avis ; titres conservés. Pourcentages normalisés sur tous les genres renseignés, reste Autres. Résumé distingue titres vus et titres archivés. Boutique fictive conservée comme concepts non disponibles, sans tarif ni promesse de récompense.
- Validation : 5 nouveaux tests Flutter (durée inconnue, durée film vs épisode, date future, genres omis, activité non inférée), suite complète 150/150 exit0 après corrections de lint, analyse exit1 225 informations, zéro erreur/avertissement. Backend 177/177 et règles23/23 inchangés. Mesure réelle de lecture et recette appareils non disponibles ; badge serveur et accessibilité compacte à contrôler distinctement. Aucune fusion, donnée réelle, publication ou dépense.

### 2027-01-02 — Lot AN2 : badges qualifiés par le serveur, XP réellement attribué
- Parent AN1 `e9076b86f2e413fc31add8873429697f8f1715b9`. Tests rouges : aucun contrat badge_progress serveur ; un item À voir client ou un seul quiz parfait affichait 100 % au lieu de progression inconnue ou 1/10.
- Les 14 règles canoniques partagent une définition de compteur/objectif/plafond entre déblocage transactionnel et GET stats. Le barème et plafonds existants restent intacts. Valeurs historiques malformées ne qualifient pas le succès. Pas de nouvelle règle genre_diversifier ; concept non actif clairement indiqué.
- Flutter vérifie les champs de progression issus du même compte ; ancienne réponse sans preuve ou invalide n'affiche aucun pourcentage inventé. Badges verrouillés affichent maximum possible seulement renseigné ; pour badge acquis, XP effectivement attribué si connu, y compris zéro au plafond quotidien, sinon état acquis sans XP revendiqué. Descriptions distinguent titres vus de la liste À voir.
- Tests : 24/24 backend ciblés, dont seuil quiz 10 et plafond transactionnel, 23/23 Flutter ciblés dont preuve inconnue/malformed/ancien contrat, suite 180/180 backend Auth+Firestore démo exit0 arrêt propre ; 152/152 Flutter post-lint exit0, analyse 224 infos 0 erreur/avertissement, lint Python fatal exit0 ; règles Firestore23/23 inchangées. Aucun changement de données réelles, déploiement, achat, fusion. Appareil et CI non vérifiés.

### 2027-01-02 — Lot AN3 : détails média accessibles et robustes
- Parent AN2 `4709d34cb821dc3b02fb38afe9424862042d900e`. Quatre tests widget rouges : six débordements à 320 dp/texte x2 en clair et sombre (jusqu'à 538 px), actions non sélectionnables sémantiquement/non annoncées désactivées, exception inconnue affichée brute.
- Métadonnées, actions, mémoire personnelle, en-tête plateformes et historique adaptent leurs lignes au texte sans tronquer les actions. Chips 48 dp min avec état sélectionné/désactivé, pas d'animation si réduction des mouvements ; retour, partage, modification/suppression ont des libellés. Affiche/image fournisseur absente n'enclenche plus de requête vide. URL plateforme revalidée HTTPS/origine TMDb, erreur explicite si ouverture impossible, aucune navigation vers un lien non conforme. Exceptions inconnues remplacées par message sûr, erreurs connues lisibles préservées, écran erreur défilable.
- Contrôles : 5/5 widgets ciblés (deux thèmes, texte x2, sémantique, exception, lien externe factice refusé), sans appel réseau ni données réelles. Suite Flutter exacte 157/157 exit0, analyse exit1 184 informations, zéro erreur/avertissement. Backend 180/180 démo et règles 23/23 inchangés. Appareil/CI/production non vérifiés. Aucune fusion, signature, dépense ou publication.

### 2027-01-02 — Lot AN4 : progression premium responsive et séries sans pourcentage inventé
- Parent AN3 `827711d423f04bf5b329924329974129ae609479`. Tests rouges : dix débordements 320 dp/texte x2 sur chacun des thèmes, puis test ciblé indépendant montre 60 % de progression d'une série fictive sans donnée d'épisode regardé (calcul modulo du nombre d'épisodes).
- Les onglets restent lisibles, sémantique sélection et cibles 48 dp ; cartes métriques adaptatives en fonction de largeur/échelle de texte, identité et légendes flexibles, graphiques côte à côte ou empilés selon contraintes, rails élargis au texte. Les CTA historiques sans action ne se présentent plus en faux boutons. Les deux thèmes et toutes les sections testés avec navigation réelle et scroll jusqu'en bas.
- Séries archivées sans prétendre qu'elles sont en cours ou connues à un épisode particulier ; progression non renseignée, compte d'épisodes catalogue seulement si disponible. Films archivés ≠ vus, objectifs personnels distincts des gains XP, badge récent uniquement acquis et daté, barres relatives au maximum de leur série de valeurs. Aucun ajout de paiement, données ou dépendance.
- Validation : 4 nouveaux widgets réels, 161/161 Flutter suite post-lint exit0, analyse 187 informations, zéro erreur/avertissement. Backend 180/180 démo et règles23/23 inchangés. Appareil, CI et production non vérifiés. Pas de fusion, dépense ou publication.

### 2027-01-02 — Lot AO : limiter les vérifications d'authentification avant leur exécution
- Parent AN4 `24392b32e90577d87476a5b733ef482d039d89c2`. Tests rouges : 121e requête portant un Bearer distinct sur même IP (X-Forwarded-For falsifié) acceptée ; production avec rate limit invalide exécutait le vérificateur de jeton avant de répondre 503.
- Middleware d'admission séparé avant UserContext, clé IP pseudonyme HMAC distincte du quota utilisateur. Valeurs par défaut 600/minute et burst120 configurables ; quota normal 100/min/burst20 inchangé et ses en-têtes préservés au succès. Pas de vérification token pour refus, production ferme en cas de stockage invalide/indisponible ; CORS, requête et cache headers conservés. Probes existants et CORS preflight inchangés, pas de stockage jeton/UID/IP brut.
- Validation : 34 tests ciblés réussis et 1 test nécessitant émulateur ignoré dans cette passe ; suite complète Auth+Firestore démo 183/183 exit0, arrêt propre ; lint fatal Python exit0. Simulation Redis (clé distincte, fail closed et headers), aucun Redis réel/charge/NAT mesurés. Flutter161/161 et règles23/23 inchangés. Seuil IP partagé à calibrer avant mise en ligne avec proxy vérifié. Aucun service ni coût ajouté, aucune fusion/production/donnée réelle.

### 2027-01-02 — Lot AP : Premium, droits et communication non trompeuse
- Parent AO `61044cbd782c09537300c1df56e6f3f1a5bafdf8`. Tests rouges : un ancien flag isPremium vrai (y compris expiré) accordait le gate local ; paywall 320dp texte x2 débordait. Aucun endpoint billing, contrat d'entitlement vérifié ou achat SDK validé ; anciens tarifs en dur et actions simulées non approuvés.
- L'écran premium reste présent et conserve son identité visuelle, mais comme aperçu de fonctionnalités à l'étude. Pas de prix en dur, de renouvellement annoncé, de checkout/restauration simulés ni de promesse de support. Achat explicitement indisponible. Profil et Paramètres ne montrent plus de PRO actif à partir du marker brut. Un marker historique reste une information non confirmée ; aucun droit payant n'est accordé par ce flag. Aucun changement de données, droits serveur ou restriction de fonctionnalités gratuites existantes.
- Validation : 3 nouveaux tests (flag passé/futur/sans expiration, écran compact sans prix ni bouton actif, statut non confirmé), 164/164 Flutter post-lint exit0, analyse 188 infos zéro erreur/avertissement. Backend183/183 démo et règles23/23 inchangés. Décision future indispensable : modèle économique et tarifs validés, SDK de paiement, contrat d'entitlement serveur authentifié, révocation/expiration et tests avant activation. Aucun coût, achat, fusion ou déploiement.

### 2027-01-02 — Lot AQ : confidentialité profil et ergonomie
- Parent AP `0dc354af022378f73a4c8deb7c2ab890d7f1ac47`. Défauts rouges : GET /users/{uid} renvoyait le nom/photo/statistiques d'un autre compte (200) alors que Firebase est owner-only et aucun consentement serveur de publication n'existe ; préférences analytics/personnalisation nouvelles étaient ON ; quatre débordements du profil compact 320dp texte x2 (jusqu'à 404px).
- La route legacy profil refuse désormais toute demande transversale avec 404 uniforme avant lecture (même réponse pour UID existant/inexistant), préserve le propriétaire, aucune donnée migrée. L'app ne présente plus la préférence privée locale comme une permission serveur. Mesures et personnalisation locales désactivées par défaut et lors du reset, choix historiques explicites conservés, aucune télémétrie nouvellement activée.
- Profil : titre/badges/nom adaptés, XP et en-têtes wrap, boutons 48dp minimum, menu à label flexible et activité datée lisible ; intitulé de niveau confirmé serveur prioritaire. Deux tests de profil réels clair/sombre 320dp texte x2 avec scroll jusqu'à déconnexion, sans requête réelle.
- Validation : 9/9 backend ciblés (lecture autre compte), 7/7 préférences et 2/2 profil widgets ciblés ; 184/184 backend complet Auth+Firestore démo exit0 et arrêt propre, 168/168 Flutter post-lint exit0, analyse 189 infos zéro erreur/avertissement, lint fatal Python0. Règles23/23 inchangées. Future publication publique uniquement après contrat de consentement, contrôle serveur, approbation et tests. Appareil/production non vérifiés. Aucune fusion, publication, donnée réelle ou dépense.

### 2027-01-02 — Lot AR : lecture et pagination réelle de l'historique
- Parent AQ `89f6fd0fba130f597f9070e814d3f028b3b7ca8b`. Défaut reproduit avec Firestore Admin SDK démo : GET historique échouait par AttributeError `Query.orderBy` (méthode JS inexistante en Python), alors que les tests antérieurs ne couvraient que mocks et écritures.
- Utiliser order_by date DESC puis ID DESC, filtres d'égalité UID et contenu, compatibilité lecture tv/series, borne limit+1, curseur doc vérifié appartenance/identité/date. Corps JSON liste préservé, en-têtes X-History-Has-More et X-History-Next-Cursor exposés CORS. Cursor incorrect, supprimé, autre titre/compte refusé uniformément. Aucun changement des données historiques.
- Flutter charge 100 éléments récents puis précédents à la demande (max 500 chargés dans cette vue), vérifie UID/type/ID exact du résultat et cohérence curseur, ne mélange pas comptes, n'écrase pas les preuves en erreur. Historique partiel explicitement montré, ancien serveur sans pagination et page pleine non assimilée à totalité ; insights ne prétendent pas total exact. Page vide et absence de curseur distinguent fin et inconnu.
- Plan d'index JSON proposé dans docs/firestore-viewing-history-index-plan.json, NON relié au déploiement Firebase : l'édition Enterprise Native n'ajoute pas automatiquement les index/ID final, la config publiée reste à vérifier. Sources : https://firebase.google.com/docs/firestore/enterprise/configure-indexes-json et https://firebase.google.com/docs/firestore/enterprise/pipelines-overview . Aucun index créé ou coût engagé.
- Validation : vrai test démo GET paginé stable sur dates liées, isolation UID/type/title, curseurs non autorisés et alias TV/series ; 185/185 backend complet Auth+Firestore démo, exit0 arrêt propre, lint fatal Python0. 4 nouveaux tests Flutter (pages, réponse mauvaise UID, changement compte, ancien contrat plein), 172/172 suite exacte exit0, analyse 188 infos zéro erreur/avertissement. Règles23/23 inchangées. Index/charge réelle, appareil, CI et production NON VÉRIFIÉS. Aucun déploiement/fusion/données réelles.

### 2027-01-02 — Lot AS : verrou de suppression empêchant la recréation concurrente
- Parent AR `883889e30281f5a48effa4f4b3ceb24dc20656ca`. Défaut reproduit sur vrai Auth+Firestore démo : une écriture ayant passé l'authentification avant la cascade pouvait recréer le profil après le dernier scan, avant la suppression Auth. Anciennes règles acceptaient aussi le re-bootstrap par un jeton client antérieur.
- Verrou serveur minimal hors sous-arbre utilisateur créé transactionnellement AVANT toute suppression. Les écritures susceptibles de recréer données (profil/collection/historique/récompenses/streak/quiz/badges/session/AniList) consultent le même verrou dans leur transaction. Une transaction concurrente à son établissement doit relire la preuve ou échouer ; écritures tardives refusées 409. Bootstrap ne remplace plus un profil déjà créé. Ancien auth_time non fini, futur ou non récent rejeté avant Firestore. Règles candidat interdisent bootstrap/profil direct si verrou existe et toute lecture/écriture client de ce verrou.
- Cascade conserve ordre Firestore puis Auth, verrou pending si nettoyage/auth échoue, reprise possible avec identité Firebase fraîche tant qu'Auth existe. Après réussite, verrou minimal status/horodatages uniquement, éligibilité de purge après 24h pour empêcher jetons antérieurs. Ne pas activer ni conserver indéfiniment en production : décision de rétention, procédure opérateur/TTL et coût à approuver, puis règles et backend déployés ensemble. Voir docs/ACCOUNT_DELETION_LOCK.md. Aucun TTL configuré, aucune donnée réelle.
- Validation : baseline vraie démo et règles rouges, 6 écrivains tardifs réels synthétiques bloqués dans fenêtre de suppression, test de réessai et champs du verrou minimal, 189/189 backend complet Auth+Firestore démo exit0 après derniers tests, arrêt propre, lint fatal Python0 ; 25/25 règles démo (2 nouveaux) ; Flutter172/172 inchangé. Pas de fusion, migration, déploiement, dépense ou compte réel. Tests charge/production/requêtes en vol multi-instance restent à compléter.

### 2027-01-02 — Lot AT : disponibilité HTTP pendant I/O Firestore
- Parent AS `b2584bdca168f650ffccaf4285cbd22faefb47e4`. Trois tests rouges déterministes : lecture profil, stats de progression, collection appelaient le SDK synchrone sur event loop, empêchant un ping HTTP indépendant de libérer une attente simulée.
- Appels synchrones Firebase/Firestore et transactions de progression des routes users, gamification et collections déplacés dans le pool borné Starlette. Vérification catalogue cache également hors boucle, HTTP fournisseur async préservé. Contrats HTTP, barèmes, filtres, garde suppression et permissions inchangés ; initialisation Admin SDK/service sérialisée pour éviter créations concurrentes de clients.
- Validation : 5 nouveaux contrôles de disponibilité/initialisation (dont ajout collection depuis cache), 30/30 tests ciblés, 194/194 backend complet Auth+Firestore démo exit0, arrêt propre, lint fatal Python0. Flutter172 et règles25 inchangés. Aucune preuve de débit/latence en production ou à grande échelle ; à mesurer sur staging autorisé, sans prétendre à une optimisation de toutes les requêtes. Aucune dépense, publication, fusion ou donnée réelle.

### 2027-01-02 — Lot AU : quiz jouable sur écran compact et réponse figée pendant validation
- Parent AT `be23f54414eeef0ee072a3ad778a53f2b924ca6e`. Deux tests rouges clair/sombre, 320×640 dp avec texte x2 : débordements horizontaux de 414 px et verticaux de 695 px ; question longue inaccessible et options concurrentes modifiables après demande d'envoi.
- Questions et choix dans un seul défilement, bouton suivant/validation toujours accessible, indicateur de progression linéaire jusqu'à 100 questions, informations en wrap, choix de hauteur minimale 48 dp, état sélectionné/activation exposé aux lecteurs d'écran et animation respectant la réduction des mouvements. Choix figés dès début d'envoi, y compris avant rebuild. Le résultat garde les preuves du serveur, ne transforme plus temps/série absents en zéro et adapte score, KPIs, correction et boutons aux grands caractères.
- Validation : deux nouveaux scénarios widgets parcourent question longue, sélection, tentative de modification en attente et réponse serveur confirmée, résultat et bas de page dans les deux thèmes. Suite Flutter 174/174 exit0, analyse 175 informations, zéro erreur/avertissement. Backend194/194 et règles25/25 inchangés ; CI, appareil réel et APK NON VÉRIFIÉS. Aucune fusion, donnée réelle, dépense ou publication.

### 2027-01-02 — Lot AV : collection responsive et statistiques honnêtes
- Parent AU `59ce6e1e6153c1d9ef2bb1e1b48cd9bb25d6949d`. Trois défauts rouges : durée fictive attribuée aux titres sans métadonnée (110/45/24/12 minutes selon type), valeurs zéro et genres fictifs présentés comme connus ; catégories 320 dp texte x2 débordaient de 23 px dans les deux thèmes.
- Vue d'ensemble : durée catalogue des seuls films à métadonnée renseignée et non fallback, minutes exactes et nombre de films couverts ; aucun temps visionné simulé. Note inconnue affichée « — », jours d'ajout nommés selon leur source, absence de genre explicite (pas de catégories fictives). Disposition métriques en rangées de hauteur homogène 2/3/5 colonnes selon largeur/texte, catégories et cartes adaptées, barres lisibles, cibles d'actions 48 dp et libellés accessibles. Filtres, tris, liste/cartes, identités, cache et mutations backend conservés.
- Validation : 3 nouveaux tests widgets (métriques, recherche filtre et effacement, bascule réelle liste→cartes, scroll compact clair/sombre), aucune exception ni tap manqué, 177/177 Flutter exit0, analyse 178 informations et zéro erreur/avertissement. Backend194/194 et règles25/25 inchangés ; CI, appareil et APK NON VÉRIFIÉS. Aucun service, donnée réelle, fusion ou publication.

### 2027-01-02 — Lot AW : synchronisation collection sans chevauchement et état visible
- Parent AV `60268c3f78ed6e2f591cccdb7ff5a0cd68fcbf17`. Deux tests rouges : demandes manuelle/silencieuse simultanées déclenchaient deux lectures intégrales concurrentes ; filtrer effaçait l'erreur de synchronisation et masquait la dernière collection confirmée.
- Coalescence d'une lecture en vol par epoch, timer à usage unique après fin (60s au premier plan au lieu de 25s périodiques, recul 2/4/8 en cas d'échec), retour au premier plan et actualisation manuelle immédiats. Pause du cycle de vie arrête la planification/invalide la pagination en vol (requête HTTP déjà partie pas physiquement annulée). Garde account/mutation/cache conservée. Limite de sécurité de 100 pages de 100 éléments, jamais de remplacement du snapshot par une liste partielle ; dépassement explicite sans relances automatiques. Une première collection dépassant cette limite nécessite encore une pagination utilisateur progressive (à prévoir avant ouverture à grande échelle).
- Cache hydraté marqué non frais ; échec et indication persistent lors des filtres et statistiques. Bandeau visible avec action Actualiser même si des titres existent ; barre réseau globale adaptable au texte et à la réduction des animations. Aucune suppression de données, écriture de fausse progression, ni déploiement.
- Validation : 5 nouveaux tests (coalescence, erreur conservée, cap page/cache, timer pause/reprise/backoff, bandeau réel 320dp), 182/182 Flutter suite exit0, analyse 180 infos zéro erreur/avertissement. Backend194/194 et règles25/25 inchangés. Gains réels batterie, débit, quota et multi-appareils NON MESURÉS ; vrai appareil, CI et APK non vérifiés.

### 2027-01-02 — Lot AX : état réseau initial et cycle de vie
- Parent AW `ace728108a5b4c3acbda24170875ae8625e85236`. Trois rouges : vérification initiale offline non diffusée, résultat ancien écrasant événement Wi-Fi récent, abonnement plugin non annulé et événement après fermeture de stream.
- Service de connectivité rejoue dernière observation aux abonnés, publie résultat initial, ignore vérifications dépassées via epoch et annule abonnement à dispose. État inconnu ne prétend pas être hors ligne ; seule absence réseau constatée par plugin ouvre le bandeau, texte « Connexion réseau indisponible » (ne garantit pas l'accès à Internet lorsque Wi-Fi/mobile présent). Mise en page du bandeau adaptée au texte système 2× et largeur 320dp.
- Validation : 4 tests service/provider et 1 test widget réel du bandeau, 187/187 Flutter exit0, analyse 181 infos zéro erreur/avertissement. Backend194/194 et règles25/25 inchangés. Appareil, transitions réseau physiques et qualité Internet réelle NON VÉRIFIÉS. Aucun déploiement, dépense, fusion ni donnée réelle.

### 2027-01-02 — Lot AY : statistiques de collection bornées et exactes
- Parent AX `0cd17cfe566b7bf13e70be13178bc944f39355f8`. Trois tests rouges : endpoint legacy lisait tous les documents (sans borne), moyenne 0 inventée quand aucune note numérique et statut 500 avec métadonnées historiques malformées/NaN.
- Lecture par UID authentifié avec projection Firestore limitée aux champs contentType/rating, ordre ID sans exclusion des documents anciens dépourvus de date. Maximum 2 000 éléments + une sentinelle : au-delà HTTP 422 explicite, jamais de total partiel présenté comme exhaustif. L'app Flutter active calcule ses métriques sur son propre snapshot confirmé ; l'endpoint legacy reste disponible pour les collections sous cette limite, une vraie agrégation scalable reste à concevoir avant utilisation à grande échelle. Séries legacy regroupées avec tv, type inconnu explicite, notes numériques 0–10 uniquement, bool/NaN/Inf et appréciations textuelles non assimilés à des notes numériques. Moyenne absente = null et rating_count exact ; ancienne clé favorite_genres conservée avec confirmation false (aucune donnée de genres inventée).
- Validation : trois tests HTTP synthétiques rouges puis verts, un test Admin SDK Firestore démo réel vérifie projection (aucune note privée), document ancien sans date et isolation d'un autre UID. 198/198 backend sur Auth+Firestore démo loopback, code pytest0 et CLI0 (207 avertissements existants/de dépendances), lint fatal Python0. Flutter187/187 et règles25/25 du candidat précédent inchangés, non relancés dans ce lot. Aucun endpoint en production, charge/coût réels, agrégation à grande échelle, CI ni appareil vérifiés. Aucune donnée réelle, dépense, publication ou fusion.

### 2027-01-02 — Lot AZ : pagination complète et identité transactionnelle de collection
- Parent AY `653fec60507e5023d1a6f6f7fe43fd1f2c075464`. Cinq défauts rouges reproduits sur Firestore Admin SDK démo : tri addedAt exclut un document sans date, champ ID legacy masque l'ID physique, suppression de l'ancre bloque la page suivante, contenu dont userId contredit le chemin pouvait être renvoyé, et remplacement concurrent/ancien document pouvait être supprimé ou retourné par create retry sans revérification.
- Pagination par ID physique ASC (l'émulateur rejette un scan de clés DESC, reproduit puis corrigé), curseur position limité au sous-arbre UID et utilisable après suppression de l'ancre, sans lecture supplémentaire de son document. Le corps de page et le curseur conservent leur contrat ; le client Flutter trie par date après validation de toutes les pages. Anciennes lignes sans addedAt conservées. Pagination distincte n'est pas un snapshot transactionnel entre requêtes ; relecture et confirmation doivent rester en place. README backend décrit le nouvel ordre pour futurs clients Android.
- Identité de réponse déterminée par le document réel, owner strictement vérifié. Champ userId manquant ou contradictoire : échec explicite 409 avant retour d'une page/agrégat, pas de données privées renvoyées, aucune réparation ou suppression automatique ; GET individuel non trouvé, create retry refuse conflit, post-écriture contrôle identité. Projection stats ajoute userId uniquement pour validation interne, puis l'enlève des valeurs calculées. Suppression recontrôle propriétaire et bit de suppression du compte dans la même transaction ; identifiant/cursor sans chemin imbriqué. Aucune migration d'une vraie collection.
- Validation : 5 nouveaux tests vrais Firestore démo, 9/9 ciblés avec lot AY, suite 203/203 backend Auth+Firestore loopback CLI0 et pytest0, 207 avertissements, lint fatal0. Flutter187/règles25 précédents inchangés. Aucun test physique, CI, déploiement, données réelles ou dépense. Les rares documents historiques à propriétaire incohérent demanderaient une procédure de réconciliation approuvée avant production.

### 2027-01-02 — Lot BA : champs immuables et alias de collection
- Parent AZ `df538e2e2c6fcdd5ef3729f1fc5d0d8bcb963d6e`. Quatre rouges réels Firestore démo : appel de stockage direct modifiait owner/XP avant que le post-contrôle 409 ne le constate, création pouvait inclure des marqueurs de progression arbitraires, alias legacy/canoniques contradictoires pouvaient créer deux champs, POST retry d'un ID physique dont le contenu ne correspondait pas renvoyait 200.
- Liste blanche des champs de données éditables au niveau stockage, identité et marqueurs progression non modifiables par ces méthodes ; UID/ID/date de création restent établis serveur. Aucune modification de barème, des champs de rewatch existants ni suppression de donnée historique. Retry vérifie type et contentId dans le handler et la transaction de création/post-lecture. Les aliases memory_tags/memoryTag, notes/review et poster_url/posterPath sont normalisés dans un seul champ ; valeurs contradictoires refusées 422 avant écriture, valeurs identiques idempotentes. Le client Flutter actuel envoie les noms canoniques.
- Validation : quatre nouveaux tests réels démo, 13/13 ciblés collection/XP et 207/207 backend complet Auth+Firestore démo loopback, CLI0/pytest0, 207 avertissements, lint fatal0. Flutter187 et règles25 du précédent candidat inchangés. Aucun changement production, fusion, dépense, données réelles, CI ou appareil. Politique d'import de compteurs historiques de rewatch et activité quotidienne distincte à préciser sans inventer de preuves.

### 2027-01-02 — Lots BB/BC : preuve À voir et validation du cache catalogue
- Parent BA `a7c28ef76ba03fe1a9628af741b38b69f7d0f1f3`. Contrôle BB : la protection existante de l'XP/streak est confirmée, aucun correctif inutile. Scénario Firestore démo d'un streak de 6, snapshot watched remplacé par À voir avant récompense : 1/1 déjà vert avant toute modification, aucun badge 7 ni XP, profil et ledger inchangés. Test conservé.
- BC : huit scénarios rouges HTTP/helper synthétiques (identifiants non canoniques ou unicode, panne stockage, cache malformé ou fallback et réponse fournisseur non vérifiée), un rouge réel Firestore TTL malformé provoquant ValueError. Validation ID ASCII numérique positif canonique et borné avant cache/réseau. Lecture cache vérifie timestamp aware, TTL entier positif, fraîcheur, identité et type si déclarés, contenu valide/non fallback ; cache invalide traité comme manquant sans réécriture par la lecture. Panne réelle stockage 503 avant requête fournisseur. Cache manquant ou invalide : revalidation fournisseur contrôlée, aucun titre non vérifié/fallback ne peut être ajouté ni mis en cache. Pas de modification de la politique comics (cache vérifié uniquement), tarif ni fournisseur.
- Validation : 10 nouveaux scénarios cache/catalogue et 1 test supplémentaire de non-régression À voir, ciblés 15/15 avec tests XP existants ; 218/218 backend Auth+Firestore démo loopback, CLI0/pytest0, 207 avertissements, lint fatal0. Flutter187 et règles25 des candidats précédents inchangés. Aucun fournisseur réel contacté par les tests, aucun coût, fusion, publication, donnée réelle, appareil ni production.

### 2027-01-02 — Lot BD : confirmation client des pages et recherche hors catalogue
- Parent BC `3a4af3a2f67a28d8501f61b6d8fa323f2844878d`. Huit tests rouges : ancre non égale au dernier ID, doublon entre pages, curseur final non nul, identité/type absents transformés en valeurs par défaut, page >100, recherche incapable de retrouver le titre local sans objet catalogue, mutation marquée confirmée malgré type absent.
- Vérification explicite des champs identité non vides avant décodage du DTO, propriétaire confirmé, document non dupliqué, page bornée, curseur cohérent avec nouveau contrat ASC backend. Un échec refuse la totalité du nouveau snapshot et conserve le cache précédent, état non frais/erreur visible. Réponse mutation invalide ne change ni l'état ni le cache. Recherche retrouve le titre enregistré ou catalogue et normalise espaces/casse. Le scénario 120 titres utilise désormais l'ID réel du dernier document comme le backend, tri client conservé.
- Validation : SDK Flutter officiel 3.50.3/Dart3.14.3 réinstallé avec SHA256 archive exact ; 268 archives distinctes (application + Flutter Tools) vérifiées SHA du lock, pub get offline --enforce-lockfile exit0, pubspec.lock et analysis_options.yaml inchangés. Huit tests ciblés rouges puis verts, 30/30 collection ciblés, 195/195 Flutter complet exit0, analyse 182 infos zéro erreur/avertissement. Backend218 et règles25 précédents inchangés. Aucune donnée réelle, fusion, dépense, CI ou APK/appareil physique.

### 2027-01-02 — Lot BE : état de visionnage non inventé et ergonomie d'édition
- Parent BD `1d2ce09155a7565ef57bb145d46c4ad7aedfe7b3`. Quatre rouges : ancien champ watchlist absent devenait false et était réécrit dans cache/édition, progression comptait l'œuvre comme vue et pouvait inventer durée, action média sautait la confirmation serveur. Deux débordements 65px constatés sur édition 320dp texte x2.
- Modèle compagnon watchStateKnown : choix local explicite et bool JSON valides confirmés ; état historique absent/malformé reste inconnu dans cache/serialization/export, sans nouvelle valeur Firestore. Filtres (À préciser), KPIs/progression/activité/temps et actions média ne confondent pas inconnu et visionné. Édition d'une ligne inconnue offre les deux choix explicites, sans envoyer watchlist si aucune décision ; n'invente plus une date de visionnage lors d'une simple création/édition de métadonnées et une confirmation sans date conserve l'ancienne. Le flow historique permet toujours de renseigner une date choisie. Réponse backend doit confirmer changement de bool demandé avant cache.
- Interface : état à préciser visible, choix explicites dans la feuille actions, rewatch uniquement si visionnage déclaré ; labels de bonus non garantis retirés (récompenses réelles restent côté serveur), bouton et chips adaptatifs 48dp, fenêtre actions défilante et texte 2× vérifiés. Préservation des fonctions et états existants ; aucun changement barème XP, de donnée réelle ou migration.
- Validation : quatre rouges verts, 9 nouveaux tests au total (modèle/cache, stats, media, édition, conservation date, refus bool non confirmé, deux widgets 320dp 2×), 51/51 ciblés modèle/services, 22/22 ciblés éditeur/feuille, suite Flutter 204/204 exit0, analyse 187 infos zéro erreur/avertissement. Backend218/règles25 précédents inchangés. CI, APK, appareil, données réelles et production NON VÉRIFIÉS.

### 2027-01-02 — Lot BF : protection du cache contre une mutation partielle
- Parent BE `593b9329fd8c027920262a06d215c8a7f6f6ae1f`. Rouge Hive synthétique : ajout confirmé avant première lecture complète écrasait un cache de deux éléments par un seul élément. Deuxième rouge UI : une collection vide provenant du dernier cache complet pouvait cacher l'indication non actualisée.
- État explicite de dernier snapshot complet, distinct de fraîcheur. Enveloppe locale V3 atomique par UID (schema/owner/complete/items dans une seule valeur Hive). Les anciens caches V2 restent physiquement intacts, accessibles comme titres disponibles d'exhaustivité non attestée. Une enveloppe d'un autre UID ne peut révéler ses titres ; une ligne invalide/étrangère/dupliquée dégrade la complétude sans jeter les autres lignes sûres. Une enveloppe vide validée reste distinguée de l'absence de snapshot.
- Une mutation confirmée avant toute lecture complète garde son élément en mémoire sans écrire un cache complet ou altérer V2, affichage partiel et prochaine synchronisation au premier plan. Seule une lecture complète atteste de nouveau le snapshot, puis mutations confirmées sur ce snapshot peuvent mettre à jour V3. Les opérations backend restent inchangées ; cache jamais source d'autorisation ni de progression. Collection/progression montrent l'état partiel/non fraîchement synchronisé, pas de faux vide avant confirmation ; dernier snapshot vide reste explicitement signalé comme non actualisé. Aucune migration réelle ni suppression d'un historique.
- Validation : 9 nouveaux tests (dont deux rouges) : cache ancien avant ajout, legacy partiel, enveloppe vide/étrangère/corrompue, UI partielle/vide/non confirmée et contenu de progression. 41/41 ciblés cache/écrans initialement, 213/213 Flutter suite finale exit0, analyse 190 infos zéro erreur/avertissement. Backend218 et règles25 précédents inchangés. Résilience physique en cas d'arrêt système pendant écriture Hive, appareil, CI, APK et production NON VÉRIFIÉS.

### 2027-01-02 — Lot BG : tableau de bord fidèle et interface premium
- Parent BF `c3c639ee9eb01e553acce856baeec9d190d3e0e4`. Quatre rouges widgets : compteurs de profil cumulés/cache affichés comme quantité réelle (999 fictif dans fixture), XP de profil non confirmé, état partiel masqué, layout compact texte x2 débordant. L'ancien temps de visionnage estimé n'était pas une mesure.
- Tableau de bord reconstruit à partir des titres disponibles/snapshot complet de collection et de la progression backend confirmée ; aucune assimilation des compteurs de récompenses aux éléments actuellement présents. Films, séries, animes, mangas, comics, favoris et état à préciser calculés sur titres visibles, banner de complétude/fraîcheur, pas de zéro inventé pour première synchronisation. XP/niveau/streak et barre seulement si confirmés. Durée catalogue des seuls films à métadonnée réelle positive, couverture renseignée, explicitement pas du temps visionné. Disposition responsive 1–3 colonnes, cartes à contraste et hiérarchie cohérents avec la palette Collect Story ; actualisation manuelle des deux sources.
- Validation : quatre widgets rouges puis verts, cinquième widget 390dp layout trois colonnes ; suite 218/218 Flutter exit0, analyse 191 infos et zéro erreur/avertissement. Capture réelle widget synthétique à 390×1100dp (PNG 780×2200, thème sombre, police Roboto) exécutée séparément, aucune preuve appareil ni données utilisateur. Backend218 et règles25 précédents inchangés. Aucune fusion, publication, dépense, CI ou production.

### 2027-01-02 — Lot BH : export privé et complet de la collection
- Parent BG `363c1d6b7c3342158f92b13448f5754192ef3649`. Deux tests widgets rouges : export autorisé d'une collection partielle, ouverture du partage natif sans confirmation explicite. Le libellé annonçait aussi la progression alors que le registre serveur n'était pas exporté.
- Contrôle de l'identité active et de chaque ligne, snapshot complet requis ; confirmation explicite indiquant les données privées (adresse e-mail, titres, notes), caractère potentiellement ancien et absence du registre officiel. Réévaluation du compte et de la complétude après le dialogue, juste avant l'ouverture du partage. Annulation et changement de compte n'appellent jamais le partage. Message d'échec générique et nom de fichier horodaté UTC sans identifiant. Aucun accès aux données réelles.
- JSON version de schéma 2 compatible avec les clés descriptives précédentes, métadonnées de complétude/fraîcheur/volume, état de visionnage inconnu conservé, autorité progression explicitement exclue. Préservation des deux options d'export/partage existantes. Aucun import ou restauration automatique.
- Validation : deux rouges puis six tests ciblés verts, dont annulation, compte différent, note privée synthétique, absence XP et ancien snapshot avec état inconnu ; Flutter 224/224 exit0, analyse 192 infos, zéro erreur/avertissement. SharePlus simulé, pas de partage effectif ni preuve physique de l'interface native. Backend218/règles25 précédents inchangés. Aucun coût, fusion, publication, CI ni production.

### 2027-01-02 — Lot BI : préférences de notifications sincères et robustes
- Parent BH `85cc7f577b4f64431c1f9427bdecb0d48c70c33a`. Audit : les références Flutter de ces préférences se limitent à Settings et au notifier ; aucun transport push ni planificateur de rappel n'est présent dans ce périmètre. Deux rouges : défaut actif et présentation de notifications disponibles, exception StateNotifier après dispose durant restauration. Une permission Android déclarée ne prouve pas la livraison.
- Préférences de livraison future explicitement locales, défaut OFF et reset OFF, anciennes préférences enregistrées préservées sans les interpréter comme consentement en production. Banner d'indisponibilité, libellés de souhait, aucun appel de réseau ni nouveau SDK. Restauration vérifie le cycle de vie, modifications sérialisées après restauration et état mis à jour seulement si sauvegarde réussie ; retour d'erreur visible. Reset ne prétend plus que la notification est activée et avertit d'un échec de sauvegarde de ses réglages.
- Validation : 2 rouges puis 4/4 ciblés, dont ouverture compacte 320dp texte 2×, dispose, modification immédiate et conservation des choix enregistrés/toggles rapides. Flutter 228/228 exit0 ; analyse 195 infos zéro erreur/avertissement. Backend218/règles25 précédents inchangés. Livraison push, consentement futur, appareil, APK, CI/production NON VÉRIFIÉS. Aucune permission réelle ni service payant activé.

### 2027-01-02 — Lot BJ : intégrité des pages catalogue et provenance
- Parent BI `824e84eff0bd3ed345a6b93ee0e48df1eb0436ff`. Six rouges synthétiques : réponse non vide mais malformée présentée comme un résultat vide valide, page mixte non marquée partielle, personne renvoyée comme titre dans trending, popular corrompu sans véritable fallback, pages AniList sans liste explicitement présente présentées comme vides (deux méthodes).
- Validateur partagé source/type/ID positif/titre : personnes TMDb et contenus explicitement exclus ne sont pas des erreurs, ligne endommagée ou type inattendu est distinct d'une exclusion, toute page non vide et malformée sans titre valide échoue ; page mixte conserve ses titres vérifiés et annonce partial (incomplete_sources pour recherche), panne totale 503. Trending/popular/top-rated/discover appliquent le même contrôle ; page amont déclarée divergente refusée, fallback existant page 1 reste distinct et filtré. AniList vérifie la structure Page.media pour recherche, tendances et populaires, demande explicitement type dans les deux listes anime. Aucun changement des observations réelles du catalogue ni des services fournisseurs.
- Validation : six rouges devenus verts et 1 contrôle vert d'exclusion légitime conservé ; 21/21 ciblés, 225/225 backend complet Auth+Firestore démo loopback, pytest0 CLI0 207 avertissements, lint fatal0. Flutter228 et règles25 des précédents inchangés. Client Flutter ne présentait pas encore les nouvelles métadonnées de page partielle : lot suivant. Fournisseurs réels, appareil, CI, APK/production NON VÉRIFIÉS ; aucune requête externe réelle lors des tests.

### 2027-01-02 — Lot BK : affichage honnête des résultats partiels
- Parent BJ `bdb2ed9d801e6909ec721b462f70734cf21e7cce`. Deux rouges Flutter : réponse partial vide affichée comme succès sans titre, exemples éditoriaux fixes annoncés comme tendances mesurées. Home pouvait en outre numéroter un classement partiellement vérifié.
- Métadonnée locale isCatalogPartial conservée dans la copie d'un titre, d'après le contrat backend ou le décodage local d'une ligne malformée ; lignes valides conservées, vide partiel traité comme indisponibilité, exclusions explicites personne/adulte distinctes. Recherche affiche le caractère partiel ; accueil affiche un bandeau et des rails non faussement classés, distinction de fallback préservée. Les exemples éditoriaux restent disponibles sous « Idées de recherche ».
- Validation : deux rouges puis 23/23 ciblés (répository, recherche et accueil), 5 nouveaux tests au total dont accueil 320dp texte 2× et visibilité des titres/résultats partiels, 233/233 Flutter suite finale exit0, analyse 195 infos historiques, zéro erreur/avertissement. Diff limité aux blocs concernés, reformatages externes retirés avant la suite finale. Backend225/règles25 précédents inchangés. Aucun fournisseur, appareil, APK, CI ou production réel ; aucune modification des données utilisateurs.

### 2027-01-02 — Lot BL : rendre la recette CI représentative
- Parent BK `975c0d106a09a2f52d9efbc0b5b93678a0e6deb7`. La commande lint exacte de CI (flake8 app main.py --max-line-length=120 --extend-ignore=E203,W503) échouait sur huit constats : six lignes longues, un import inutilisé, un alignement. Six fichiers corrigés sans modification des contrats, du barème, des expressions régulières ni des droits. Lint exact désormais exit0, également sur Python 3.11.18.
- La CI d'intégration Auth+Firestore démo n'exécutait que quatre fichiers et omettait RUN_HISTORY_OWNER_EMULATOR ; job élargi à toute la suite et aux cinq flags d'intégration existants, base default et projet demo explicites. Les deux jobs émulateur utilisent npm ci et le CLI déjà fixé dans package-lock, sans téléchargement npx opportuniste. Aucun workflow lancé à distance.
- Environnement local Python 3.11.18 isolé installé via uv, requirements directs intacts, pip check sans conflit. Inventaire pip freeze de 96 coordonnées exactement identique à celui de Python 3.12.16 (SHA256 d89bd3f0694fa46fe8fb04acbd3a40a26175e0a3d8323715a51f5d9656960d50) ; cela ne constitue pas encore un lock d'archives de production. Suite réelle sur Python 3.11.18 avec Auth+Firestore démo et les cinq flags : 225/225, pytest0 CLI0, 126 avertissements. Node 24.24.0 et CLI Firebase 13.29.2 en copie locale : règles exactes 25/25 (aucun skip), CLI0. SHA256 règles 24394d9e2570cd881495835d2281815cb512a939022b9d5baa3a7b5f843bd53a, tests JS 51b01a2d4a106d68bc3d1d2bd571d2116133fb88ec33197d4b1f54194381f884, package-lock 0ac8e3daa65bc9d2bfc26d378582f2ae153f46b68eaa7230564051258e7110df. Actionlint officiel 1.7.7 (archive contrôlée via checksum éditeur 023070a287cd8cccd71515fedc843f1985bf96c436b7effaecce67290e7e0757), validation des deux workflows exit0.
- Flutter233/233 précédent, code Flutter inchangé. GitHub CI réel, Docker, Android SDK/compile, signature, appareil, règles déployées et production NON VÉRIFIÉS. Aucun service réel, dépense ni CI payante.

### 2027-01-02 — Lot BM : audit de dépendances et sécurisation des outils de recette
- Parent BL `005ddb2360838a0ab5f76fe05da9b9a7aba15ec3`. OSV querybatch : zéro correspondance retournée sur 96 coordonnées Python résolues et 203 coordonnées Pub verrouillées (4 paquets SDK hors registre), résultats datés et limités au périmètre. Audit npm réel du lock QA initial : 33 entrées, dont 1 critique, 11 élevées et 21 modérées. Aucun paquet de ce graphe n'est embarqué dans Flutter ni FastAPI.
- Mise à niveau ciblée des trois dépendances de recette (Firebase CLI 16.0.1, Firebase 13.5.1, rules-unit-testing 6.0.0, exact lock). 661 coordonnées au lieu de 691 ; npm audit 3 modérées, zéro élevée/critique ; gate high exit0, audit intégral exit1 explicitement documenté. Les modérées glob/minimatch ne sont pas masquées par une rétrogradation ou override majeur non vérifié.
- Java 21 refusé au premier démarrage CLI 16 ; Temurin 25.0.5.1+2 officiel et émulateur Firestore 1.23.0 installés en copie, archives vérifiées SHA256, Node24.24.0 ; les jobs émulateurs uniquement changent de Node/Java, gate npm ajouté, JDK Android intact. npm ci exit0 ; règles 25/25 et backend225/225 Python3.11.18 avec nouveau CLI, CLI0, 126 avertissements ; actionlint0. Flutter233 précédent inchangé. Le rapport détaillé `docs/security/DEPENDENCY_AUDIT_2027-01-02.md` conserve versions, preuves et risques. Aucune requête fournisseur métier, CI réelle, opération Firebase réelle, coût ni production.

### 2027-01-02 — Lot BN : verrouillage reproductible du graphe Python et audit non masqué
- Parent BM `b283443247bf816a20a6ace74493d758588ef939`. Direct requirements inchangées. Génération du lock Linux x86_64 CPython3.11.18 à partir des contraintes réellement auditées : 96 versions exactes et 2050 hashes d'archives. Première résolution mineure 3.11 générique proposait async-timeout (marker pour patch ancien), rejetée ; lock exact 96 identique, SHA256 4750804adac6119e80e9655f1a7d3b4a9c65fb9fd34b9c287cf2d7dd7cf5f78f. Installation vierge avec hashes et wheels uniquement exit0, pip check0, inventaire strictement égal ; dry-run 3.12.16 exit0 (aucune promesse Windows/ARM).
- Python3.11.18 disponible dans manifest officiel GitHub Actions, base Docker python:3.11.18-slim digest multiarch vérifié Docker Hub officiel ; CI et Dockerfile pin vers ces coordonnées, installation `--require-hashes --only-binary=:all:`. Base pin ne fixe pas les paquets apt ; Docker non exécuté. Documentation explique scope, aucun changement de version des dépendances Python et aucun paiement.
- pip-audit2.10.1 isolé PyPI : première invocation scannait 95/96 en omettant packaging ; invocation directe complète 96/96, aucun skip/constat, sans ignore, JSON SHA256 e5c891f961b29bf6daed31e1fef5b8490dd7baaa5fdf1d0ebd68e7979aa53903. Couverture vérifiée automatiquement avec contrôle de versions, refus lock non hashé, rapports partiels, dupliqués, skips ou vulnérabilités ; sept tests dédiés verts. Retrait de l'ignore PyJWT historique et du continue-on-error pour ce job seulement ; rapport texte/JSON conservé par artifact CI après exécution autorisée. Aucun workflow lancé.
- Suite finale venv lock Python3.11.18/CLI16/Java25 Auth+Firestore démo 232/232 pytest0 CLI0, 126 warnings ; flake8 CI avec script exit0 ; actionlint0 (une erreur YAML de colonnes non commise corrigée avant validation). Flutter233 et règles25 précédentes inchangées. Le rapport d'audit de dépendances est actualisé. CI distante, Docker effectif, APK, appareil et production NON VÉRIFIÉS.

### 2027-01-02 — Lot BO : frontière réseau du client et documentation de déploiement
- Parent BN `598dadb2475fca0c45e8ac2903597d8833ad8dec`. Deux rouges de transport synthétique : mutation de Dio.options.baseUrl contournait la comparaison basée sur l'option mutable et envoyait les faux jetons au nouvel adaptateur ; requête autorisée par défaut à suivre les redirects. La configuration release comportait en outre un domaine de backend non vérifié, alors que le propriétaire confirme l'absence de backend en ligne. Aucun vrai domaine n'a été contacté et aucune fuite réelle n'a été constatée.
- Origine backend explicite et validée : release sans configuration ou HTTP bloque avant le transport ; HTTPS origin seulement, aucun userinfo/path/query/fragment, ports valides. Debug local HTTP uniquement (localhost, loopback, alias émulateur ; PHYSICAL_DEVICE et adb reverse préservés). Dio conserve l'origine approuvée immuable, refuse même les options mutées, interdit les redirects par défaut et dans l'intercepteur. Legacy AniList vérifie l'origine avant de lire l'identité, la continuité du compte et refuse les redirects. Aucun nouveau secret, domaine ni fournisseur configuré.
- Backend README/DEPLOY et exemple .env réconciliés avec les contrats réellement présents : Firestore autorité, champ DATABASE_URL legacy, Redis production, jetons Firebase pour routes protégées spécifiées, JWT seulement session ou contexte propriétaire autorisé, quiz generate 501, leaderboard réservé, readiness distincte de liveness. Retrait des exemples dangereux de clé interne dans Flutter, de concaténation .env sur une CLI de déploiement et de migration SQL non établie ; pas d'activation, pas de secrets. YOUTUBE_API_KEY requis ajouté comme placeholder, paramètres Firebase/Redis/proxy nommés, commentaires de database candidate corrigés. Les rapports historiques restent dans Git.
- Validation : deux rouges puis 19/19 ciblés (5 nouveaux cas dont origine explicite, debug physical/émulateur et release non configurée sans transport), suite Flutter finale 238/238 exit0, analyse 196 informations et zéro erreur/avertissement. Une information liée au booléen de compilation PHYSICAL_DEVICE ne justifie pas de supprimer ce mécanisme. Backend232 et règles25 précédents ; seul commentaire backend modifié hors documentation. Pas d'APK, navigateur réel, test physique de redirection ou domaine réel ; CI/production NON VÉRIFIÉS. Aucun coût, fusion, déploiement ni donnée réelle.

### 2027-01-02 — Lot BP : suppression volontaire de la photo et confidentialité du profil
- Parent BO `20e53d1c3b29db07ed0c9f6920ef0de186ea6bdb`. Trois rouges synthétiques : photo vide refusée par le repository, avatar d'ancien état conservé après retour Auth null, champ Firestore explicitement null traité comme absent. L'éditeur convertissait la suppression en absence de changement.
- Distinction explicite : paramètre absent ne change rien ; texte vidé après modification du champ existant signifie retrait. Firebase Auth reçoit updatePhotoURL(null), résultat relu et confirmé pour le même UID avant miroir Firestore null ; confirmation non obtenue = échec, aucun faux miroir. L'état utilisateur hydraté sait effacer explicitement la photo tout en préservant XP, niveau, Premium et les autres champs. Un snapshot où le champ manque conserve la valeur précédente ; null explicite l'efface. Champ non modifié ne touche pas une photo après ouverture de l'écran. Helper texte public, pas de référence interne de lot.
- Validation commune URL photo HTTPS et présence hôte, pas de userinfo ni retour ligne/port invalide, longueur bornée. Les URL historiques non sûres restent dans le champ éditable mais ne déclenchent plus de téléchargement de l'image dans les deux interfaces profil. Aucune modification de données utilisateur réelles.
- Validation : trois rouges puis cinq tests nouveaux, dont Auth non confirmé sans miroir et validateur URL ; 14/14 ciblés profile owner, photo et profil accessible, Flutter 243/243 suite finale exit0, analyse 196 infos, zéro erreur/avertissement. Backend232/règles25 précédents inchangés ; règles existantes acceptent explicitement null pour photoUrl. Appareil, image réelle, APK, CI/production NON VÉRIFIÉS. Aucun coût, fusion, publication ni opération réelle.

### 2027-01-02 — Lot BQ : contrat et intégrité des préférences de profil
- Parent BP `d7d61e7d4eb97f2f3a89ba28795b5ec679ed253d`. Quatre rouges (1 Flutter transport, 1 HTTP synthétique, 2 Firestore démo réels) : client envoyait timezone comme query plutôt que corps JSON, patch sans champs ou mal encodé 200 fictif, timezone écrasait la carte de préférences héritée complète, et même un ancien champ non-map était remplacé en annonçant 200.
- Le client envoie le nom en query (contrat existant) et les préférences dans le JSON, avec options owner si service lié au compte. Backend rejette requête vide, query inconnue/dupliquée, plutôt que confirmer une opération ignorée. La validation timezone IANA et liste blanche existantes restent inchangées. Mise à jour transactionnelle : relecture du profil et du verrou de suppression, fusion des seules préférences demandées, conservation des autres clés et de la progression ; profil legacy malformé reçoit 409 sans aucune écriture partielle. Un nom seul reste possible sans effacer les préférences legacy ; premier timezone crée la valeur demandée uniquement.
- Validation : quatre rouges puis 5 nouveaux tests backend (4 Firestore démo, 1 route synthétique) et 1 Flutter ; 237/237 backend réel démo Auth+Firestore Python3.11 lock/CLI16/Java25, CLI0/pytest0, 126 avertissements ; lint CI0. Flutter244/244 exit0, analyse196 infos zéro erreur/avertissement. Règles25 précédentes inchangées. Aucune donnée réelle, ni migration, nouveau tarif, CI distante, APK ou production.

### 2027-01-02 — Lot BR : confidentialité des diagnostics client
- Parent BQ `78695e7493af41371e0269a6b2c16eb6ba4cbf43`. Trois rouges synthétiques : UID et clés de profil écrits dans le journal Firestore, exception SDK gamification reflétée textuellement, réponse HTTP inattendue (418) exposant le détail serveur dans l'erreur mappée. Pas de donnée réelle consultée, aucune fuite réelle constatée.
- Diagnostics des écritures profil limités à événements fixes ; erreurs gamification et collection n'interpolent plus UID/titre/ID/recherche/statistiques/valeurs d'exception. Legacy CollectionRepositoryImpl est également assaini sans changer son architecture ni le flux canonique actif. Le routeur n'écrit plus le chemin utilisateur, init Firebase et permission n'exposent plus exceptions brutes. Erreur Dio non prévue est générique avec code HTTP seulement, AniList n'inclut plus le texte brut ; les réponses d'auth/suppression nécessaires au flow restent intactes. Le journal local conserve l'état utile sans payload privé.
- Validation : 3 rouges puis 20/20 ciblés initialement (3 nouvelles preuves et 17 régressions réseau), test final de profil via SDK Firestore et canal Pigeon simulé (un seul appel, aucun réseau), au lieu de sous-classer des classes sealed qui produisaient deux warnings non conservés. Suite finale Flutter 247/247 exit0, analyse 197 infos et zéro erreur/avertissement. Backend237/règles25 précédents inchangés. Les autres assainissements legacy ont été revus statiquement et par la suite de régression ; pas de capture de logs système/appareil réel, ni preuve CI/production. Aucun coût, publication, fusion ou donnée réelle.

### 2027-01-02 — Lot BS : consentement notifications et permission Android minimale
- Parent BR `2fca86751e861846971598bdbd0f57462e31be89`. Deux rouges: PermissionService annonçait true sur plateforme non supportée, et manifeste déclarait POST_NOTIFICATIONS alors que main appelait la demande OS au démarrage sans transport de notifications implémenté. Défaut supplémentaire de code : openAppSettings s'appelait lui-même.
- Aucune demande au lancement ; service de permissions futures retourne explicitement false lorsque livraison indisponible et conserve le contrat pour intégration ultérieure. Ouverture des réglages déléguée une fois au plugin via alias, jamais récursive. Retrait de POST_NOTIFICATIONS du manifeste Flutter et ajout au contrôle des permissions interdites du manifeste release fusionné. Aucune fonctionnalité de livraison active supprimée ; préférences locales BI préservées. La déclaration et demande devront être réintroduites avec une fonctionnalité réelle et consentement explicite.
- Validation : deux rouges puis 7/7 ciblés (3 nouveaux et 4 préférences existants), faux canal OS : aucune demande automatique/indisponible, ouverture settings une fois. XML source vérifié, permissions réseau existantes et allowBackup=false préservés, actionlint0 sur workflow ; Flutter250/250 exit0, analyse198 infos zéro erreur/avertissement. Backend237/règles25 précédents inchangés. Le manifeste fusionné release, l'APK, l'appareil, le comportement réel OS, CI distante et production restent NON VÉRIFIÉS. Aucun permissionnement réel, fusion, dépense, changement Android Native AI Studio ou production.

### 2027-01-02 — Lot BT : politique HTTP de production explicite
- Parent BS `b187a4ca21415f29f18d0fa18611f0f63947262f`. Trois rouges reproduits : domaine collectstory.app supposé par défaut, CORS wildcard reflétant une origine non approuvée, readiness positive sans politique HTTP validée. Aucun domaine propriétaire ni configuration réelle n'a été supposé.
- Configuration production exige des hôtes DNS exacts explicitement approuvés et une liste d'origines HTTPS exactes (liste vide explicite permise pour applications natives uniquement). Hôtes/origines wildcard, ambiguïtés URL et configuration invalide refusés ; middleware fermé par défaut, credentials CORS désactivés en production. Readiness retourne une indisponibilité générique avant les sondes dépendantes si la politique est invalide. Exemples de configuration et documentation actualisés.
- Validation : trois rouges puis 245/245 sur Python 3.11.18 verrouillé, émulateurs Auth+Firestore démo CLI16/Java25 et cinq flags ; pytest0, CLI0, 128 avertissements. Un essai ciblé initial incluant par erreur le test réseau d'intégration sans émulateur a échoué ; suite complète sur émulateur réelle réussie. Flake8 CI exit0. Couverture backend mesurée : 2 626/3 146 instructions (83,47 %), 665/920 branches (72,28 %), combinée 80,94 % ; JSON SHA256 b0fe1bd28e405b31bd4fd5ab58c28ffc18e92eae2985cec741b483c763b7b08f. Flutter250 et règles25 précédents inchangés.
- Hôtes, CORS, proxy/Redis, base Firebase, environnement réel, CI distante, APK et production NON VÉRIFIÉS. Aucune fusion, dépense ni publication.

### 2027-01-02 — Lot BU : progression lisible et calcul du niveau borné
- Parent BT `2222b248a8f3f5429369bfc6a9d82283044a23cc`. Douze défauts de contrat reproduits : calcul de niveau itératif (nombre d'appels limité dans le test, sans blocage), profil absent confirmé à zéro, XP absent/chaîne/flottant/booléen/négatif, niveau et streaks invalides, badges non liste interprétés comme valides. Aucune donnée réelle lue.
- Formule entière exacte et en temps constant `max(1, XP // 150)` : seuils historiques préservés, y compris précision à la limite int64. Endpoints stats, streak et badges privés : 404 profil absent, 409 valeurs historiques non conformes, XP explicite obligatoire pour stats, compteurs optionnels absents autorisés à leur défaut canonique. Aucune correction ou réécriture des données historiques. Badge progress ignore aussi les valeurs hors plage Firestore.
- 12 rouges/1 vert initiaux ; 20/20 ciblés (y compris isolation boucle asynchrone et propriété), quatre cas limites complémentaires ; 262/262 backend intégral en émulateurs Auth+Firestore démo, pytest0 CLI0, 128 avertissements ; flake8 exit0. Un premier ciblé a échoué en collecte faute d'ordre d'initialisation du fixture d'environnement synthétique, corrigé avant validation. Flutter250 et règles25 précédentes inchangées.
- Les écritures historiques nécessitent une protection indépendante (lot suivant), la production, les données réelles, la CI distante, APK et appareil restent NON VÉRIFIÉS. Aucun coût ni fusion.

### 2027-01-02 — Lot BV : protection transactionnelle de la progression historique
- Parent BU `ae0115fc0e474c58e0b96953adb675914f30d4bb`. Émulateur Firestore isolé : 18 échecs reproduits, dont coercitions XP/compteurs, débordement int64 non contrôlé, écrasement des préférences/timezone historiques, streak réinitialisé sur date invalide ou future, badges malformés. Les cas étaient exclusivement synthétiques ; aucun utilisateur réel touché.
- Les transactions d'attribution et de badges refusent les compteurs historiques malformés, les sommes hors int64 et les dates de quota ambiguës avant réécriture ; dates de quota canoniques UTC, quotas journaliers valides inchangés. Le service d'activité préserve les préférences historiques, refuse timezone/date/streak non fiables, accepte les dates ISO munies d'un fuseau et ne réécrit pas une date valide le même jour. Les champs absents autorisés gardent leurs défauts initiaux, aucune migration automatique. Récompenses et marqueurs idempotents existants préservés.
- 18 rouges puis 18/18 ciblés sur véritable émulateur démo, 6 cas additionnels (int64/quota ambigu, ISO valide, idempotence/metadata). Suite complète 286/286 Python3.11.18 verrouillé, Auth+Firestore démo CLI16/Java25, pytest0 CLI0, 128 avertissements ; lint CI0. Flutter250/règles25 précédentes inchangées.
- La transaction individuelle conserve le document et le ledger si progression invalide ; le flux métier composé collection/événement/streak/badges comprend encore plusieurs transactions : l'état partiel et le contrat de reprise restent à auditer avant production. Données réelles, règles déployées, CI distante, appareil et production NON VÉRIFIÉS. Aucun coût, fusion, publication ou migration réelle.

### 2027-01-02 — Lot BW : quiz, XP et première activité atomiques
- Parent BV `f093778b798613427dfa33406458d5e9f6931fc9`. Rouge reproduit sur Firestore démo : préférences historiques invalides font échouer l'enregistrement d'activité en 409 mais le premier résultat quiz, compteur perfectQuizCount et XP étaient déjà écrits dans une autre transaction. Le client recevait un échec alors que les écritures avaient partiellement réussi.
- Le calcul de streak est désormais un helper sans écriture, partagé par l'activité autonome et l'attribution du premier quiz. Le résultat, ledger XP, niveau, compteur quiz et mise à jour de streak joignent la même transaction, avec le même instant serveur de référence pour quota et jour local. Les anciens résultats restent intacts ; une répétition ne compte pas une activité un autre jour. La vérification des badges reste idempotente et séparée, éventuel état partiel à documenter/traiter explicitement côté contrat. Aucune modification de barème.
- Rouge réel 1 échec/3 verts puis 52/52 ciblés (concurrence quiz, compteurs legacy, streak). Deux nouvelles preuves de quiz dont replay un autre jour ; suite complète 288/288 Auth+Firestore démo Python3.11.18 verrouillé, pytest0 CLI0, 128 warnings ; flake8 CI0 après correction d'un espacement initial. Aucun Firebase réel, appareil, CI distante ou production. Flutter250/règles25 précédentes inchangées.

### 2027-01-02 — Lot BX : résultat confirmé, badges explicitement en attente
- Parent BW `bcc15f52e47d3360ae1ceb00e2c26d61c647d3f1`. Rouge réel Firestore démo : un ancien champ badges malformé déclenchait 409 après quiz/XP/streak correctement enregistrés. Rouge Flutter : le statut de badge non confirmé n'était pas annoncé. L'échec du contrôle de badges ne doit pas masquer un résultat acquis, et des badges inconnus ne doivent pas être présentés comme débloqués.
- Le résultat retourné distingue `badge_status` confirmed/reconciliation_required/retry_pending ; seules l'erreur de réconciliation progression précisément typée et la contention HTTP 503 sont traitées en état partiel. Les erreurs non prévues et les verrous de suppression de compte continuent à échouer, jamais convertis en succès. Journaux fixes, sans UID, et retry du même quiz réévalue badges sans modifier le résultat ni le score. Flutter rend le statut d'attente visible et accessible, ne présente aucun badge non confirmé. Rétrocompatibilité de `new_badges` et score preservée.
- Backend : 1 rouge/5 verts ciblés et deux tests nouveaux (reprise réelle et distinction suppression/503), 290/290 intégral Auth+Firestore démo, pytest0 CLI0, 128 avertissements, lint0. Flutter : 1 rouge à 320dp/2x, puis 7/7 ciblés et 250/250 intégral avec couverture. Analyse 198 infos historiques, zéro erreur/avertissement ; analyse CLI standard exit1 sur infos, paramètre CI --no-fatal-infos exit0. Couverture LCOV 7 558/12 507 lignes instrumentées (60,43 % sur 83 fichiers inclus, pas une couverture exhaustive du code), SHA256 419dfd55cf4660aa417eb0d84196ce476fa34a4a14c08789b58d0497d532570b ; rapport non publié. Règles25 précédentes inchangées.
- Contrat de reprise des opérations collection multi-transactions encore à auditer. Aucun changement Firebase réel, CI distante, signature, appareil, coût, fusion ou publication.

### 2027-01-02 — Lot BY : collection enregistrée, progression partielle et reprise du rewatch
- Parent BX `f5960bdd90b6a080fd81071d898d689f8548e705`. Deux rouges Firestore démo : POST collection ou PUT rewatch enregistrait le titre/le compteur avant que le profil XP historique invalide ne fasse retourner 409 ; le client ne pouvait distinguer un titre enregistré d'une écriture rejetée. Rouge Flutter : état de progression en attente et marqueur rewatch perdu en cache ; tentative suivante augmentait le compteur au lieu de reprendre la récompense. Rouge additionnel : marqueur non résolu présenté comme confirmé.
- Réponse de mutation serveur distingue `progression_status` confirmed/reconciliation_required/retry_pending. Seuls conflits de réconciliation profil typés et contention 503 deviennent résultat partiel, jamais verrou de suppression ou exception indéterminée. Le statut ne prétend aucun XP/badge inconnu ; le marqueur rewatch reste jusqu'à attribution transactionnelle, retiré de la réponse quand celle-ci a réussi. Un marqueur non résolu restant signale retry_pending. Rejeu POST/PUT même identité/compteur traite la récompense, sans doublon. Aucune migration implicite.
- Flutter conserve le marqueur serveur en cache propriétaire uniquement, jamais dans payloads d'écriture ; reprise du même compteur et contrôle de la réponse confirmée. Action « Reprendre la récompense » distincte de nouveau rewatch, alerte progression en attente dans collection et écran d'ajout. Les données historiques et le nombre de visionnages restent distincts de leur récompense.
- Deux rouges/5 verts puis 7/7 émulateur ciblés, 1 rouge/24 verts puis 28/28 Flutter ciblés. Test supplémentaire verrou suppression et rouge de marqueur non résolu corrigés. Suite finale émulée backend 294/294, CLI0 pytest0, 128 warnings ; lint0. Couverture backend 2709/3226 instructions (83,97 %), 691/948 branches (72,89 %), combinée 81,46 % ; JSON SHA256 dabdc3a649bf4b2bf65134be8537cc4dfc0efbb060c64fa2b386ca3f19d547da. Flutter251/251, analyse CI0, 198 infos historiques, zéro erreur/avertissement après deux infos de style corrigées. Règles25 précédentes inchangées.
- Les conflits non typés et coupures réseau de résultat inconnu restent explicitement non confirmés ; un flux global multi-transactions n'est pas présenté comme atomique. Appareil, CI distante, Firebase réel et production NON VÉRIFIÉS. Aucun coût, fusion, publication ou donnée réelle.

### 2027-01-02 — Lot BZ : frontière Firebase Admin et décision canonique #14
- Parent BY `fb3b622e636fb3c3a6fdc1482729121de9223ad2`. Sept rouges synthétiques : variables émulateur Auth/Firestore acceptées en production, base implicite, app déjà initialisée ou certificat d'un autre projet accepté, fichier credential configuré manquant entraînant un repli. Aucun accès à un projet réel durant ce diagnostic.
- Refus fermé configuration production avec émulateur ou projet demo, base Firestore explicitement fournie requise (aucun choix de projet/base effectué). App Admin et certificat doivent correspondre au projet configuré, y compris lors de la réutilisation ; fichier configuré absent = échec et non repli. Readiness vérifie la liaison, auth ne transmet aucun jeton au verify SDK si configuration invalide. Messages génériques sans secret, docs et exemple actualisés.
- 7 rouges/3 verts puis 25/25 ciblés auth/liaison ; 2 scénarios supplémentaires (projet demo en production, vérificateur de jeton jamais joint). Suite complète 304/304 Auth+Firestore démo Python3.11.18 verrouillé, pytest0 CLI0, 128 warnings ; flake8 CI0. Flutter251/règles25 précédentes inchangées.
- Le choix explicite du projet Firebase canonique, de la base exacte et des ressources Android Native reste une décision propriétaire. Ne pas confondre garde de configuration avec rapprochement des bases en production. Aucune donnée réelle, CI, fusion, déploiement ou coût.

### 2027-01-02 — Lot CA : initialisation canonique de profil depuis le backend
- Parent BZ `9f93b709219995ac7c7dcb0c08400903cbaa70d5`. Trois rouges Firestore démo : GET /users/me créait un profil sans XP/niveau, un appel interne de bootstrap pouvait propager des champs privilégiés/identité contradictoire, concurrence gardait un squelette. Deux autres rouges : première activité ou récompense sur profil absent créait des compteurs incomplets. Le lot BU refuserait ensuite les statistiques de profil sans XP.
- Fabrique serveur unique de profil canonique (id UID authentifié, email fourni ou vide, XP 0, niveau 1, streaks/compteurs 0, Premium false, préférences timezone UTC et timestamps). Utilisée uniquement lorsque le document n'existe pas, dans la transaction de bootstrap, d'activité ou de première récompense ; l'attribution et son ledger conservent leur valeur réelle. Ne pas écraser un profil existant, mêmes anciennes préférences/champs préservés et verrou suppression maintenu. Aucun champ privilégié arbitraire propagé à la création.
- 3 rouges/1 vert puis 9/9 ciblés bootstrap/verrou ; 2 rouges supplémentaires/4 verts pour première écriture ; suite complète 310/310 Auth+Firestore démo, pytest0 CLI0, 128 warnings, lint0. Flutter251/règles25 précédentes inchangées.
- La concurrence côté SDK Flutter entre lecture et création de profil reste à protéger indépendamment. Aucune correction de documents historiques, donnée réelle, production, CI distante, fusion ou dépense.

### 2027-01-02 — Lot CB : bootstrap client concurrent et édition profil bornée
- Parent CA `900db16046f48a08c8002ce0d586d233a93fb7dc`. Deux rouges sur SDK Flutter/Pigeon simulé : get puis set échoue si backend a créé le profil entre les deux ; updateUserDoc transmettait les champs privilégiés au SDK et utilisait un set merge. Les règles réelles n'ont pas été contournées ou testées avec données réelles.
- Bootstrap via transaction Flutter : relecture en cas de contention, création seulement si absent, sinon mise à jour des champs de profil existants uniquement. Le log est émis après transaction confirmée, pas durant tentative. Édition limitée aux champs autorisés, update (jamais création implicite), refus de totalXp avant I/O. L'auth reste indépendante d'une indisponibilité du bootstrap hors ligne.
- Tests Pigeon des deux tentatives SDK (absence puis profil existant, seconde commande update exactement lastLoginAt/email/displayName, aucun set direct), rejet champ privilégié, diagnostics privés. Deux rouges puis deux verts ciblés après adaptation du codec de test aux valeurs SDK natives (deux tentatives de harness avaient timeout, non assimilées à défaut de produit). 253/253 Flutter final, analyse CI exit0, 198 infos historiques et zéro erreur/avertissement. Dart fix proposait des dépendances transitive any non sollicitées ; pubspec restauré octet pour octet (blob aaef5f3cbdcef2925081836c6194c8d3c71b5879), lock intact SHA256 550b7f2... Aucun ajout de dépendance.
- Backend310/règles25 précédents inchangés. Concurrence réelle multi-appareil, CI distante, APK et production NON VÉRIFIÉS. Aucun déploiement, changement Firebase réel, dépense ou fusion.

### 2027-01-02 — Lot CC : activité quotidienne et reprise foreground propriétaire
- Parent CB `1cc46878a58a293700575b4d2ee69c8a97b438b5`. Rouge Flutter : activité indisponible était ajoutée à un set UID définitif et n'était plus tentée lors d'une reconnexion du même compte dans le processus. Le cycle foreground n'était pas relié à la progression.
- Le root lifecycle remet l'activité à la reprise réelle, uniquement pour le propriétaire dont le bootstrap est terminé (ou indisponible contrôlé), pas en arrière-plan ni pendant suppression de compte. Une seule requête en vol, 30 s de backoff minimal après tentative, 15 min de repos après confirmation ; l'autorité de comptage par jour reste le serveur. Déconnexion/compte changé invalident l'état et une réponse tardive ne peut ni bloquer ni confirmer l'activité du nouveau compte. L'engine exige HTTP200 et résultat UID/streak/counted_today explicitement cohérent ; aucune confirmation inventée en cas d'erreur.
- 1 rouge/4 verts puis 15/15 ciblés (auth, compte, écran racine), test supplémentaire de réponse tardive; suite finale 257/257 Flutter, analyse CI0 : 198 infos historiques, zéro erreur/avertissement. Backend310/règles25 précédents inchangés. Aucun appel d'activité réel, appareil ou production.
- Le repos client peut différer un recontrôle à la frontière d'un jour local ; le calcul du jour serveur reste exact, et un contrat de prochaine frontière temporelle est à examiner séparément. Pas de nouvelle récompense client, pas de paiement ni fusion.

### 2027-01-02 — Lot CD : changement de jour local et réponse de streak fidèle
- Parent CC `f8fb247ebc9db6e0edce9ee878d5bcc9c49412ff`. 2 rouges backend et 1 rouge Flutter : prochaine frontière IANA absente, repos client pouvant manquer minuit local, 409 badges après streak confirmé. Le premier intégral a révélé une autre divergence réelle de contrat : le backend renvoyait new_streak et le client CC attendait current_streak.
- Le serveur expose next_activity_check_at UTC (prochain minuit de la timezone IANA déjà validée) ; preuve Port-au-Prince autour de 05:00 UTC. Client accepte une date UTC bornée et, après la frontière, peut vérifier immédiatement au prochain vrai foreground, tout en maintenant le backoff30s après tentative du jour nouveau. Ancien serveur sans champ garde le repos15min ; aucune activité en arrière-plan. Les nouveaux/anciens noms de streak sont acceptés s'ils concordent ; le backend conserve new_streak et ajoute current_streak. Le résultat de streak confirmé est distinct d'une évaluation badge partielle via le même contrat que quiz ; verrou suppression non masqué.
- Rouge backend 2/30 verts, Flutter1/8 verts, neuf tests ciblés Flutter réussis ; premier intégral backend 310 verts/1 rouge sur alias current_streak, corrigé et compatibilité testée. Suite finale 311/311 Auth+Firestore démo, pytest0 CLI0, 128 warnings, lint0 ; Flutter258/258, analyse CI0 198 infos historiques, zéro erreur/avertissement. Règles25 précédentes inchangées. Aucune activité utilisateur, donnée réelle, CI distante, appareil, fusion ou production.

### 2027-01-02 — Lot CE : connexion adaptée aux écrans compacts et récupération privée
- Parent CD `1d0b5ece6c86692c7202ae2cf0226bd7770fcc39`. Deux vrais rouges widget (clair/sombre, 320dp, texte 2x) : débordement horizontal de 667 px sur Login ; le troisième test Register échouait uniquement par sélecteur de scrollables ambigu. Le bouton Apple non implémenté était cliquable et annonçait « coming soon » en anglais ; Google sans libellé accessible restait actif pendant chargement.
- Connexion : disposition Wrap sans débordement, bouton Google libellé et désactivé lors de la demande, Apple annoncé en français comme indisponible (aucun faux flux), champs email/password avec autofill/action clavier, visibilité avec tooltip. Register préserve son workflow et reçoit les aides texte/clavier. Le dialogue de récupération est scrollable, supporte le clavier et ne conserve pas de contrôleur non libéré.
- Récupération : confirmation booléenne réelle de l'opération courante (pas de succès après changement de session), message conditionnel « si un compte correspond… » sans divulguer adresse ni garantir livraison. Erreur SDK user-not-found indistinguable d'une demande acceptée, autres erreurs conservées. Tests fictifs : aucun envoi réel, aucune donnée utilisateur.
- 2 rouges de layout + 1 erreur harness initiale, puis 11/11 ciblés, 14/14 avec Google double tap, récupération et anti-énumération simulés. Suite finale 264/264 Flutter, analyse CI0, 199 infos (198 historiques + une dépréciation import Material dans nouveau test), zéro erreur/avertissement. Backend311/règles25 précédents inchangés. Identité visuelle existante et navigation conservées.
- Clavier/lecteur écran appareil, Google Sign-In réel, fournisseur email, CI distante, APK et production NON VÉRIFIÉS. Aucun service réel, paiement, fusion ou publication.

### 2027-01-02 — Lot CF : identité Collect Story réelle et lancement plus fluide
- Parent CE `ea5433cfdca7e650e509a7f0504ecc5a2dc4b4b0`. Deux rouges Widget : le logo officiel RGB opaque était recoloré par Image.color (aplat au lieu de l'identité), et le splash ne respectait pas la préférence mouvement réduit / imposait une attente prolongée. L'asset existant est conservé octet pour octet.
- Composant partagé CollectStoryBrandMark rend le logo noir/blanc original sans tint, rogne uniquement les marges par layout Flutter, décodage dimensionné à l'écran et sémantique. Login remplace l'icône générique par ce vrai logo, style rouge/noir préservé. Animation splash courte 700 ms + minimum 900 ms ; mouvement réduit achève l'animation et le gate visuel promptement. Le routeur attend toujours l'état Auth réel avant navigation ; timer annulé à dispose.
- 2 rouges, puis 9/9 ciblés ; preuve raster du logo réellement rendu : pixels blancs et noirs après précache de l'asset (premier harness capture sans précache avait échoué). Capture QA Login 390dp×940dp, pixel ratio2 = 780×1880, Roboto/MaterialIcons chargés du SDK, couleurs UI intactes, données fictives : Library privée. Test capture cible seul exit0. Ce n'est pas un APK ou une capture appareil. 
- Flutter267/267 intégral ; confirmation ciblée 3/3 et analyse CI0 après style final, 201 infos (199 précédentes + 2 imports Material de widget/test), 0 erreur/avertissement. Backend311/règles25 précédentes inchangées. Appareil et production NON VÉRIFIÉS, aucun coût, fusion ni déploiement.

### 2027-01-02 — Lot CG : onboarding accessible, honnête et persistant
- Parent CF `639b7f8bcbc8939527c43d143c61014ca0c33ca4`. Deux rouges widgets clair/sombre : débordement vertical de 1174 px à 320dp et texte 2x. PageController non libéré, préférence d'introduction ignorait le résultat de persistance et son provider restait figé pendant la session.
- Onboarding utilise espace scrollable/contraintes adaptées, logo original, indicateur d'étape vocal, navigation sans double lancement, respect mouvement réduit et PageController dispose. Copy française révisée pour éviter la promesse d'un catalogue exhaustif ou récompense sur À voir. Après confirmation, préférence locale sauvegardée et état Riverpod synchronisé ; si stockage échoue, session peut continuer sans prétendre que persistance a réussi. Aucun service cloud.
- 2 rouges puis 4/4 ciblés (3 étapes navigation et préférence vraie, clair/sombre 320dp2x). Flutter269/269 intégral ; style final ciblé 4/4, analyse CI0 202 infos (201 précédentes +1 import Material nouveau test), zéro erreur/avertissement. Backend311/règles25 précédents inchangés. Aucun appareil, production, déploiement, fusion ou dépense.

### 2027-01-02 — Lot CH : erreurs de connexion confidentielles et françaises
- Parent CG `bffea421ba2bbad7b10466d1d53e2784ead42b9a`. Rouge synthétique : erreurs SDK user-not-found, wrong-password, invalid-credential et user-disabled donnaient quatre messages discriminants en anglais, et logs révélaient les codes. Aucun compte réel interrogé.
- Une réponse générique FR identique pour ces erreurs de connexion (et journal fixe credentials rejected), sans détails d'identité. Les messages actionnables réseau, adresse invalide, limite de tentatives, mot de passe faible et réauthentification restent distincts. Inscription invite génériquement à connexion/récupération en cas de difficulté. Google annulation/échec/configuration indisponible formulés en français, sans diagnostic package/certificat exposé au client.
- 1 rouge/9 verts puis 15/15 tests ciblés auth et accès ; Flutter270/270 intégral, ultime ciblé 15/15 et analyse CI0 après style (202 infos historiques, zéro erreur/avertissement). Backend311/règles25 précédents inchangés. Cette uniformité UI/journal ne prouve pas la protection anti-énumération effective du fournisseur Firebase ni ses paramètres déployés.
- Aucun accès réel, modification console, envoi, données, paiement, CI distante, appareil, fusion ni production.

### 2027-01-02 — Lot CI : expérience de visionnage Flutter, accessibilité et données intactes
- Parent CH `a9a002afc2f6d8d5ce01148f8badcad31134588a` : archive GitHub propre reproduite, arbre `68a3ac043008c2a144cf67c8b91b74b375bbf2a2`, 311 backend + 270 Flutter + 25 règles réussis, analyse/flake8/actionlint OK, aucun workflow distant de ce SHA retourné.
- Sur le journal de visionnage, 3/3 rouges synthétiques : débordement horizontal de 20 px à 300dp/texte 2x, date absente et impact absent remplacés arbitrairement par unknown/50 lors de l’édition, ancienne période libre remplacée par unknown. Aucune donnée réelle touchée.
- Les étoiles sont des boutons 48dp accessibles, disposés en Wrap ; les légendes et CTA s’adaptent au texte agrandi, le clavier et la zone sûre sont respectés. La date d’origine est conservée tant qu’aucun choix n’est confirmé, y compris période libre et date hors limites ; l’annulation du calendrier ne modifie rien. Impact absent reste absent, choix utilisateur explicites et date de création préservés. Calendrier adapté au thème et libellés FR. Aucun changement de backend ni de dépendance.
- 7/7 scénarios ciblés (300/320dp 2x, clair/sombre, choix note/date, annulation et date legacy, clavier, conservation), suite finale 277/277 Flutter en 48 s, analyse CI0 : 196 infos (202 au parent), zéro erreur/avertissement. Ne pas assimiler les tests widgets à une validation appareil physique. Backend/règles/lock identiques au parent, APK et Firebase réel toujours non vérifiés. Aucune fusion, publication, dépense ou migration.

### 2027-01-02 — Lot CJ : Quiz Studio premium et tolérant aux anciennes métadonnées
- Parent CI `48da9858c6a4e677105a12bf8f041e451b4b3031`. Deux rouges widgets : débordement compact 300dp avec texte 2x et erreur de cast int? sur réponse de catalogue hétérogène. Aucun compte ni catalogue réel consulté.
- Statistiques 2/4 colonnes adaptatives, filtres ChoiceChip accessibles et sélection visible au lieu de barre fixe 40px, badges/catégories qui se replient, carte Material interactive uniquement si disponibilité serveur explicite et identité/type reconnus. Métadonnées optionnelles malformées ne font plus crasher l’écran ; état non disponible et totaux non confirmés honnêtement présentés. Une valeur XP non confirmée déclenche l'avertissement même si les scores sont valides ; conservation du style et des catégories, route quiz canonique.
- 4/4 ciblés : 300dp/2x, payload legacy sans navigation invalide, filtre et navigation valide, XP non confirmé. Suite finale 281/281 Flutter en 48 s, analyse CI0 : 192 infos, zéro erreur/avertissement. Backend/règles/lock inchangés (311/25 précédents). APK, lecteur écran réel, performances et Firebase production restent non vérifiés. Aucune fusion, dépense, donnée réelle ni déploiement.

### 2027-01-02 — Lot CK : confidentialité locale, préférences réellement enregistrées
- Parent CJ `4ea2fd6efb236054e2e2e534ad17049111354e95`. Deux rouges synthétiques sur le vrai contrat SharedPreferences simulé : write false affichait néanmoins une préférence active, deux modifications rapprochées s'engageaient en parallèle et risquaient de persister dans l'ordre inverse. Aucune donnée réelle ou télémétrie envoyée.
- Les trois préférences locales de confidentialité attendent la restauration, mettent les écritures en file, n'affichent le changement qu'après persistance confirmée, rechargent le cache spéculatif du plugin si échec, et renvoient un résultat explicite. Désactivation des switches avant hydratation, message FR si échec, garde mounted ; le reset global tient compte des résultats confidentialité et notifications. La collecte/vérification Crashlytics manuelle reste régie par le service existant ; mécanismes serveur non activés, thème/langue inchangés.
- 6 nouveaux tests : write refusé, ordre des écritures, restauration, autres préférences, nouvelle tentative, disposal et feedback UI (faux notifier UI distinct). Avec les 7 tests de consentement/crash, 13/13 ciblés réussis. Régression 287/287 Flutter 51s (avant tri alpha des imports test), dernière analyse 193 infos, zéro erreur/avertissement, ciblé final 13/13 après tri. Backend/règles/lock inchangés. Stockage réel appareil, APK, CI distante et production NON VÉRIFIÉS. Aucune fusion/déploiement/dépense.

### 2027-01-02 — Lot CL : thème et langue, persistance confirmée
- Parent CK `458d63870692cc573af0d6ed038732137b411d2d`. Trois rouges sur store SharedPreferences synthétique : écriture refusée affichait quand même thème/langue choisis ; changements rapides de thème/langue partaient en parallèle, avec risque de persister dans l'ordre inverse.
- Une petite file commune ConfirmedStringPreference sérialise les deux préférences, attend restauration, ne publie l'état qu'après succès, recharge le cache du plugin en cas d'échec et garde mounted. Les erreurs sont signalées en français ; le reset agrège les quatre catégories effectivement sauvegardées. Langue présentée comme préférence locale, pas une traduction complète. Aucun changement du style, de la logique métier ou du backend.
- 5 nouveaux tests (3 rouges reproduits puis correction, choix pendant restauration, code invalide, disposal) ; 15/15 tests préférences ciblés avec privacy/notifications. Flutter292/292 intégral en 69s ; analyse CI0 192 infos, zéro erreur/avertissement. Backend/règles et lock inchangés (311/25 précédents). Aucun appareil/CI distante/production, aucune dépense/fusion.

### 2027-01-02 — Lot CM : contrat API des actions de compte Flutter/Kotlin
- Base CL 38421441950c01ffacd02281e25c41249b790028. OpenAPI issu du code réel : quatre opérations de compte (GET auth/me, POST auth/logout, PATCH users/me, DELETE users/me) renvoyaient des schémas JSON de succès vides ; les clients Android ne pouvaient pas générer des types fiables.
- Trois modèles de réponse explicites : identité (id, email et fournisseur nullables, sans session/token), confirmation de message, suppression confirmée (deleted=true). Les quatre réponses HTTP existantes gardent leurs clés et valeurs ; aucune modification de l'autorité métier, des règles, de l'authentification ou des opérations Firestore.
- RED : 1 échec (schéma absent), 2 verts. Après correction : 27/27 ciblés ; flake8 ciblé 0 ; suite intégrale backend 314/314 sur émulateurs Auth+Firestore démo (86.25s, pytest0, CLI0, 128 warnings historiques). Premier run pytest314/314 CLI2 sur notification locale de mise à jour Firebase CLI, reproduit intégralement avec configuration locale isolée CI0.
- OpenAPI : 68 opérations, 6 avec schéma JSON 2xx non vide contre 2 auparavant ; 62 restent à spécifier (catalogue dynamique et autres domaines). Aucune génération massive de DTO ni changement Kotlin. Flutter292 et règles25 précédents inchangés (non relancés dans ce lot). Aucun CI distant, donnée réelle, fusion, déploiement ni coût.

### 2027-01-02 — Lot CN : porte explicite de signature réelle CI
- Base CM 75ceaff68ad6fb5fb1075176617407974f95ede8. Audit des sept PR ouvertes : #34 3e9c4e1 CI historique success (R8 clé éphémère, smoke API 29 et 34, signature réelle ignorée). CM descendant 90 commits, 0 derrière. #24/#32 également ancêtres CM, PR #18/#19 divergentes avec CI échouée, #27/#29 documentaires Draft divergentes. Aucune fusion indépendante.
- Défaut confirmé dans .github/workflows/ci.yml : la détection des secrets réels était automatique sur pull_request/push. Si configurés, les APK/AAB signés réels pouvaient être générés et placés dans les artefacts d'un dépôt public. L'absence actuelle de secrets constatée dans le run #34 ne constituait pas une protection suffisante. Pas d'exposition réelle constatée.
- Correction minimale : signature réelle réservée au déclenchement manuel sur main avec entrée booléenne explicite authorize_real_release_artifacts (default false, libellé signalant la publication des artefacts). Les builds QA R8 éphémères et smoke conservent leurs gates ; aucune activation automatique, aucune manipulation de secret.
- RED 1 échec d'absence workflow_dispatch ; GREEN 1/1 test de politique, actionlint et flake8 ciblés exit0. Backend, Flutter, rules et locks identiques au lot CM (314, 292, 25 précédents non relancés). CI distante du nouveau SHA, vrai APK et production NON VÉRIFIÉS. Aucun déploiement, aucune modification de main, aucun coût.

### 2027-01-02 — Lot CO : identifiant Crashlytics manquant au démarrage R8
- Parent CN df2120cc958c7ea837b64758d16a0c7a687fd4f3. Run 53322865909 : lancement R8 échoue sur API 29 et 34, variantes non minifiées opérationnelles ; signature réelle ignorée. Artefact 18477410936 (SHA-256 9b5c87895eaf2efaceb69900247938dcc05cd13f460feca5fdd667e46ca44e14), logcat API29 lignes 733/745/747, API34 1956/1968/1970 : exception FirebaseInitProvider, Crashlytics build ID absent.
- Le SDK Flutter Crashlytics est présent mais son plugin Gradle n'était pas déclaré/appliqué. Ajout ciblé du plugin officiel 3.0.8 dans settings.gradle.kts/app/build.gradle.kts ; uploads mapping et symboles natifs désactivés pour chaque build type. La collecte au démarrage reste interdite (manifest false), consentement Dart inchangé, R8/release/minification et signature explicite conservés. Références : https://firebase.google.com/docs/crashlytics/android/get-started et https://firebase.google.com/docs/crashlytics/android/get-deobfuscated-reports .
- Test statique : 1 échec/1 succès avant correction, 2/2 après, flake8 ciblé code 0. La compilation Gradle et les deux démarrages R8 du nouveau candidat NE SONT PAS validés à ce stade. Aucun APK signé réel, aucune modification Firebase, aucune fusion ni mise en production.

### 2027-01-02 — Fusion de #34 dans main, CI post-merge verte et QA appareil
- **Fusions à 17:41:55–17:41:57Z** : #34 « parité Kotlin » (237 commits) fusionnée dans `main` par le propriétaire, merge commit `7394c85`. #32 (security hardening lots 1–4) et #24 (lot C Docker/release Android) marquées `merged` au même instant : leurs contenus étaient déjà ancêtres de #34. PR encore ouvertes : #29, #27 (docs, drafts) et #19, #18 (P0 Firestore, drafts de décembre — contenu largement intégré via les lots #22/#23/… ; décision de clôture à prendre par le propriétaire).
- **CI post-merge `main`** : run sur `7394c85` SUCCESS complet (10/10 jobs), dont « Android smoke test (R8 + no-minify) » — le correctif Crashlytics du lot CO (`2e48578`, plugin Gradle 3.0.8) est donc validé sur CI réelle, R8 API 29/34 démarrant sans crash. « Secret scan » et la porte de signature réelle (lot CN) aussi verts.
- **QA appareil S9+ (4845304e564f3098)** : APK debug du SHA fusionné `2e48578` construite avec Flutter 3.50.3 (`--dart-define=PHYSICAL_DEVICE=true`, ~36 min à froid), `adb install -r` OK, lancement OK. Backend local venv (pile modernisée) `uvicorn main:app` + `adb reverse tcp:8000` : `/stats`, `/xp-history`, `/history`, `/trending`, `/popular`, `/top-rated`, `/record-activity`, `/movie/{id}` (détail, crédits, vidéos, recommandations, watch-providers) tous en 200 ; deux 503 initiaux à froid (`/stats`, `/popular`) rattrapés par le retry. Écran Progression restauré : année dynamique « Année 2027 », Collection Score 16/100, 1 favori ; navigation utilisateur réelle observée sur la fiche film.
- **Incident hôte** : disque C: saturé pendant le build (pagefile ~13,7 Go + caches Gradle regonflés → 255 Mo libres ; watchdog maison a stoppé le build). 5 démons Gradle arrêtés, caches régénérables `~/.gradle/caches/8.11.1` (4,5 Go) et `build-cache-1` (1,2 Go) supprimés → 6,6 Go libres, build relancé avec succès. `modules-2`, `Pub\Cache`, SDK Flutter et `.codex` non touchés.
- **Non vérifié** : APK/AAB réellement signés (porte manuelle CN), données Firebase de production, iOS, tests unitaires relancés sur `7394c85` (identiques au lot CO hors doc).
