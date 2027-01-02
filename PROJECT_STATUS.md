# Collect Story — État de référence du projet

> Tableau de bord courant. Le registre historique détaillé est conservé dans [`docs/PROJECT_MEMORY.md`](https://github.com/wenslyferdinand-Mudoo/Collect-Story/blob/fix/audit-complet-20261211/docs/PROJECT_MEMORY.md) sur la branche de la PR #21. Ce fichier résume l'état vérifié à la date indiquée ci-dessous ; il ne remplace pas les preuves GitHub ni les validations techniques.

- **Dépôt :** https://github.com/wenslyferdinand-Mudoo/Collect-Story
- **Date de mise à jour :** 2027-01-02 14:40 UTC−05:00 (EST)
- **Branche de référence :** `main`
- **Commit de `main` observé :** `7394c85441907d437985e123f498a59ea994b169`
- **État général :** CONSOLIDATION FUSIONNÉE — PR #34 (parité Kotlin, 237 commits) fusionnée dans `main` ; CI post-merge 10/10 verte. #32 et #24 marquées merged (contenus ancêtres de #34). Restent ouvertes : #29, #27, #19, #18 (drafts).

## 1. Synthèse exécutive

| Sujet | Statut | État observé |
|---|---|---|
| Issue #14 — sécurité Firestore | EN COURS / NON VALIDÉ | Toujours ouverte. La validation opérationnelle, y compris la preuve des règles réellement déployées, n'est pas démontrée. |
| PR #21 — registre mémoire | FUSIONNÉE | Fusionnée le 2026-12-29 dans `main`. |
| PR #24 — Lot C | FUSIONNÉE | Marquée merged le 2027-01-02 : son contenu était ancêtre de #34. |
| Lot B / PR #23 | CONFIRMÉ | Fusion squashée dans `main` au commit `f796f74e...`; CI post-merge #158 réussie. |
| Google Labs Jules | NON VÉRIFIÉ | Déclenchement de la tâche Jules non démontré. |
| Lot D | NON AUTORISÉ | Ne pas commencer sans GO explicite. |

## 2. Historique Git récent

### Branche main
- **Commit courant observé :** [`f796f74e3d87a605b76515ea78d1919e998a8b9f`](https://github.com/wenslyferdinand-Mudoo/Collect-Story/commit/f796f74e3d87a605b76515ea78d1919e998a8b9f).
- **PR #23 — Lot B :** fusionnée ; sécurisation de la suppression de compte, gamification autoritaire, protections Firestore, pagination et validations associées.
- **PR #22 — Lot A :** commit de fusion précédent `2bd70e400dc6215e6ed15cb38de3bbf79bf86475`, portant notamment sur les proxys externes authentifiés et l'unification Firestore.
- **CI post-merge #158 :** PASS selon le dossier de la PR #24 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/48973397787.

### PR #21 — documentation mémoire
- Lien : https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/21
- Branche : `fix/audit-complet-20261211`
- Head observé : `ad884a26cc4b889c55a647bec93f0323b78969d9`
- État observé : ouverte, non fusionnée, `mergeable=false`, 3 commits, 1 fichier modifié.
- Document : `docs/PROJECT_MEMORY.md`.
- Dernier run documenté : #74, FAIL sur quatre jobs ; causes détaillées non récupérées lors de cette revue historique.
- Issue de suivi : https://github.com/wenslyferdinand-Mudoo/Collect-Story/issues/20
- **Décision :** ne pas fusionner sans résolution des checks et satisfaction des protections/reviews.

### PR #24 — Lot C : Docker et release Android
- Lien : https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/24
- Branche : `fix/lot-c-docker-android-20261212`
- Base : `main` à `f796f74e3d87a605b76515ea78d1919e998a8b9f`
- Head : `8b3125bfc0a676179dc9564fd297518bb4411374`
- État observé : ouverte, non fusionnée, non draft ; 17 commits, 18 fichiers modifiés.
- Périmètre : Docker multi-stage/non-root/healthcheck ; Gradle et wrapper ; signature Android ; manifeste fusionné et permissions ; configuration Firebase CI non secrète ; jobs CI Android et Docker.
- **Aucun déploiement ni fusion effectués.**

## 3. CI/CD — état détaillé

### Run #167
- Lien : https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/48984145343
- Commit testé : `8b3125bfc0a676179dc9564fd297518bb4411374`
- État global : **FAIL**.

| Job | Résultat | Preuve / remarque |
|---|---|---|
| Firestore rules emulator tests | PASS | Étape de tests Emulator terminée avec succès. |
| Android release build + merged manifest audit | FAIL | La génération du manifeste fusionné s'est terminée par `BUILD SUCCESSFUL`, puis le script a échoué sur `find: ‘android/app/build/intermediates’: No such file or directory` (exit code 1). |
| Secret scan | PASS | Job Gitleaks terminé avec succès. |
| Flutter analyze + test | PASS | Format check, analyze et tests terminés avec succès. |
| Backend lint + pytest | PASS | Flake8, mypy et pytest terminés avec succès selon les étapes du job. |
| Account deletion Auth + Firestore emulator integration | PASS | Intégration exécutée contre les émulateurs et job réussi. |
| Docker build + runtime healthcheck | PASS | Build image et vérification du healthcheck terminés avec succès. |

**Conséquence :** les contrôles Android suivants ont été SKIPPED : vérification de l'échec fail-closed sans credentials, génération de clé éphémère, build APK R8, vérification des vrais secrets, build signé APK/AAB et upload des artefacts. Ces points ne sont donc **pas validés** par le run #167.

**Cause directement observée :** le script d'audit cherche `android/app/build/intermediates`, chemin absent dans le runner après la tâche de génération du manifeste. La cause de l'échec du job est ainsi identifiée au niveau de la commande de recherche ; la correction appropriée du chemin et la réussite des contrôles suivants restent à démontrer.

## 4. Sécurité Firestore — priorité P0 #14

- Issue : https://github.com/wenslyferdinand-Mudoo/Collect-Story/issues/14
- Statut : **EN COURS — VALIDATION OPÉRATIONNELLE NON ACQUISE**.
- Les tests Firestore Emulator du run #167 sont PASS, mais cela ne suffit pas à démontrer à eux seuls la conformité de tous les chemins, l'isolation complète, l'allowlist du profil, l'absence de contournement par sous-collections ou l'état réellement déployé.
- Le run #167 ne prouve pas que les règles actuellement actives en production correspondent au fichier du dépôt.
- Les changements récents du Lot A/B et les tests Emulator doivent être réconciliés avec la matrice complète des chemins Firestore et les flux Admin SDK.
- Ne pas déclarer #14 VALIDÉE avant revue de tous les critères d'acceptation et preuves opérationnelles.
- Ne pas fusionner de PR liée à #14 ou dépendante de sa sécurité avant validation et autorisation explicite.

## 5. Google Labs Jules

- Mentions antérieures dans les issues : elles ne prouvent pas le démarrage d'une session.
- Aucun message de confirmation, commit ou résultat attribuable à la tâche #14 n'est établi par les preuves consultées ici.
- **Formulation obligatoire :** « Déclenchement de la tâche Jules non démontré. »

## 6. Décisions et garde-fous actifs

1. Maintenir l'issue #14 comme priorité technique P0.
2. Ne pas fusionner la PR #24 tant que le job Android est en échec et que les contrôles sautés ne sont pas exécutés avec succès.
3. Ne pas fusionner la PR #21 tant que ses checks et exigences de revue/protection ne sont pas satisfaits.
4. Ne pas commencer le Lot D sans GO explicite.
5. Ne pas modifier les règles Firestore, secrets, données ou production sans autorisation explicite.
6. Ne pas approuver une PR au nom du propriétaire et ne pas contourner les protections GitHub.
7. Pour chaque nouvelle entrée, conserver les anciennes observations et ajouter une nouvelle section horodatée ; corriger les erreurs par une entrée explicite, sans réécrire l'historique.

## 7. Risques et prochaines actions

| Priorité | Action | État |
|---|---|---|
| P0 | Poursuivre l'audit opérationnel de #14 : chemins, allowlist, données autoritaires, isolation, sous-collections, Admin SDK et preuve de déploiement. | À faire / preuves partielles |
| P1 | Corriger dans le périmètre Lot C le chemin de recherche du manifeste fusionné, sans toucher aux règles Firestore ni au périmètre Lot D. | Cause identifiée ; correction non réalisée ici |
| P1 | Relancer la CI de la PR #24 et vérifier le manifeste, l'échec sans signature, le build APK R8 et les éventuels builds signés. | NON VALIDÉ |
| P1 | Revoir intégralement PR #24 : diff, reviews, conversations, checks à jour et branche sans retard. | NON TERMINÉ |
| P2 | Reprendre PR #21 et issue #20 pour intégrer proprement le registre historique existant. | BLOQUÉE par état CI/review observé |
| P2 | Vérifier exhaustivement que chaque job exécutant Flutter utilise une version exacte épinglée. | NON VÉRIFIÉ exhaustivement dans ce relevé |

## 8. Protocole de mise à jour continue

À chaque avancée, ajouter une entrée au début du journal ci-dessous contenant :
- date, heure et fuseau ;
- issue/PR, branche et SHA ;
- commits et fichiers modifiés ;
- preuves CI et résultats de tests ;
- changements et impact ;
- décisions et autorisations ;
- commentaires/reviews et activité Jules vérifiable ;
- risques, blocages et éléments NON VÉRIFIÉS ;
- prochaine action recommandée.

Ne jamais remplacer un statut ancien sans garder sa trace chronologique. Ajouter aussi un commentaire factuel dans l'issue #20 après chaque audit ou activité significative.

## 9. Journal des mises à jour

### 2026-12-12 09:34 UTC−05:00 — Création du tableau de bord courant
- **Type :** documentation / suivi projet.
- **Acteur :** assistant ChatGPT via intégration GitHub.
- **Branche de travail :** `docs/project-status-20261212`, créée depuis le commit `f796f74e3d87a605b76515ea78d1919e998a8b9f`.
- **Fichier :** `PROJECT_STATUS.md`.
- **Constats CONFIRMÉS :** `main` observée au SHA indiqué ; PR #21 ouverte et non fusionnée avec `mergeable=false` ; PR #24 ouverte et non fusionnée ; run #167 terminé en FAIL ; six jobs PASS et job Android FAIL.
- **Cause CI observée :** recherche d'un répertoire `android/app/build/intermediates` absent après génération réussie du manifeste fusionné.
- **Validations :** lecture des métadonnées GitHub, état des PR, étapes des jobs et journal du job Android. Aucun test supplémentaire n'a été lancé pour cette opération documentaire.
- **Décision :** documenter l'état observé et ouvrir une PR documentaire ; aucune fusion, aucun déploiement, aucune modification de code applicatif ou de règles Firebase.
- **Risques / éléments non vérifiés :** validation de production de Firestore, contrôles Android sautés, état des secrets de distribution, exhaustivité du pinning Flutter et activité Jules.
- **Prochaine action :** faire relire le document ; traiter séparément l'échec du job Android dans le périmètre Lot C et poursuivre la priorité #14.

---

**Règle fondamentale :** AUDITER → STABILISER → SÉCURISER → TESTER → VALIDER → AMÉLIORER.


### 2026-12-12 09:37 UTC−05:00 — Publication de la PR documentaire #25
- **Type :** suivi de publication documentaire.
- **PR :** https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/25
- **Branche :** `docs/project-status-20261212`.
- **Commit courant au moment de l'ouverture :** `244c63b205575329ef7232c08e4e52e95b578303`.
- **Diff :** un fichier ajouté, `PROJECT_STATUS.md` (138 lignes ajoutées au moment de l'ouverture).
- **État PR :** ouverte, non fusionnée, non draft ; GitHub indiquait `mergeable=true` au contrôle initial. Aucune review ni conversation de revue n'était enregistrée au premier contrôle.
- **CI :** run #168 (ID `48986463165`) déclenché sur la PR, EN COURS au moment du relevé ; résultat final NON VÉRIFIÉ.
- **Décision :** laisser la PR en attente de revue ; aucune fusion ni aucun déploiement.

### 2027-01-01 — Lot B : rétablir un contrôle Android fiable
| Contrôle | Statut |
|---|---|
| Lecture du job Android #34 sur SHA `3e9c4e1` | VALIDÉ : 5/8 variantes non conformes malgré badge vert |
| Propagation des échecs et verrou de preuves API29/API34 | VALIDÉ en simulation : 10/10 scénarios |
| Protection du téléphone contre le diagnostic destructif | VALIDÉ en simulation, aucune connexion appareil réel |
| Nouvelle exécution CI Android / résolution des crashs | NON VÉRIFIÉ |
| Recette physique / diffusion | BLOQUÉ |
Candidat isolé, PR #34 originale et main préservées.

## 2027-01-01 — Lot A en branche (candidat, pas de production)

- [x] Contrat XP 0 / 10 / 12 documenté et testé sur état persisté.
- [x] Retry, transition wishlist/Vu, idempotence des récompenses, concurrence
  et marqueurs historiques vérifiés localement avec données fictives.
- [x] Compatibilité du format memoryTag Flutter.
- [ ] Intégrer en sécurité le candidat #34 et recetter le gate Android
  (faux positif de sortie 0 malgré échecs dans les logs smoke).
- [ ] Contrat multi-appareils et Android Native via AI Studio.
- [ ] Aligner les règles réellement déployées (ancienne version du 08/07/2026
  observée, issue #14), après conservation des données et accord distinct.
- [ ] Fusion, production, release physique et vérification des droits réels.

**Statut global : NO-GO production.** Les preuves portent sur une copie isolée,
pas sur une modification du projet Firebase ou des données existantes.

### 2027-01-01 — Lot C : protection API contre les abus
| Contrôle | Statut |
|---|---|
| Limite dépassée : 500 et contournement X-Forwarded-For | Reproduits puis corrigés |
| 429, Retry-After, CORS, expiration, capacité bornée | VALIDÉ en ASGI isolé (6/6) |
| Suite backend avec variables fictives | VALIDÉ localement (62 réussis, 5 sautés) |
| Quota distribué, proxy de confiance et charge hébergée | NON VÉRIFIÉ |
Aucune modification de données réelles ni déploiement.

### 2027-01-01 — Lot D1 : identité et révocation Firebase
| Contrôle | Statut |
|---|---|
| SDK Firebase invalid/revoked/disabled et JWT incomplet | VALIDÉ en tests isolés |
| JWT backend ancré au compte Firebase actif | VALIDÉ en tests isolés |
| Logout : refresh d'un autre compte refusé | VALIDÉ en tests isolés |
| Autorité admin par claim Firebase signé | VALIDÉ en tests isolés |
| Contrôles HTTP réels dans ASGI, suite backend | 72 réussis, 5 sautés |
| Persistance inter-processus des rotations, recette Flutter/Firebase Auth | NON VÉRIFIÉ / restant |
Aucune donnée réelle modifiée. Les anciens jetons non ancrés requièrent un nouvel échange Firebase.

### 2027-01-01 — Lot D2 : sessions persistantes
| Contrôle | Statut |
|---|---|
| Rotation Firestore atomique, replay et logout | VALIDÉ en émulateur local |
| Propriétaire/tiers/anonyme : session inaccessible | VALIDÉ : 10 tests de règles |
| Suppression récursive de la session et refus en cas de panne | VALIDÉ sur données synthétiques |
| Suite backend, tests Firestore opt-in | 76 réussis, 3 sautés |
| Recette intégrée Flutter / Firebase Auth réel, purge et quotas | NON VÉRIFIÉ |
Aucune règle déployée ni utilisation de Firebase réel.

### 2027-01-01 — Lot E : Flutter et rotation sûre
| Contrôle | Statut |
|---|---|
| Reproduction du défaut de refresh parallèle | Trois rotations au lieu d'une, corrigé |
| Contrôles session Flutter (adaptateur HTTP et stockage mockés) | 12/12 VALIDÉS |
| Suite Flutter avec Flutter 3.50.3/Dart 3.14.3 | 22/22 VALIDÉS, 0 erreur/avertissement analyse |
| Verrou SDK et dépendances reproduits | VALIDÉ hors ligne, workflow distant non exécuté |
| APK, Google/Firebase Auth, Galaxy S9+ | NON VÉRIFIÉ |
Aucune production modifiée.

### 2027-01-01 — Lot F : consolidation contrôlée de #34
| Contrôle | Statut |
|---|---|
| Réconciliation fonctionnelle A–E / #34 plus B | VALIDÉ sur candidat isolé, pas de fusion PR |
| Backend + Auth/Firestore demo + règles | 111/111 backend ; 22/22 règles VALIDÉS |
| Rewatch 0 XP sur À voir, +5 sur incrément éligible, replay / contention | VALIDÉ en tests transactionnels |
| Flutter 3.50.3 | 28/28 VALIDÉS ; 0 erreur, 0 avertissement analyse, infos 230 |
| Verrou npm/Flutter, Bash CI, flake8 | VALIDÉ localement |
| Redis réel, CI distante, APK signé, recette physique, règles déployées | NON VÉRIFIÉ |
Les preuves de cette branche ne valent pas preuve de production. Code natif AI Studio non modifié.

### 2027-01-01 — Lot G : cohérence quiz / XP
| Contrôle | Statut |
|---|---|
| Deux réponses contradictoires concurrentes | Défaut reproduit puis corrigé |
| Résultat, score et récompense cohérents dans une transaction | VALIDÉ en émulateur Firestore |
| Historique et événement orphelin | Conservés ; reconstruction refusée |
| Suite backend Auth + Firestore demo | 116/116 VALIDÉS |
| Recette quiz Flutter/Kotlin sur appareil, catalogue réel | NON VÉRIFIÉ |

### 2027-01-01 — Lot H : direction artistique et accessibilité Home
| Contrôle | Statut |
|---|---|
| Identité type+ID et double tap « Ma liste » | VALIDÉ en widgets Flutter |
| Hero, rails et catégories à 320dp / texte x2 | VALIDÉ en tests, 0 overflow observé |
| CTA min. 48dp, état désactivé et action sémantique | VALIDÉ en tests |
| Suite Flutter | 33/33 VALIDÉS ; analyse 0 erreur et 0 avertissement |
| Aperçu rendu véritable / catalogue réel / appareil | Aperçu synthétique VALIDÉ ; catalogue et appareil NON VÉRIFIÉS |

### 2027-01-01 — Lot J : confidentialité collection Flutter
| Contrôle | Statut |
|---|---|
| Cache historique global et compte différent | Défaut reproduit, cache ancien intact ; correctif VALIDÉ |
| Isolation UID, déconnexion, réponse tardive, résultat d'un tiers | VALIDÉ en tests locaux synthétiques |
| Requête Firebase liée au propriétaire, Firebase absent | VALIDÉ en test Dio, 0 réseau |
| Suite Flutter | 40/40 VALIDÉS ; analyse 0 erreur/0 avertissement |
| Auth/Firestore physiques, cache recherche, stockage chiffré | NON VÉRIFIÉ / à traiter |

### 2027-01-01 — Lot K : confidentialité de l'historique de recherche
| Contrôle | Statut |
|---|---|
| Historique global inter-compte | Reproduit, corrigé en tests simulés |
| Effacement ciblé et ordre des opérations | VALIDÉ, historique legacy préservé |
| Compte absent / changement de compte | VALIDÉ, aucune écriture tardive |
| Suite Flutter | 45/45 VALIDÉS, analyse 0 erreur/0 avertissement |
| Recette sur appareil et stockage physique | NON VÉRIFIÉ |

### 2027-01-01 — Lot L : cycle de vie Auth / profil
| Contrôle | Statut |
|---|---|
| Ancien écouteur et XP d'un autre compte | Défaut reproduit puis corrigé |
| Annulation, changement d'UID, bootstrap tardif et erreur du flux | VALIDÉ en tests synthétiques |
| Suite Flutter | 49/49 VALIDÉS, analyse 0 erreur / 0 avertissement |
| Cycle connexion, échange JWT, suppression après réauth et appareil | NON VÉRIFIÉ intégralement ; contrôles suivants |

### 2027-01-01 — Lot M : sécurité suppression de compte Flutter
| Contrôle | Statut |
|---|---|
| Compte changé durant obtention jeton | Défaut simulé reproduit puis corrigé |
| UID confirmé avant/pendant réauth et appel DELETE | VALIDÉ en tests locaux sans réseau |
| Confirmation serveur exacte et absence de nettoyage du compte suivant | VALIDÉ en tests simulés |
| Suite Flutter | 56/56 VALIDÉS ; analyse 0 erreur / 0 avertissement |
| Appareil physique, nettoyage local UID et concurrence SDK complète | NON VÉRIFIÉ |

### 2027-01-01 — Lot N : stabilité initiale des sessions Flutter
| Contrôle | Statut |
|---|---|
| Échange tardif après logout / nouveau login | Défaut reproduit puis corrigé ; stockage simulé |
| UID et contrat token stricts, logout lié au jeton d'origine | VALIDÉ en tests locaux |
| AuthNotifier : réponse périmée et nouveau compte | VALIDÉ en tests synthétiques |
| Suite Flutter | 66/66 VALIDÉS ; analyse 0 erreur/0 avertissement |
| Firebase et téléphone réels, crash disque, profil concurrent | NON VÉRIFIÉ |

### 2027-01-01 — Lot O : profil et progression
| Contrôle | Statut |
|---|---|
| Réinitialisation XP lors d'une modification du profil | Reproduite puis corrigée |
| Profil lié au compte, changement asynchrone et écran réel | VALIDÉ en tests synthétiques |
| Miroir Firestore non confirmé, URL non HTTPS | VALIDÉ en tests synthétiques |
| Suite Flutter | 73/73 VALIDÉS ; analyse sans erreur ni avertissement |
| Recette Firebase réelle, appareil et multi-appareils | NON VÉRIFIÉ |

### 2027-01-01 — Lot P : écritures collection confirmées
| Contrôle | Statut |
|---|---|
| Suppression locale avec échec backend | Reproduite puis corrigée |
| Double toggle, réponse tardive, page incomplète, confirmation exacte | VALIDÉ sur API mockée et Hive temporaire |
| Préservation cache XP / quiz en lecture seule | VALIDÉ en tests |
| Suite Flutter | 79/79 VALIDÉS ; 0 erreur/0 avertissement analyse |
| UX historique/XP réel, multi-appareils et appareil | NON VÉRIFIÉ |

### 2027-01-01 — Lot Q1 : actions média et récompenses
| Contrôle | Statut |
|---|---|
| Favori / Ma liste sans visionnage | Défauts reproduits puis corrigés ; 0 XP conditionnel au backend existant |
| À regarder idempotent, Déjà vu explicite, date et UID | VALIDÉ en tests synthétiques |
| Échec collection, historique partiel, reprise sans répétition du changement de statut | VALIDÉ en tests |
| Suite Flutter | 87/87 VALIDÉS ; analyse 0 erreur / 0 avertissement (217 infos) |
| Sécurité API historique et déduplication, recette physique | NON VÉRIFIÉ, lot Q2 |

### 2027-01-02 — Lot Q2 : confidentialité historique
| Contrôle | Statut |
|---|---|
| UID attendu sur les 4 méthodes ; lecture ancienne | Défauts reproduits puis corrigés |
| Compte changé, mauvaise identité, mutation non confirmée | VALIDÉ avec API et Auth simulées |
| Date exacte / période inconnue | VALIDÉ en tests d'état ; recette UI physique non vérifiée |
| Suite Flutter | 94/94 VALIDÉS ; analyse 0 erreur / 0 avertissement (215 infos) |
| Idempotence POST historique, atomicité serveur, appareil | NON VÉRIFIÉ ; prochain lot |

### 2027-01-02 — Lot Q3A : autorisation historique atomique
| Contrôle | Statut |
|---|---|
| Modification/suppression entre vérification et écriture | Défauts reproduits puis corrigés |
| UID, garde après commit, champs immuables | VALIDÉ synthétique |
| Auth/Firestore démo | 120/120 suite incluant nouveau test réel de concurrence ; 5/5 tests ciblés finaux |
| Flutter DELETE identité exacte | 94/94 suite ; analyse 0 erreur/avertissement |
| Idempotence création expérience, prod et Galaxy | NON VÉRIFIÉ |

### 2027-01-02 — Lot Q3B : création idempotente des expériences
| Contrôle | Statut |
|---|---|
| POST concurrent même clé, rejeu après suppression | Défauts reproduits puis corrigés sur Firestore démo |
| UID individuel, conflit contenu, ancienne API | VALIDÉ en tests d'intégration |
| Marqueur privé, cascade compte | VALIDÉ : 23/23 règles + tests Auth/Firestore démo |
| Suite backend / Flutter | 124/124 backend + 3/3 ciblés finaux ; 95/95 Flutter, 0 erreur/avertissement analyse |
| Rétention des marqueurs, reprise après redémarrage, Native et production | NON VÉRIFIÉ / décision propriétaire |

### 2027-01-02 — Lot R : recherche et découverte
| Contrôle | Statut |
|---|---|
| Requête tardive, effacement, panne réseau | Défauts reproduits puis corrigés |
| Suggestion périmée, changement de compte, tendances saisies | VALIDÉ widget |
| Catégorie route, normalisation série→tv, Unicode | VALIDÉ sur modèle et widget ; route réelle à recetter |
| Suite Flutter | 102/102 VALIDÉS ; analyse 215 infos, 0 erreur/avertissement |
| Catalogue réel, appareil et production | NON VÉRIFIÉ |

### 2027-01-02 — Lot S : fiche média résiliente
| Contrôle | Statut |
|---|---|
| Panne complémentaire et réponse périmée | Défauts reproduits puis corrigés |
| Affichage base immédiate et identité exacte | VALIDÉ en tests locaux |
| Région exacte, lien TMDb vérifié | VALIDÉ en tests synthétiques ; catalogue réel non vérifié |
| Suite Flutter | 107/107 VALIDÉS ; analyse 210 infos, 0 erreur/avertissement |
| Recette appareil, fournisseurs et région personnalisée | NON VÉRIFIÉ |

### 2027-01-02 — Lot T : catalogue fidèle et affiches
| Contrôle | Statut |
|---|---|
| TMDb série/genres, métadonnées AniList, résultat mixte, URLs | Défauts reproduits puis corrigés |
| Dates partielles, échec catalogue vs liste vide, identité | VALIDÉ par fixtures synthétiques |
| Suite Flutter | 113/113 VALIDÉS ; analyse 206 infos, 0 erreur/avertissement |
| Catalogue réel, fallback serveur, comics et appareil | NON VÉRIFIÉ |

### 2027-01-02 — Lot U1 : recherche backend et suggestions
| Contrôle | Statut |
|---|---|
| Échec fournisseur vs véritable liste vide, résultats partiels | Défauts reproduits puis corrigés |
| Suggestions AniList, catégorie, filtres avancés | VALIDÉ mock ; fournisseurs réels non testés |
| Suite backend / Flutter | 130/130 backend démo ; 114/114 Flutter ; 0 erreur/avertissement analyse |
| Fallback cache, CI, recette physique et production | NON VÉRIFIÉ / U2 |

### 2027-01-02 — Lot U2 : catalogue temporaire
| Contrôle | Statut |
|---|---|
| Repli cache borné, filtres/page non déformés, date réelle | Défauts reproduits puis corrigés |
| Étiquetage explicite du repli, classement non prétendu | VALIDÉ widget |
| Suite backend / Flutter | 134/134 backend démo ; 116/116 Flutter ; analyse 0 erreur/avertissement |
| Cache réel, fournisseurs, CI et appareil | NON VÉRIFIÉ |

### 2027-01-02 — Lot X : rapports techniques et consentement
| Contrôle | Statut |
|---|---|
| Défaut de consentement et rapport auto configuré | Reproduit / corrigé dans config et service |
| Opt-in nouveau, envoi manuel, révocation et état SDK | VALIDÉ en tests simulés |
| Android/iOS config native | 3 assertions statiques VALIDÉES |
| Suite Flutter | 121/121 VALIDÉS ; analyse 206 informations, 0 erreur/avertissement |
| Rapport réel, manifeste fusionné et appareil | NON VÉRIFIÉ |

### 2027-01-02 — Lot Y : progression UID et fiabilité
| Contrôle | Statut |
|---|---|
| UID attendu, actualisation tardive et réponse vide/malformée | Défauts reproduits puis corrigés |
| Compte changé, autre UID, progression préservée | VALIDÉ tests synthétiques |
| Suite backend / Flutter | 135/135 backend démo ; 126/126 Flutter ; analyse 0 erreur/avertissement |
| Catalogue quiz, CI, appareil et production | NON VÉRIFIÉ / lot suivant |

### 2027-01-02 — Lot Z : catalogue et résultat des quiz
| Contrôle | Statut |
|---|---|
| Collision ID/type et UID attendu des API | Défauts reproduits puis corrigés |
| Historique isolé, compte changé et soumission tardive | VALIDÉ tests synthétiques / widget |
| Liste blanche questions, correction après soumission, rejeu immuable | VALIDÉ tests backend |
| Suite backend / Flutter | 136/136 backend démo ; 130/130 Flutter ; analyse 0 erreur/avertissement |
| Seeds historiques, charge, CI, appareil et production | NON VÉRIFIÉ |

### 2027-01-02 — Lot AA : réactivité et progression
| Contrôle | Statut |
|---|---|
| XP malformés/autre UID | Reproduit/corrigé, validé |
| Chargement collection sans attendre progression, réponse tardive | VALIDÉ tests synthétiques |
| Suite Flutter | 132/132 ; analyse 0 erreur/avertissement |
| Charge réelle, CI, appareil et production | NON VÉRIFIÉ |

### 2027-01-02 — Lot AB : journaux d'authentification
| Contrôle | Statut |
|---|---|
| Adresse de réinitialisation dans logs | Défaut reproduit/corrigé |
| Exceptions SDK/Google, UID et chemin réseau | VALIDÉ marqueurs synthétiques |
| Suite Flutter | 135/135 ; analyse 0 erreur/avertissement |
| Journaux backend, SDK réel, CI et appareil | NON VÉRIFIÉ / lot suivant |

### 2027-01-02 — Lot AC : confidentialité des journaux backend
| Contrôle | Statut |
|---|---|
| Route, Request-ID, User-Agent et exception amont privée | Défauts reproduits/corrigés |
| HTTPX URL, Uvicorn access/error, exception 500 | VALIDÉ tests synthétiques/configuration |
| Suite backend | 140/140 Auth+Firestore démo ; lint fatal OK |
| Sentry, autres erreurs API, Docker réel, hébergement, CI | NON VÉRIFIÉ |

### 2027-01-02 — Lot AD : erreurs de catalogue et cache
| Contrôle | Statut |
|---|---|
| Cache en panne, mauvaise identité, faux 404 | Défauts reproduits/corrigés |
| Distinction 404/503, aucune exception brute, identité provider | VALIDÉ tests synthétiques |
| Suite backend | 145/145 démo ; lint fatal OK |
| Provider réel, YouTube détails/quota, proxies et Sentry | NON VÉRIFIÉ / lots suivants |

### 2027-01-02 — Lot AE : YouTube et cache
| Contrôle | Statut |
|---|---|
| Panne confondue avec vide, format détail et compteurs | Défauts reproduits/corrigés |
| Cache borné, absence de faux zéro, ID et indisponibilité | VALIDÉ tests synthétiques |
| Suite backend | 151/151 démo ; lint fatal OK |
| Quota réel, fournisseur, cache distribué, CI | NON VÉRIFIÉ |

### 2027-01-02 — Lot AF : télémétrie backend
| Contrôle | Statut |
|---|---|
| Fuite d'URL/extra/variables dans événement | Défaut reproduit/corrigé |
| Opt-in explicite, filter minimal, options SDK 3.1.0 | VALIDÉ sans transport réel |
| Suite backend | 154/154 démo ; lint fatal OK |
| Envoi réellement activé / hébergement / CI | NON VÉRIFIÉ, désactivé par défaut |

### 2027-01-02 — Lot AG : readiness et diagnostics
| Contrôle | Statut |
|---|---|
| Faux prêt Firestore/Redis, Redis inutile | Défauts reproduits/corrigés |
| Lecture sentinelle démo, cache probe, garde production, diagnostics dev | VALIDÉ synthétique + émulateur |
| Suite backend | 161/161 démo ; lint fatal OK |
| Base réelle, Redis réel/reconnexion, quota et production | NON VÉRIFIÉ |

### 2027-01-02 — Lot AH : quotas et confidentialité
| Contrôle | Statut |
|---|---|
| Fallback permanent, clé privée brute, garde production | Défauts reproduits/corrigés |
| Reprise Redis single-flight, fail-closed, pseudonyme, sondes | VALIDÉ tests synthétiques |
| Suite backend | 166/166 démo ; lint fatal OK |
| Redis réel/Lua distribué et charge | NON VÉRIFIÉ |

### 2027-01-02 — Lot AI : authentification et identité du quota
| Contrôle | Statut |
|---|---|
| Vérification redondante, token révoqué, erreur SDK | Défauts reproduits/corrigés |
| Preuve request-scoped liée au bearer, Firebase-only/admin | VALIDÉ tests synthétiques |
| Suite backend | 171/171 démo ; lint fatal OK |
| Charge réelle et admission avant auth, CI | NON VÉRIFIÉ |

### 2027-01-02 — Lot AJ : proxies legacy
| Contrôle | Statut |
|---|---|
| Chemins/params TMDb arbitraires et GraphQL non approuvé | Défauts reproduits/corrigés |
| Lecture catalogue bornée, hash query explicite, mutations refusées | VALIDÉ tests synthétiques |
| Suite backend | 175/175 démo ; lint fatal OK |
| Anciennes apps, quota provider et production | NON VÉRIFIÉ |

### 2027-01-02 — Lot AK : détails et vidéos à la demande
| Contrôle | Statut |
|---|---|
| Panne optionnelle, quatre recherches automatiques | Défauts reproduits/corrigés |
| Chargement par onglet, réponse tardive, URL et identité | VALIDÉ tests widget/synthétiques |
| Suite Flutter | 140/140 ; analyse 0 erreur/avertissement |
| Appareil, fournisseur, quota et CI | NON VÉRIFIÉ |

### 2027-01-02 — Lot AL : progression Quiz et objectifs
| Contrôle | Statut |
|---|---|
| XP fictifs objectifs et ancien score collection | Défauts reproduits/corrigés |
| Historique confirmé / état inconnu, max XP serveur | VALIDÉ tests synthétiques |
| Suite backend / Flutter | 175/175 démo ; 144/144 Flutter ; analyse 0 erreur/avertissement |
| Pagination et autres métriques, CI/appareil | NON VÉRIFIÉ / lots suivants |

### 2027-01-02 — Lot AM : pagination catalogue Quiz
| Contrôle | Statut |
|---|---|
| Lecture non bornée et historique absent transformé en zéro | Défaut reproduit/corrigé |
| Curseur, UID, limites, état partiel, score/XP inconnus | VALIDÉ tests + Firestore démo |
| Suite backend / Flutter | 177/177 démo ; 145/145 Flutter ; analyse 0 erreur/avertissement |
| Quota réel, ancienne app, CI et appareil | NON VÉRIFIÉ |

### 2027-01-02 — Lot AN1 : statistiques de collection sincères
| Contrôle | Statut |
|---|---|
| Durées estimées fictives, liste A voir et épisodes | Défauts reproduits/corrigés |
| Dates, métadonnées, genres et boutique conceptuelle | VALIDÉ tests locaux |
| Suite Flutter | 150/150 après lint ; analyse 0 erreur/avertissement |
| Mesure de lecture, badge serveur, appareil et CI | NON VÉRIFIÉ |

### 2027-01-02 — Lot AN2 : fiabilité des succès
| Contrôle | Statut |
|---|---|
| Règles serveur communes et pourcentages fictifs | Défauts reproduits/corrigés |
| 10 quiz parfaits, plafond XP, preuve manquante | VALIDÉ tests locaux |
| Suite backend / Flutter | 180/180 démo ; 152/152 Flutter ; analyse 0 erreur/avertissement |
| CI, appareil, production | NON VÉRIFIÉ |

### 2027-01-02 — Lot AN3 : détails média et accessibilité
| Contrôle | Statut |
|---|---|
| 320 dp, texte x2 clair et sombre, actions sémantiques | VALIDÉ widgets locaux |
| Erreur inconnue et lien externe invalide | VALIDÉ tests locaux |
| Suite Flutter / appareil / CI | 157/157 ; analyse zéro erreur/avertissement ; appareil et CI NON VÉRIFIÉS |

### 2027-01-02 — Lot AN4 : progression adaptative
| Contrôle | Statut |
|---|---|
| 320 dp, texte x2, cinq sections, clair/sombre | VALIDÉ widgets locaux |
| Épisodes et récompenses fictifs | Défauts corrigés |
| Suite Flutter | 161/161 ; analyse zéro erreur/avertissement |
| Appareil et CI | NON VÉRIFIÉ |

### 2027-01-02 — Lot AO : protection avant authentification
| Contrôle | Statut |
|---|---|
| Verifier token exécuté avant refus quota | Défaut reproduit/corrigé |
| Quota IP distinct, HMAC, fail closed, CORS | VALIDÉ local/simulation Redis |
| Suite backend | 183/183 Auth+Firestore démo |
| Redis réel, charge, NAT, proxy réel, CI | NON VÉRIFIÉ |

### 2027-01-02 — Lot AP : Premium avant activation
| Contrôle | Statut |
|---|---|
| Gate local fondé sur flag isPremium non vérifié | Défaut reproduit/corrigé |
| Prix et achat fictifs, statut, accessibilité | VALIDÉ tests locaux |
| Suite Flutter | 164/164 ; analyse zéro erreur/avertissement |
| Paiement, tarifs, entitlement serveur, release | BLOQUÉ — décisions et validation |

### 2027-01-02 — Lot AQ : profil privé et ergonomie
| Contrôle | Statut |
|---|---|
| Endpoint profil cross-account | Défaut reproduit/corrigé (404 avant lecture) |
| Choix locaux par défaut et conservation | VALIDÉ tests |
| Profil 320 dp texte x2 clair/sombre | VALIDÉ widgets |
| Suite backend / Flutter | 184/184 démo ; 168/168 Flutter ; analyse 0 erreur/avertissement |
| Publication profil, appareil, CI | NON VÉRIFIÉ / non activé |

### 2027-01-02 — Lot AR : historique et pagination réelle
| Contrôle | Statut |
|---|---|
| GET historique échouait (orderBy SDK incorrect) | Défaut reproduit/corrigé vrai Firestore démo |
| Curseur owner/contenu, limite, compatibilité et état partiel | VALIDÉ tests |
| Suite backend / Flutter | 185/185 démo ; 172/172 Flutter ; analyse 0 erreur/avertissement |
| Index Enterprise réel, charge, appareil, CI | NON VÉRIFIÉ, plan local seulement |

### 2027-01-02 — Lot AS : suppression concurrente
| Contrôle | Statut |
|---|---|
| Écriture après cascade / re-bootstrap direct | Défauts reproduits/corrigés démo |
| Verrou en transaction, six écrivains, retry | VALIDÉ tests Auth+Firestore isolés |
| Suite backend / règles | 189/189 démo ; 25/25 règles démo |
| Politique de purge 24h, TTL/coût et règles déployées | BLOQUÉ — approbation et validation |

### 2027-01-02 — Lot AT : réactivité backend
| Contrôle | Statut |
|---|---|
| SDK Firestore bloquant la boucle async | Défaut reproduit/corrigé |
| Réactivité synthétique et initialisation concurrente | VALIDÉ tests |
| Suite backend | 194/194 Auth+Firestore démo |
| Débit, latence et charge réelle | NON VÉRIFIÉ |

### 2027-01-02 — Lot AU : Quiz compact
| Contrôle | Statut |
|---|---|
| Débordements texte x2 et choix en attente | Défaut reproduit/corrigé |
| Parcours quiz/résultat clair et sombre 320×640 dp | VALIDÉ widgets |
| Flutter | 174/174 ; analyse zéro erreur/avertissement |
| Appareil, APK et CI | NON VÉRIFIÉ |

### 2027-01-02 — Lot AV : collection
| Contrôle | Statut |
|---|---|
| Durée inventée, genres fictifs, overflow catégories | Défauts reproduits/corrigés |
| Durée catalogue films renseignée, note inconnue et filtres | VALIDÉ widgets |
| Recherche, bascule cartes, écran compact dans deux thèmes | VALIDÉ widgets |
| Flutter | 177/177 ; analyse zéro erreur/avertissement |
| Appareil, APK, CI | NON VÉRIFIÉ |

### 2027-01-02 — Lot AW : synchro et cache visible
| Contrôle | Statut |
|---|---|
| Lectures concurrentes et erreur effacée | Défauts reproduits/corrigés |
| Pause, reprise, coalescence, backoff et limite explicite | VALIDÉ tests déterministes |
| Confirmation, conservation cache et bandeau | VALIDÉ tests Flutter |
| Suite Flutter | 182/182 ; analyse zéro erreur/avertissement |
| Collection >10 000, vraie charge/consommation, appareil et CI | NON VÉRIFIÉ / pagination progressive à prévoir |

### 2027-01-02 — Lot AX : état réseau
| Contrôle | Statut |
|---|---|
| Check initial absent, race et abonnement non annulé | Défauts reproduits/corrigés |
| Service, provider, bandeau 320dp/texte 2× | VALIDÉ Flutter |
| Flutter | 187/187 ; analyse zéro erreur/avertissement |
| Réseau réel, appareil et CI | NON VÉRIFIÉ |

### 2027-01-02 — Lot AY : statistiques backend
| Contrôle | Statut |
|---|---|
| Lecture non bornée, zéro fictif, 500 données historiques | Défauts reproduits/corrigés |
| Projection minimale et propriétaire, borne 2 000 explicite | VALIDÉ tests HTTP et vrai Firestore démo |
| Backend | 198/198 Auth+Firestore démo, CLI0 ; lint fatal0 |
| Grande collection, agrégation scalable, charge/coût réel | NON VÉRIFIÉ |
| Flutter/règles | 187/187 et 25/25 précédents, code inchangé |

### 2027-01-02 — Lot AZ : collection complète et identité
| Contrôle | Statut |
|---|---|
| Date absente, ID contradictoire, curseur supprimé, owner contradictoire | Défauts reproduits/corrigés sur Firestore démo |
| Ancienne ligne, curseur ASC, rejet conflit et suppression transactionnelle | VALIDÉ vrais tests démo |
| Backend | 203/203 ; CLI0 et lint fatal0 |
| Flutter/règles | 187/187 et 25/25 précédents, code inchangé |
| Synchronisation multi-appareils réelle et réconciliation des documents historiques | NON VÉRIFIÉ / approbation si besoin |

### 2027-01-02 — Lot BA : champs et alias
| Contrôle | Statut |
|---|---|
| Marqueurs progression injectables par appel interne, alias divergents, identité retry | Défauts reproduits/corrigés réel Firestore démo |
| Liste blanche stockage, identité, normalisation et refus avant écriture | VALIDÉ tests |
| Backend | 207/207 ; CLI0 et lint fatal0 |
| Flutter/règles | 187/187 et 25/25 précédents, code inchangé |
| Appareil, CI, données historiques/production | NON VÉRIFIÉ |

### 2027-01-02 — Lots BB/BC : validation catalogue
| Contrôle | Statut |
|---|---|
| Course À voir/streak/badge | Déjà protégée ; 1 test réel supplémentaire vert |
| ID non canonique, cache invalide, panne stockage, fallback | Défauts reproduits/corrigés |
| Cache réel TTL, identité, no external provider on storage failure | VALIDÉ tests démo/synthétiques |
| Backend | 218/218 ; CLI0 et lint fatal0 |
| Flutter/règles | 187/187 et 25/25 précédents, code inchangé |
| Fournisseurs réels, appareil/CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BD : confirmation Flutter
| Contrôle | Statut |
|---|---|
| Page incohérente / titre local ignoré / mutation type absent | Défauts reproduits/corrigés |
| Cache intact, cursor ID réel et recherche locale | VALIDÉ 30 tests ciblés |
| Flutter | 195/195 ; analyse zéro erreur/avertissement |
| Backend/règles | 218/218 et 25/25 précédents, code inchangé |
| Appareil/CI/APK | NON VÉRIFIÉ |

### 2027-01-02 — Lot BE : statut et date de visionnage
| Contrôle | Statut |
|---|---|
| État inconnu converti en visionné, durée et édition faussement confirmées | Défauts reproduits/corrigés |
| Cache/export/filtre/activité/édition et vraie confirmation de changement | VALIDÉ tests Flutter |
| Choix et feuille actions 320dp texte x2 | VALIDÉ widgets |
| Flutter | 204/204 ; analyse zéro erreur/avertissement |
| Backend/règles | 218/218 et 25/25 précédents, code inchangé |
| Appareil/CI/APK, migration réelle | NON VÉRIFIÉ / non exécutée |

### 2027-01-02 — Lot BF : intégrité du cache local
| Contrôle | Statut |
|---|---|
| Mutation avant snapshot écrasait cache, stale vide masqué | Défauts reproduits/corrigés |
| V3 owner/complet et conservation intégrale V2, partiel non persistant | VALIDÉ tests Hive synthétiques |
| Indication complet/incomplet/ancien, collection et progression | VALIDÉ widgets |
| Flutter | 213/213 ; analyse zéro erreur/avertissement |
| Backend/règles | 218/218 et 25/25 précédents, code inchangé |
| Recette physique/CI, corruption système, production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BG : tableau de bord
| Contrôle | Statut |
|---|---|
| Compteurs cumulés interprétés à tort, XP non confirmé, état partiel, overflow | Défauts reproduits/corrigés |
| Snapshot/partiel et progression serveur, durée catalogue réelle | VALIDÉ widgets |
| 320dp texte x2 clair/sombre, 390dp trois colonnes | VALIDÉ widgets |
| Flutter | 218/218 ; analyse zéro erreur/avertissement |
| Backend/règles | 218/218 et 25/25 précédents, code inchangé |
| Appareil, APK, CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BH : export privé
| Contrôle | Statut |
|---|---|
| Export partiel et partage sans confirmation | Défauts reproduits/corrigés |
| UID, annulation, confidentialité et snapshot stale | VALIDÉ widgets et JSON synthétiques |
| Flutter | 224/224 ; analyse zéro erreur/avertissement |
| Backend/règles | 218/218 et 25/25 précédents, code inchangé |
| Partage natif réel, appareil, APK, CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BI : préférences de notifications
| Contrôle | Statut |
|---|---|
| Préférences faussement actives et restore après dispose | Défauts reproduits/corrigés |
| Défaut OFF, choix enregistrés conservés, sauvegarde séquencée | VALIDÉ tests |
| Écran 320dp texte x2 | VALIDÉ widget |
| Flutter | 228/228 ; analyse zéro erreur/avertissement |
| Backend/règles | 218/218 et 25/25 précédents, code inchangé |
| Livraison push, appareil, APK, CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BJ : catalogue fiable
| Contrôle | Statut |
|---|---|
| Page corrompue 200 vide, contenu mal classé et fallback non signalé | Défauts reproduits/corrigés |
| Exclusions légitimes, pages mixtes et identité | VALIDÉ tests synthétiques |
| Backend | 225/225 ; CLI0 et lint fatal0 |
| Flutter/règles | 228/228 et 25/25 précédents, code inchangé |
| Affichage client de la nouvelle information partial | EN COURS |
| Fournisseurs réels, appareil, CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BK : UI catalogue partiel
| Contrôle | Statut |
|---|---|
| Vide partiel et suggestions éditoriales trompeuses | Défauts reproduits/corrigés |
| Titres valides préservés, statut partiel et rails honnêtes | VALIDÉ Flutter |
| Accueil compact 320dp texte x2 | VALIDÉ widget |
| Flutter | 233/233 ; analyse zéro erreur/avertissement |
| Backend/règles | 225/225 et 25/25 précédents, code inchangé |
| Fournisseurs, appareil, CI/APK/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BL : recette CI et Python 3.11
| Contrôle | Statut |
|---|---|
| Lint exact CI (8 constats) | Corrigé, flake8 exit0 sur Python 3.11 et 3.12 |
| Couverture CI emulator / npm lock | Workflow corrigé, actionlint exit0 local |
| Backend Python 3.11.18 | 225/225, Auth+Firestore démo, CLI0 |
| Règles Firestore exactes | 25/25 reproduites, CLI0 |
| Flutter | 233/233 précédent, code inchangé |
| CI réelle, Docker, APK, appareil, production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BM : réduction des alertes dépendances QA
| Contrôle | Statut |
|---|---|
| OSV sur Python96 et Pub203 | VALIDÉ scan, 0 correspondance sur périmètre |
| npm33 → 3 ; 1 critique et 11 élevées → 0 | VALIDÉ audit des deux locks |
| 3 modérées glob/minimatch QA | Risque résiduel documenté |
| Node24 / Java25 / Firebase CLI16 avec nouveau jar vérifié | VALIDÉ local |
| Règles/backend | 25/25 et 225/225, CLI0 |
| Flutter | 233/233 précédent, code inchangé |
| Dépendances natives, Docker, CI réelle, production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BN : graphe Python reproductible
| Contrôle | Statut |
|---|---|
| Lock 96 coordonnées, 2050 SHA256, aucun changement de versions | VALIDÉ install vierge Linux Python3.11.18 |
| pip check et dry-run 3.12.16 | VALIDÉ |
| Audit PyPI 96/96, 0 skip/alerte, gate sans exception | VALIDÉ rapport exact et 7 tests |
| Backend | 232/232 Auth+Firestore démo, CLI0 |
| CI lint + syntaxe | VALIDÉ localement |
| Flutter/règles | 233/233 et 25/25 précédents, code inchangé |
| Docker effectif, Windows/ARM, CI réelle, APK/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BO : destination réseau et docs sûres
| Contrôle | Statut |
|---|---|
| Origine mutable et suivi redirects | Défauts reproduits/corrigés avec faux transport |
| Release sans URL HTTPS explicite | Refus avant transport, VALIDÉ tests |
| Debug local et alias émulateur/physique | VALIDÉ résolution |
| Documentation et exemple de configuration | Réconciliés, pas de secrets |
| Flutter | 238/238 ; analyse zéro erreur/avertissement |
| Backend/règles | 232/232 et 25/25 précédents, logique inchangée |
| Domaine réel, APK, appareil, navigateur/CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BP : maîtrise de l'avatar
| Contrôle | Statut |
|---|---|
| Suppression photo impossible / ancienne photo conservée | Défauts reproduits/corrigés |
| Confirmation Auth, propriété et champ Firestore null | VALIDÉ tests synthétiques |
| URLs historiques non sûres non chargées | VALIDÉ validation client |
| Flutter | 243/243 ; analyse zéro erreur/avertissement |
| Backend/règles | 232/232 et 25/25 précédents, inchangés |
| Appareil, réseau image réel, APK, CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BQ : préférences de profil
| Contrôle | Statut |
|---|---|
| PATCH mal encodé ou vide, perte de préférences anciennes | Défauts reproduits/corrigés |
| Fusion transactionnelle et profil legacy malformé | VALIDÉ Firestore démo |
| Backend | 237/237, CLI0 ; lint0 |
| Flutter | 244/244, analyse zéro erreur/avertissement |
| Règles | 25/25 précédentes, inchangées |
| Appareil, application native, CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BR : confidentialité des journaux client
| Contrôle | Statut |
|---|---|
| UID, exception SDK et message serveur exposés | Défauts reproduits/corrigés |
| Profil, gamification et Dio | VALIDÉ avec journal/SDK/transport simulés |
| Routeur/init et adaptateurs legacy | Audit statique et non-régression |
| Flutter | 247/247 ; analyse zéro erreur/avertissement |
| Backend/règles | 237/237 et 25/25 précédents |
| Logs système appareil, APK, CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BS : permissions minimales
| Contrôle | Statut |
|---|---|
| Notification indisponible faussement autorisée, demande au démarrage | Défauts reproduits/corrigés |
| Aucun appel OS non consenti, réglages appelés une fois | VALIDÉ canal simulé |
| Déclaration Android inutile et gate CI | XML source et actionlint VALIDÉS |
| Flutter | 250/250 ; analyse zéro erreur/avertissement |
| Backend/règles | 237/237 et 25/25 précédents |
| Manifest fusionné APK, appareil, CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BT : frontière HTTP production
| Contrôle | Statut |
|---|---|
| Hôte implicite, CORS wildcard, readiness trompeuse | Défauts reproduits/corrigés |
| Hôtes DNS et origines HTTPS explicites, échec fermé | VALIDÉ tests synthétiques |
| Backend | 245/245 sur émulateurs démo, CLI0 ; lint0 |
| Couverture backend | Instructions 83,47 %, branches 72,28 % |
| Flutter/règles | 250/250 et 25/25 précédents, inchangés |
| Hôte officiel, proxy/Redis, Firebase réel, CI/APK/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BU : progression sans valeurs inventées
| Contrôle | Statut |
|---|---|
| Calcul de niveau itératif et lecture historique ambiguë | Défauts reproduits/corrigés |
| Seuils XP exacts/temps constant, 404/409 lecture | VALIDÉ tests synthétiques |
| Backend | 262/262 ; CLI0, lint0 |
| Flutter/règles | 250/250 et 25/25 précédents |
| Intégrité des écritures historiques, données réelles, CI/APK/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BV : écritures de progression protégées
| Contrôle | Statut |
|---|---|
| Compteurs/XP, dates de quota, préférences et badges malformés | Défauts reproduits/corrigés |
| Document et XP ledger inchangés en cas de 409 | VALIDÉ transactions Firestore démo |
| Anciennes dates ISO valides, calcul borné et idempotence | VALIDÉ tests démo |
| Backend | 286/286 ; CLI0, lint0 |
| Flutter/règles | 250/250 et 25/25 précédents |
| Reprise multi-transactions métier, CI/APK et production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BW : atomicité du quiz
| Contrôle | Statut |
|---|---|
| Quiz partiellement persisté après échec de streak | Défaut reproduit/corrigé |
| Quiz, XP, streak et résultat ensemble ; replay autre jour | VALIDÉ émulateur Firestore démo |
| Backend | 288/288 ; CLI0, lint0 |
| Flutter/règles | 250/250 et 25/25 précédents |
| Badges séparés, collection multi-transactions, CI/APK/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BX : statut honnête des badges
| Contrôle | Statut |
|---|---|
| Quiz persisté mais réponse ambiguë à cause des badges | Défaut reproduit/corrigé |
| Reconciliation/contestation 503 séparées du verrou suppression | VALIDÉ backend |
| Badge inconnu signalé, 320dp/2x | VALIDÉ widget Flutter |
| Backend | 290/290 ; CLI0, lint0 |
| Flutter | 250/250 ; CI analyse0, 198 infos historiques |
| Couverture Flutter | 60,43 % des lignes instrumentées (83 fichiers) |
| Règles | 25/25 précédentes |
| Collection multi-transactions, appareil, CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BY : confirmation et reprise de collection
| Contrôle | Statut |
|---|---|
| Écriture confirmée mais progression ambiguë, rewatch en attente perdu | Défauts reproduits/corrigés |
| POST/PUT idempotents, compteurs et ledger de récompense | VALIDÉ Firestore démo |
| Marqueur serveur en cache propriétaire, absence payload client | VALIDÉ Flutter |
| Backend | 294/294 ; CLI0, lint0, couverture instructions 83,97 % |
| Flutter | 251/251 ; analyse CI0, 198 infos historiques |
| Règles | 25/25 précédentes |
| Résultats réseau indéterminés, appareil, CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot BZ : liaison Firebase Admin
| Contrôle | Statut |
|---|---|
| Projet/certificat incohérents, émulateur production, base implicite | Défauts reproduits/corrigés |
| Refus avant vérification jeton et initialisation | VALIDÉ tests synthétiques |
| Backend | 304/304 ; CLI0, lint0 |
| Flutter/règles | 251/251 et 25/25 précédents |
| Projet/base canonique propriétaire, règles réelles, appareil/CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot CA : création canonique du profil
| Contrôle | Statut |
|---|---|
| Profil squelette et champs privilégiés à la création | Défauts reproduits/corrigés |
| Profil neuf / première activité / première récompense / concurrence | VALIDÉ Firestore démo |
| Profil existant et verrou suppression conservés | VALIDÉ |
| Backend | 310/310 ; CLI0, lint0 |
| Flutter/règles | 251/251 et 25/25 précédentes |
| Concurrence bootstrap SDK Flutter, CI/APK/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot CB : bootstrap Flutter concurrent
| Contrôle | Statut |
|---|---|
| Course backend/client et set merge profil | Défauts reproduits/corrigés |
| Transaction SDK retry absent→existant, champs limités | VALIDÉ transport Pigeon simulé |
| Flutter | 253/253, analyse CI0, 198 infos historiques |
| Backend/règles | 310/310 et 25/25 précédents |
| Appareil, concurrence réelle multi-clients, CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot CC : activité foreground
| Contrôle | Statut |
|---|---|
| Échec traité comme activité définitive, reprise non raccordée | Défaut reproduit/corrigé |
| Backoff, propriétaire, arrière-plan et réponses tardives | VALIDÉ Flutter |
| Flutter | 257/257, analyse CI0, 198 infos historiques |
| Backend/règles | 310/310 et 25/25 précédentes |
| Frontière du jour, appareil, CI et production | PARTIELLEMENT VALIDÉ / NON VÉRIFIÉ |

### 2027-01-02 — Lot CD : frontière du jour et statut badges/streak
| Contrôle | Statut |
|---|---|
| Repos masquant minuit local, réponse après streak et badges, alias | Défauts reproduits/corrigés |
| Horloge IANA serveur, transition locale et backoff | VALIDÉ émulateur/synthétique |
| Backend | 311/311 ; CLI0, lint0 |
| Flutter | 258/258 ; analyse CI0, 198 infos historiques |
| Règles | 25/25 précédentes |
| Appareil, jour local réel, CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot CE : accès et récupération premium
| Contrôle | Statut |
|---|---|
| Débordement Login 320dp 2x, Apple non fonctionnel visible | Défauts reproduits/corrigés |
| Google loading, affichage clavier, acceptation récupération conditionnelle | VALIDÉ widget/synthétique |
| Flutter | 264/264 ; analyse CI0, 199 infos, zéro erreur/avertissement |
| Backend/règles | 311/311 et 25/25 précédents |
| Fournisseurs réels, appareil, CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot CF : identité et splash
| Contrôle | Statut |
|---|---|
| Logo opaque recoloré, mouvement réduit ignoré | Défauts reproduits/corrigés |
| Logo original réellement rendu, login et splash | VALIDÉ widgets et raster QA |
| Flutter | 267/267 ; ciblé final 3/3, analyse CI0, 201 infos |
| Backend/règles | 311/311 et 25/25 précédents |
| Appareil, démarrage physique et CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot CG : accueil utilisateur accessible
| Contrôle | Statut |
|---|---|
| Onboarding compact débordant et état de session obsolète | Défauts reproduits/corrigés |
| Trois étapes 320dp/2x, préférence et navigation | VALIDÉ widgets |
| Flutter | 269/269 ; ciblé final 4/4, analyse CI0, 202 infos |
| Backend/règles | 311/311 et 25/25 précédents |
| Persistance sur OS réel, lecteur écran, CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot CH : messages d’authentification
| Contrôle | Statut |
|---|---|
| Messages de connexion discriminants et diagnostics exposés | Défaut reproduit/corrigé |
| Erreurs génériques FR et non-énumération côté UI/log | VALIDÉ SDK simulé |
| Flutter | 270/270 ; ciblé final 15/15, analyse CI0, 202 infos historiques |
| Backend/règles | 311/311 et 25/25 précédents |
| Firebase protection réelle, appareil, CI/production | NON VÉRIFIÉ |

### 2027-01-02 — Lot CI : parcours de visionnage premium
| Contrôle | Statut |
|---|---|
| Débordement note et altération de métadonnées par édition | 3 défauts reproduits/corrigés |
| Accessible 300/320dp, texte 2x, clair/sombre, clavier et annulation | 7/7 widgets VALIDÉ |
| Flutter | 277/277 ; analyse CI0, 196 infos, zéro erreur/avertissement |
| Backend/règles | Identiques au parent vérifié : 311/311 et 25/25 |
| Galaxy S9+, signature APK, Firebase réel, production | NON VÉRIFIÉ |

### 2027-01-02 — Lot CJ : Quiz Studio premium
| Contrôle | Statut |
|---|---|
| Débordement compact et cast de métadonnées non valides | 2 défauts reproduits/corrigés |
| Filtres accessibles, navigation valide, XP non confirmé | 4/4 widgets VALIDÉ |
| Flutter | 281/281 ; analyse CI0, 192 infos, zéro erreur/avertissement |
| Backend/règles | 311/311 et 25/25 précédents, code identique |
| Appareil, signature APK, GitHub Actions, production | NON VÉRIFIÉ |

### 2027-01-02 — Lot CK : persistance des préférences de confidentialité
| Contrôle | Statut |
|---|---|
| Écriture refusée et ordre des changements | 2 défauts reproduits/corrigés |
| État confirmé, restauration, retry, disposal et feedback | 6 nouveaux tests réussis, 13/13 ciblés avec crash existants |
| Flutter | 287/287 régression ; analyse CI0 après style, 193 infos, zéro erreur/avertissement |
| Backend/règles | 311/311 et 25/25 précédents, code inchangé |
| Persistance Android réelle, signature APK, CI et production | NON VÉRIFIÉ |

### 2027-01-02 — Lot CL : apparence et langue fiables
| Contrôle | Statut |
|---|---|
| Échec écriture et ordre des changements thème/langue | 3 défauts reproduits/corrigés |
| Restauration, code valide, disposal, reset global | 5 nouveaux tests, 15/15 ciblés avec préférences existantes |
| Flutter | 292/292 régression, analyse CI0 192 infos, zéro erreur/avertissement |
| Backend/règles | 311/311 et 25/25 précédents, code inchangé |
| Persistance Android réelle, APK, GitHub Actions, production | NON VÉRIFIÉ |

### 2027-01-02 — Lot CM : contrat API des actions de compte
| Contrôle | Statut |
|---|---|
| Quatre schémas JSON de succès absents | Reproduit, corrigé |
| Identité nullable sans session, message et confirmation suppression | 27/27 ciblés |
| Backend Auth+Firestore démo | 314/314, CLI0, flake8 ciblé0 |
| Contrat OpenAPI | 6/68 opérations JSON 2xx typées ; 62 à poursuivre |
| Flutter et règles | Identiques au parent validé : 292/292 et 25/25 |
| APK, CI distante, Firebase réel, Kotlin et production | NON VÉRIFIÉ |

### 2027-01-02 — Lot CN : signature réelle CI fermée par défaut
| Contrôle | Statut |
|---|---|
| Déclenchement automatique secrets réels PR/push | Défaut confirmé et corrigé ; aucune exposition constatée |
| Signature réelle uniquement main + workflow_dispatch + opt-in explicite | Test statique 1/1 |
| Syntaxe workflow / lint test | actionlint0, flake8 ciblé0 |
| Tests applicatifs | Identiques au parent CM : 314 backend, 292 Flutter, 25 règles |
| CI distante du candidat, APK réel et production | NON VÉRIFIÉ |

### 2027-01-02 — Lot CO : crash de démarrage natif Crashlytics/R8
| Contrôle | Statut |
|---|---|
| CI CN 53322865909 | ÉCHEC : smoke R8 API 29 et 34 ; autres jobs réussis, signature réelle ignorée |
| Cause racine | PROUVÉE par logcat : FirebaseInitProvider, Crashlytics build ID missing |
| Plugin Gradle officiel 3.0.8, génération identité, uploads mapping/symboles désactivés | Correctif candidat, 2/2 tests statiques (1 rouge initial), lint ciblé OK |
| Consentement et minification release | Inchangés |
| Compilation Gradle et démarrage R8 du nouveau SHA | À VÉRIFIER sur CI ; aucune fusion avant réussite |

### 2027-01-02 — Fusion #34 dans main et QA appareil post-merge
| Contrôle | Statut |
|---|---|
| PR #34 (parité Kotlin, 237 commits) | FUSIONNÉE le 2027-01-02 17:41:55Z, merge `7394c85` |
| PR #32 (hardening lots 1–4) et #24 (lot C) | Marquées merged à 17:41:57Z — contenus ancêtres de #34 |
| CI post-merge `main` (`7394c85`) | 10/10 SUCCESS, dont smoke R8 API 29/34 → lot CO validé sur CI réelle |
| PR ouvertes restantes | #29, #27 (docs drafts), #19, #18 (P0 drafts — clôture à décider) |
| QA S9+ : APK debug `2e48578` installée + lancée | CONFIRMÉ — backend local pile modernisée, tous endpoints 200, navigation réelle (fiche film), Progression « Année 2027 », score 16/100 |
| Disque hôte | C: plein pendant le build → caches Gradle régénérables nettoyés (8.11.1 + build-cache-1), 6,6 Go libérés |
| APK signé réel, production Firebase, iOS | NON VÉRIFIÉ |
