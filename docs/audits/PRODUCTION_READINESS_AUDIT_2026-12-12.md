# Collect Story — Audit de préparation à la production

- **Date de dernière actualisation :** 13 décembre 2026, 00 h 40 (UTC−5, Haïti)
- **Audit initial :** 12 décembre 2026 (UTC)
- **Dernière branche examinée en complément :** `fix/lot-c-docker-android-20261212`, PR #24, SHA `6e74110820dae437562f3795de3cf92c7802a7ff`
- **Addendum détaillé du 13 décembre :** [PRODUCTION_READINESS_ADDENDUM_2026-12-13.md](PRODUCTION_READINESS_ADDENDUM_2026-12-13.md) — run #181/#186, pip-audit, dépendances Flutter, données legacy, quiz, comics, offline et bêta Play.
- **Dépôt :** https://github.com/wenslyferdinand-Mudoo/Collect-Story
- **Branche de référence auditée :** `main`
- **Nature :** audit documentaire et statique du dépôt, des PR et des exécutions GitHub Actions accessibles à la date de référence.
- **Décision :** **NO-GO pour une mise en production publique** tant que les bloqueurs P0/P1 ci-dessous ne sont pas levés et démontrés.

> Ce rapport constitue un état de référence daté, pas une certification. Il ne prouve ni la configuration réelle du projet Firebase de production, ni le déploiement effectif des règles, ni le comportement d'une application exécutée sur appareils réels. Toute conclusion non couverte par une preuve directe reste « NON VÉRIFIÉE ».

## 1. Synthèse exécutive

L'application a réalisé des progrès notables en architecture, sécurisation Firestore, authentification, gestion de compte et gamification côté serveur. Les PR #22 et #23 ont intégré des travaux importants. Cependant, la chaîne de release n'est pas stable, la validation opérationnelle de la sécurité Firestore n'est pas achevée et plusieurs contrôles d'exploitation, de confidentialité et de publication restent à démontrer.

### Estimation de préparation

**Estimation indicative : 56/100 — NO-GO.**

Cette note est une estimation heuristique, subjective et pondérée à partir des éléments consultés. Elle n'est ni une mesure objective, ni un résultat de test, ni une certification, ni un pourcentage de code achevé. Elle ne doit pas être interprétée comme une probabilité de réussite. La grille doit être réexaminée à chaque audit avec des preuves actualisées ; le score historique de 56/100 n'est pas reconduit comme mesure actuelle.

| Domaine | Note indicative | Poids |
|---|---:|---:|
| Fonctionnalités | 73 % | 15 |
| Architecture | 80 % | 10 |
| Sécurité et confidentialité | 60 % | 20 |
| Tests et qualité | 60 % | 15 |
| CI/CD et release | 40 % | 15 |
| Infrastructure | 30 % | 10 |
| Conformité et exploitation | 40 % | 10 |
| Performance | 60 % | 5 |
| **Total pondéré** | **56/100** | **100** |

La note ne signifie pas que 56 % du code est terminé. Elle exprime une estimation de la préparation globale à la production. Les domaines Infrastructure, conformité et release sont particulièrement pénalisants.

## 2. GitHub : issues, PR et historique

Dépôt : https://github.com/wenslyferdinand-Mudoo/Collect-Story

Liens de référence :
- Issue #14 — sécurité Firestore : https://github.com/wenslyferdinand-Mudoo/Collect-Story/issues/14
- PR #22 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/22
- PR #23 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/23
- PR #24 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/24
- PR #25 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/pull/25

### État constaté à la date de référence

- **PR #22 : MERGED.** Travaux du lot A concernant notamment les proxys, l'authentification et la sécurité.
- **PR #23 : MERGED.** Travaux du lot B concernant notamment le compte, les collections et la gamification autoritaire.
- **PR #24 : OPEN.** Lot C, notamment Docker et release Android. Son exécution CI examinée est en échec.
- **PR #25 : OPEN.** Documentation/tableau de bord du projet.
- **PR #18 et #19 : DRAFT/OPEN selon les informations consultées.** Leur ancienneté et leur base doivent être réexaminées avant toute action ; ne pas les fusionner sans comparaison intégrale avec les changements déjà intégrés.
- **Issue #14 : OPEN.** La validation opérationnelle définitive de la sécurité Firestore n'est pas acquise.

Historique de gouvernance à conserver : la PR #15 a été fusionnée avant que l'issue #14 ne soit validée opérationnellement. La PR #16 a été fermée sans fusion. Cette observation historique ne constitue pas une autorisation de fusion pour les PR suivantes.

## 3. CI/CD et qualité

### Runs examinés

- Run #158 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/48973397787
  - Flutter Analyze + tests : PASS.
  - Firestore Emulator : PASS.
  - Suppression de compte Emulator : PASS.
  - Backend lint + pytest : PASS.
  - Secret scan : PASS.

- Run #176 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49013933550
  - ÉCHEC du job Android à l'étape de génération/audit du manifeste fusionné.
  - Les journaux examinés indiquent des réponses HTTP 429 de Maven Central lors du téléchargement de dépendances Kotlin/Gradle, après plusieurs tentatives.

- Run #179 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49044076301
  - Firestore Emulator : PASS.
  - Suppression de compte Emulator : PASS.
  - Backend lint + pytest : PASS.
  - Secret scan : PASS.
  - Docker + healthcheck : PASS.
  - Flutter Analyze + test : FAIL.
  - Android release : FAIL/étapes aval ignorées.
  - Cause Flutter observée : divergence entre pubspec.yaml et pubspec.lock ; le mode `flutter pub get --enforce-lockfile` refuse les changements de résolution demandés (neuf dépendances signalées dans les journaux consultés).

### Faiblesses identifiées dans le workflow de main

Fichier : https://github.com/wenslyferdinand-Mudoo/Collect-Story/blob/main/.github/workflows/ci.yml

- Version Flutter non épinglée précisément dans le workflow main examiné.
- Résolution des dépendances sans verrouillage strict dans le workflow main examiné.
- Certaines commandes d'analyse/formatage comportent `|| true`, ce qui neutralise leur caractère bloquant.
- Les contrôles Mypy/Flake8 doivent être rendus réellement bloquants et leurs résultats analysés.
- Absence de preuve d'une couverture minimale imposée.
- Absence de preuve d'un AAB de release signé et validé depuis main.

La branche de travail de la PR #24 épingle Flutter 3.50.3 et utilise `flutter pub get --enforce-lockfile`, mais le run #179 échoue précisément sur la cohérence du lockfile. Les deux jobs Flutter et Android s'arrêtent à la résolution des dépendances (code 65) ; l'analyse, les tests et les tâches Gradle de release sont ignorés. Le journal Pub annonce neuf changements de dépendances et deux paquets qui ne sont plus requis (`flutter_dotenv`, `win32_registry`).

Le 13 décembre, le workflow de la PR #24 a reçu un ajout ciblé de `pip-audit` et de l'upload de son rapport, commit `6e74110820dae437562f3795de3cf92c7802a7ff`. Aucun nouveau run n'est associé à ce SHA dans l'état vérifié ; aucun rapport de vulnérabilités n'est donc disponible. L'audit des vulnérabilités backend reste **NON VÉRIFIÉ**. Ne pas qualifier les versions épinglées de vulnérables sans rapport pip-audit.

**État CI/CD : FAIL pour la release complète.**

## 4. Sécurité Firestore

Fichiers examinés :
- https://github.com/wenslyferdinand-Mudoo/Collect-Story/blob/main/firebase.json
- https://github.com/wenslyferdinand-Mudoo/Collect-Story/blob/main/firestore.rules
- https://github.com/wenslyferdinand-Mudoo/Collect-Story/tree/main/tests

Constats du dépôt :
- `firebase.json` sélectionne `firestore.rules`.
- Aucun fichier `backend/firestore.rules` divergent n'a été trouvé dans l'arborescence examinée.
- Les règles consultées appliquent une restriction de lecture/écriture des profils par propriétaire et une allowlist de champs modifiables.
- Les données autoritaires de gamification (XP, niveaux, badges, streaks et données associées) sont protégées contre les écritures client dans les règles examinées.
- Les tests Emulator couvrent des scénarios de propriétaire/non-propriétaire et des tentatives de falsification de données sensibles.
- Le run #179 indique PASS pour le job Firestore Emulator.

Limites et preuves manquantes :
- Le projet Firebase réellement ciblé en production n'a pas été identifié de manière probante.
- La version des règles réellement déployée en production n'a pas été vérifiée.
- Les opérations Admin SDK et leurs permissions effectives en environnement de production n'ont pas été testées dans cet audit.
- La couverture exhaustive de tous les chemins racine et sous-collections doit être rapprochée de la matrice métier définitive.
- Un test Emulator réussi ne prouve pas le déploiement ni la sécurité de la configuration de production.

**Statut global Firestore : EN COURS / NON VALIDÉ OPÉRATIONNELLEMENT.** L'issue #14 doit rester prioritaire jusqu'à démonstration de tous les critères.

## 5. Audit fonctionnel et métier

### Fonctions bien engagées

- Authentification Firebase et authentification backend.
- Gestion de compte et suppression de compte côté serveur.
- Découverte de contenus avec TMDb et AniList.
- Bibliothèque personnelle, favoris, watchlist et suivi.
- Pagination backend.
- Gamification dont les récompenses sont calculées côté serveur.
- Protection contre certaines répétitions et falsifications de récompenses.

### Limites fonctionnelles constatées dans le code examiné

- La méthode `getNewReleases()` du repository de contenus renvoie actuellement `getPopular()` : les résultats ne sont donc pas garantis comme étant de véritables nouveautés.
- Le leaderboard renvoie actuellement une liste vide.
- La génération de quiz renvoie HTTP 501 ; les quiz doivent être préchargés pour être disponibles.
- Les recommandations IA et les fonctions sociales sont présentées comme des évolutions futures et ne doivent pas être comptées comme livrées dans le MVP.
- L'intégration dédiée à un fournisseur de comics n'a pas été démontrée.

Ces limites ne bloquent pas nécessairement un MVP si le périmètre publié est explicite, si les fonctions inachevées sont masquées ou présentées honnêtement et si les parcours essentiels sont validés.

## 6. Sécurité backend et confidentialité

Risques relevés dans les fichiers backend examinés :

1. **Révocation JWT en mémoire :** les révocations conservées dans un ensemble local peuvent être perdues au redémarrage et ne sont pas partagées entre plusieurs instances. Risque élevé.
2. **Rate limiting en mémoire :** ne garantit pas un contrôle cohérent en multi-instance ; Redis est configuré mais le limiteur examiné ne l'utilise pas. Risque élevé.
3. **En-tête X-Forwarded-For :** son utilisation sans chaîne de proxys de confiance stricte peut permettre une falsification de l'adresse IP utilisée par les contrôles. Risque élevé.
4. **Sentry :** le paramètre `send_default_pii=True` est présent dans le code examiné. Il faut minimiser les données personnelles, filtrer les événements et vérifier les données réellement transmises. Risque élevé.
5. **Journaux backend :** vérifier la présence d'adresses IP, User-Agent, tokens ou détails d'erreurs sensibles et définir rétention/accès. Risque moyen à élevé.
6. **Chiffrement des tokens AniList :** la clé de chiffrement peut être dérivée du secret JWT lorsqu'aucune clé dédiée n'est fournie. Une clé indépendante, persistante et rotative est préférable. Risque moyen.

Ces constats proviennent de l'inspection du code, pas d'un pentest dynamique. Ils doivent être confirmés et corrigés par des tests ciblés.

## 7. Release mobile et infrastructure

### Android

- Le fichier Gradle examiné sur main utilise une configuration de signature debug pour la variante release.
- La PR #24 propose une configuration de release et des contrôles du manifeste, mais n'est pas fusionnée et le run #179 échoue.
- Aucun AAB signé, vérifié et prêt à téléverser sur Google Play n'a été démontré.
- Les permissions du manifeste doivent être revues pour ne conserver que celles justifiées par les fonctions réellement livrées.

**Statut Android : NON VALIDÉ POUR PUBLICATION.**

### iOS

La présence de fichiers iOS ne prouve pas qu'une archive IPA est compilée et signée. Aucun résultat de build/release iOS, certificat, profil de provisioning ou test sur appareil physique n'a été démontré.

**Statut iOS : NON VÉRIFIÉ.**

### Backend et exploitation

Docker et un healthcheck sont présents ; le run #179 valide le job Docker. Cela ne démontre pas un déploiement de production.

À vérifier : hébergeur réel, configuration et secrets de production, TLS, Redis partagé, sauvegardes, restauration, supervision, alertes, capacité, redémarrage, migrations, disponibilité des fournisseurs externes et procédure de rollback.

**Statut infrastructure : PARTIEL / NON VÉRIFIÉ EN PRODUCTION.**

## 8. Conformité et préparation commerciale

Les éléments suivants n'ont pas été démontrés dans les documents examinés :
- Politique de confidentialité publique et à jour.
- Conditions d'utilisation.
- Inventaire des données collectées et finalités.
- Durées de conservation et procédure de suppression.
- Déclarations Google Play Data safety.
- Déclarations Apple App Privacy.
- Coordonnées de support et procédure de traitement des demandes.
- Vérification des licences, attributions et conditions d'utilisation des données et images des fournisseurs externes.

La présence d'une fonction de suppression de compte est positive mais ne suffit pas à démontrer la conformité complète.

**Statut : NON VÉRIFIÉ / À COMPLÉTER AVANT PUBLICATION.**

## 9. Plan prioritaire pour atteindre 100 %

L'ordre ci-dessous est volontaire. Ne pas lancer de refonte fonctionnelle ou de nouveaux travaux P0 non autorisés avant la résolution des blocages prioritaires.

### PHASE 1 — Sécurité Firestore (#14) — P0

1. Identifier le projet Firebase et les environnements réellement utilisés, sans exposer de secrets.
2. Vérifier la configuration qui sélectionne les règles et le mécanisme de déploiement.
3. Établir la matrice exhaustive des collections racine et sous-collections.
4. Vérifier l'allowlist des champs de profil.
5. Interdire côté client les écritures sur XP, niveau, badges, streak, Premium et autres données autoritaires.
6. Vérifier l'isolation inter-utilisateurs et les chemins non couverts.
7. Tester les écritures Admin SDK et les permissions du backend.
8. Exécuter Firebase Emulator et Rules Unit Testing sur l'ensemble des cas autorisés/refusés.
9. Comparer le hash/contenu des règles validées avec la version déployée, par preuve provenant du bon projet.
10. Documenter les preuves et faire valider l'issue #14.

**Critère de sortie :** tous les chemins sont couverts, les tests requis passent, les écritures sensibles sont serveur uniquement et la version déployée est vérifiée. Ne pas déclarer #14 validée sur la seule base d'un test CI.

### PHASE 2 — Stabilisation Flutter et CI — P0

1. Récupérer le diff exact de `pubspec.yaml` et `pubspec.lock` sur la branche de travail.
2. Résoudre volontairement les neuf dépendances signalées par le run #179.
3. Vérifier que le lockfile est cohérent avec le manifeste et la version Flutter ciblée.
4. Épingler une version Flutter exacte dans tous les jobs.
5. Utiliser `flutter pub get --enforce-lockfile` partout où le projet résout les dépendances.
6. Supprimer les `|| true` qui neutralisent formatage, lint ou analyse.
7. Rendre les contrôles Mypy/Flake8 réellement bloquants et corriger les erreurs pertinentes.
8. Retester analyse, tests, Android release et tous les jobs CI.
9. Ne pas considérer une erreur transitoire Maven Central comme corrigée sans run réussi ; ajouter une stratégie de retry/cache raisonnable si elle est justifiée.

**Critère de sortie :** workflow complet vert, reproductible et exécuté sur le commit candidat.

### PHASE 3 — Sécurité backend — P1

1. Déplacer les révocations de tokens vers un stockage partagé et persistant.
2. Mettre en place un rate limiter distribué (Redis ou solution équivalente).
3. Configurer explicitement les proxys de confiance et rejeter les valeurs client non fiables.
4. Désactiver la collecte PII par défaut dans Sentry, puis définir des filtres et tests de non-divulgation.
5. Réviser les logs, leur rétention et les contrôles d'accès.
6. Séparer la clé de chiffrement AniList du secret JWT et documenter sa rotation.
7. Vérifier les permissions minimales des comptes de service et les secrets de déploiement.

**Critère de sortie :** tests ciblés réussis, configuration de production documentée et absence de fuite de données sensibles dans les événements/logs contrôlés.

### PHASE 4 — Qualité fonctionnelle MVP — P1

1. Corriger la sémantique de `getNewReleases()`.
2. Définir si le leaderboard fait partie du MVP ; l'implémenter et le tester ou le retirer de l'interface publiée.
3. Définir le périmètre des quiz ; ne pas exposer une génération qui renvoie HTTP 501.
4. Tester les parcours critiques : inscription, connexion, déconnexion, récupération, ajout/édition/suppression d'élément, synchronisation, suppression de compte.
5. Tester la synchronisation multi-appareils, les erreurs réseau, les reprises et les conflits.
6. Tester les fournisseurs externes, quotas, erreurs, timeouts et mécanismes de repli.
7. Ajouter des tests Flutter d'intégration et des tests de non-régression sur les parcours prioritaires.

**Critère de sortie :** tous les parcours MVP sont utilisables et les fonctionnalités inachevées sont exclues ou clairement signalées.

### PHASE 5 — Release, infrastructure et exploitation — P1

1. Produire un AAB Android signé avec une clé de release correctement protégée.
2. Vérifier le manifeste fusionné et supprimer les permissions non justifiées.
3. Installer et tester le build release sur des appareils physiques représentatifs.
4. Si iOS est dans le périmètre de lancement, produire et tester une archive signée.
5. Vérifier les variables et secrets de production sans les exposer.
6. Configurer monitoring, alertes, logs filtrés et suivi des erreurs.
7. Démontrer sauvegarde et restauration des données.
8. Tester les migrations, la montée en charge et les défaillances de dépendances externes.
9. Documenter rollback, réponse aux incidents et procédure de support.

**Critère de sortie :** artefacts de release reproductibles, environnement opérationnel contrôlé, restauration et rollback démontrés.

### PHASE 6 — Conformité, recette et publication — P1

1. Publier la politique de confidentialité et les conditions d'utilisation.
2. Compléter les déclarations de confidentialité des stores.
3. Documenter les fournisseurs, licences, attributions et usages des données.
4. Exécuter une recette fonctionnelle sur le périmètre MVP.
5. Réaliser une bêta fermée et traiter les incidents bloquants.
6. Vérifier les métriques de stabilité et les alertes.
7. Déployer progressivement, avec possibilité de rollback.

**Critère de sortie :** exigences légales et stores satisfaites, recette approuvée et plan de surveillance opérationnel.

## 10. Conditions GO / NO-GO

La mise en production publique reste **NO-GO** tant que l'un des éléments critiques suivants est absent :
- Validation opérationnelle de l'issue #14.
- Tests Firestore et backend critiques réussis.
- CI complète verte sur le commit candidat.
- Build release Android signé et vérifié (et iOS si inclus dans le lancement).
- Gestion fiable des secrets, tokens, abus et données personnelles.
- Sauvegarde/restauration et procédure de rollback démontrées.
- Conformité et déclarations des stores prêtes.
- Recette des parcours MVP terminée.

Une note de 100 % ne doit pas être considérée comme l'objectif mathématique absolu : la production exige une maîtrise documentée des risques résiduels, une surveillance continue et une capacité de réponse aux incidents.

## 11. Registre des risques et prochaine action

| Priorité | Risque | État | Action |
|---|---|---|---|
| P0 | Règles Firestore non vérifiées en production | NON VÉRIFIÉ | Terminer #14 et prouver le déploiement |
| P0 | CI Flutter/Android en échec | FAIL | Réconcilier manifest/lockfile puis retester |
| P1 | Révocation JWT en mémoire | À CORRIGER | Stockage partagé persistant |
| P1 | Rate limiting local | À CORRIGER | Rate limiting distribué |
| P1 | PII Sentry | À CORRIGER | Minimisation et filtrage |
| P1 | Signature release Android | NON VALIDÉ | AAB signé et vérifié |
| P1 | Sauvegarde/restauration production | NON VÉRIFIÉ | Test de restauration |
| P1 | Confidentialité/stores | NON VÉRIFIÉ | Dossiers et déclarations |

**Prochaine action recommandée :** audit en lecture seule de l'environnement Firebase réellement ciblé, de la configuration de déploiement et des règles effectivement déployées. Ensuite, reprendre la stabilisation du lockfile/CI. Aucune modification du code, des règles, des secrets ou de la production n'est autorisée par ce rapport.

## 12. Règles de mise à jour de cet état de référence

À chaque nouvel audit, comparer le nouvel état à ce rapport et enregistrer :
- date, heure et fuseau ;
- branche et SHA examinés ;
- issues, PR, commits et fichiers modifiés ;
- runs CI, jobs, étapes, conclusions et liens ;
- tests réellement exécutés ;
- statut Firestore et preuve de déploiement ;
- commentaires, reviews et activité vérifiable de Google Labs Jules ;
- risques ouverts, décisions et prochaine action.

Employer exclusivement les statuts **CONFIRMÉ, VALIDÉ, EN COURS, BLOQUÉ, NON VÉRIFIÉ**. Une mention de Jules ne prouve pas le lancement d'une tâche ; exiger une confirmation explicite, un commit, une PR ou un résultat vérifiable.

---

**Conclusion actualisée au 13 décembre 2026 :** Collect Story reste en **NO-GO** pour une mise en production publique. Le chiffre historique de 56/100 est une estimation heuristique subjective et n'est pas une mesure objective de préparation. La PR #24 est toujours ouverte ; le lockfile n'a pas été régénéré, le run #179 est en échec, aucun APK release R8 n'est produit et le rapport pip-audit est en attente d'exécution. Aucune action de production ni migration de données n'a été effectuée. La priorité reste la validation opérationnelle de #14, puis la stabilisation CI/release et les essais physiques.