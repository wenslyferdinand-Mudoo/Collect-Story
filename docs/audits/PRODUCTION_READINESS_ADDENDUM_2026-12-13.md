# Collect Story — Addendum d'audit du 13 décembre 2026

- Date : 13 décembre 2026, 00 h 40 (UTC−5, Haïti)
- Dépôt : https://github.com/wenslyferdinand-Mudoo/Collect-Story
- Branche PR #24 examinée : \`fix/lot-c-docker-android-20261212\`
- SHA examiné : \`d0a4695c6ce27690e199722e3aac7f14c22c4e6c\` pour le run #179 ; commit CI ajouté ensuite : \`6e74110820dae437562f3795de3cf92c7802a7ff\`
- Portée : audit statique GitHub et préparation bêta. Aucune action de production, aucune migration, aucun accès aux données de production.

## 1. CI PR #24 — état précis

Run #179 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49044076301 (SHA `d0a4695c6ce27690e199722e3aac7f14c22c4e6c`).

Run #181 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49072250067 (SHA PR `6e74110820dae437562f3795de3cf92c7802a7ff`).

Run #186 : https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49072623956 (SHA PR `7d1a2416bdb74ea41f3d97ecc38ad2df200819d1`, dernière exécution en cours au contrôle).

| Job | Conclusion réelle |
|---|---|
| Docker build + runtime healthcheck | SUCCESS |
| Firestore rules emulator tests | SUCCESS |
| Secret scan | SUCCESS |
| Flutter analyze + test | FAILURE |
| Android release build + merged manifest audit | FAILURE |
| Account deletion Auth + Firestore emulator integration | SUCCESS |
| Backend lint + pytest | FAILURE (pip-audit) |

Les jobs Flutter et Android échouent à \`flutter pub get --enforce-lockfile\`, code 65. Le journal indique que le lockfile ne satisfait pas le pubspec, annonce neuf changements de dépendances et mentionne \`flutter_dotenv\` et \`win32_registry\` comme paquets qui ne sont plus requis. Les étapes analyse, tests et Gradle release sont ignorées.

**APK R8 : NON PRODUIT.** Le build APK release a été sauté ; aucune taille ni aucun artefact APK n'est disponible dans ce run. Aucun manifeste fusionné release ni rapport de provenance des permissions n'a été produit.

### Permissions Android

Le manifeste source \`android/app/src/main/AndroidManifest.xml\` déclare :
- \`android.permission.INTERNET\`
- \`android.permission.ACCESS_NETWORK_STATE\`
- \`android.permission.ACCESS_WIFI_STATE\`
- \`android.permission.POST_NOTIFICATIONS\` (avec \`android:minSdkVersion="33"\`)

Ces quatre déclarations sont confirmées dans le manifeste source. Les manifestes des plugins peuvent ajouter d'autres permissions ; comme Gradle n'a pas été exécuté, la liste finale du manifeste fusionné et la provenance des permissions release restent **NON VÉRIFIÉES**.

Le workflow de la PR #24 prévoit maintenant un contrôle de provenance du manifeste, mais le run #179 n'a pas atteint cette étape de génération.

### État du run #186 au 13 décembre 2026, 00 h 39 (UTC−5)

| Job | Statut constaté |
|---|---|
| Android release build + merged manifest audit | FAILURE |
| Flutter analyze + test | FAILURE |
| Backend dependency security audit (pip-audit) | FAILURE |
| Backend lint + pytest | SUCCESS |
| Secret scan | SUCCESS |
| Firestore rules emulator tests | SUCCESS |
| Account deletion Auth + Firestore emulator integration | SUCCESS |
| Docker build + runtime healthcheck | SUCCESS |

Les jobs Android et Flutter échouent toujours à la résolution `flutter pub get --enforce-lockfile` (9 dépendances à réconcilier). Les étapes analyse/tests Flutter, génération du manifeste fusionné, R8, APK et AAB sont ignorées. Le job backend lint + pytest a pu s'exécuter après séparation de pip-audit : **37 tests PASS, 3 SKIPPED, 57 warnings** ; les étapes Flake8 et Mypy sont SUCCESS, mais leurs commandes contiennent encore `|| true`, donc elles ne constituent pas des garde-fous bloquants fiables. Les jobs Docker, Firestore Emulator, suppression de compte et Secret scan sont SUCCESS. Le run #186 est terminé avec la conclusion globale **FAILURE**.

Le workflow de la PR #24 ne contient toujours pas `workflow_dispatch`. Le workflow sur `main` ne déclare que `push` et `pull_request`. Aucun lockfile n'a été régénéré.

## 2. pip-audit backend

Le workflow de la PR #24 a reçu une étape \`pip-audit -r requirements.txt\` et un upload d'artefact \`pip-audit-report\` dans le commit \`6e74110820dae437562f3795de3cf92c7802a7ff\`.

Aucun nouveau run n'était associé à ce commit lors du contrôle. Par conséquent :
- exécution pip-audit : **PENDING / NON DÉMONTRÉE** ;
- rapport de vulnérabilités : **NON DISPONIBLE** ;
- versions vulnérables : **NON VÉRIFIÉES**.

Les versions épinglées dans \`backend/requirements.txt\` ne doivent pas être déclarées vulnérables sur la seule base de leur ancienneté. Le rapport réel pip-audit est requis.

## 3. Dépendances Flutter sans import direct repéré

Recherche statique des imports \`package:<nom>/\` dans le code indexé de la branche de base de PR #24 (SHA \`f796f74e3d87a605b76515ea78d1919e998a8b9f\`). Aucun import direct n'a été repéré pour les paquets suivants présents dans le pubspec de la PR #24 :

- \`hooks_riverpod\`
- \`flutter_hooks\`
- \`retrofit\`
- \`flutter_animate\`
- \`lottie\`
- \`confetti\`
- \`flutter_slidable\`
- \`pull_to_refresh_flutter3\`
- \`fl_chart\`
- \`syncfusion_flutter_charts\`
- \`freezed_annotation\`
- \`json_annotation\`
- \`uuid\`
- \`package_info_plus\`
- \`animations\`

\`hive\` n'a pas d'import direct repéré, mais \`hive_flutter\` est utilisé par l'initialisation et le cache de collection. Vérifier la frontière directe/transitive avant toute suppression.

La PR #24 retire aussi \`device_info_plus\` et \`firebase_analytics\` du pubspec et du lockfile ; aucune importation correspondante n'a été repérée dans la recherche effectuée.

**Limite :** cette liste est un résultat de recherche statique, pas une autorisation de suppression. Les usages via configuration native, plugins, exports, réflexion et scripts doivent être contrôlés avec \`flutter pub deps\`, analyse, builds Android/iOS et tests.

### Dépendances de génération et d'outillage

Ne pas mélanger les dépendances d'exécution et les outils de développement :
- Génération/build : \`build_runner\`, \`freezed\`, \`json_serializable\`, \`retrofit_generator\`, \`injectable_generator\`, \`hive_generator\`.
- Injection : \`injectable\` et \`get_it\` ont des usages repérés, notamment \`@LazySingleton\` et \`@InjectableInit\`.
- Configuration d'assets : \`flutter_launcher_icons\` et \`flutter_native_splash\` ont des blocs de configuration dans pubspec.
- Tests : \`mockito\`.

Aucune annotation \`@freezed\` / \`@JsonSerializable\` ni partie \`.freezed.dart\` / \`.g.dart\` n'a été repérée dans la recherche. Confirmer l'absence de génération active avant d'envisager le retrait de ces générateurs. Aucune dépendance n'a été supprimée à la suite de cet audit.

## 4. Écarts fonctionnels et données

### Collection legacy racine

Le backend canonique utilise \`users/{uid}/collection/{itemId}\`. Le script \`backend/scripts/migrate_legacy_collections.py\` migre les documents \`collections/{id}\` vers le chemin canonique. Le mode par défaut est dry-run ; \`--apply\` écrit les destinations ; \`--delete-legacy\` ne supprime les sources qu'après vérification de la destination. Un test existe dans \`backend/test_legacy_collection_migration.py\`.

Le normaliseur ne copie pas les champs autoritaires \`xpEarned\`, \`quizScore\` et \`quizCompleted\`. Les documents sans propriétaire/identité contenu sont comptés en conflit ; les divergences avec une destination existante sont préservées pour réconciliation.

**NON VÉRIFIÉ :** nombre réel de documents legacy, orphelins, doublons, conflits et état de migration. Aucune lecture de production ni migration n'a été effectuée.

### Quizzes à alimenter

Les endpoints \`GET /available\` et \`GET /{quiz_id}\` lisent la collection Firestore racine \`quizzes\`. \`POST /generate\` renvoie HTTP 501 : la génération n'est pas implémentée. L'écran Flutter cherche un quiz préchargé correspondant au \`content_id\`.

Action : définir un format validé, préparer et alimenter des quiz vérifiés, associer contenu/type, tester les réponses et les récompenses côté serveur. Le nombre de quiz déjà présents n'a pas été vérifié.

### Comics non utilisables comme parcours complet

L'interface présente une catégorie Comics et le backend autorise \`comic\` comme type. Toutefois, \`backend/app/api/v1/endpoints/collections.py\` n'a pas de fournisseur comics : en dehors d'une entrée de cache catalogue déjà vérifiée, l'ajout est refusé en HTTP 422. Aucun parcours de découverte comics opérationnel n'a été démontré.

Recommandation MVP : masquer/désactiver la catégorie tant qu'un fournisseur et un parcours recherche/détails ne sont pas disponibles, ou livrer cette intégration avec tests.

### Ajout hors ligne

Le provider hydrate la collection depuis Hive et persiste un cache local de lecture. Mais \`addToCollection()\` appelle le backend ; en cas d'échec réseau, il recharge la collection puis propage l'erreur. Aucun outbox, file de mutations ni reprise différée n'a été repéré.

Conclusion : cache de lecture local confirmé ; ajout hors ligne non implémenté dans le chemin examiné. Ne pas annoncer une collection entièrement utilisable hors connexion.

## 5. Plan de bêta Google Play — test interne

Le test interne est distinct du test fermé. Google Play permet jusqu'à 100 testeurs internes et recommande de commencer par ce canal avant d'élargir à un test fermé. Documentation officielle : https://support.google.com/googleplay/android-developer/answer/9845334

### Préconditions techniques

1. Obtenir un run CI entièrement vert sur le commit candidat.
2. Produire un AAB release signé avec la vraie clé d'upload, pas une clé éphémère CI.
3. Vérifier package ID, versionCode/versionName, manifeste fusionné, R8, permissions et signature.
4. Installer l'artefact sur un téléphone physique avant Play Console.
5. Utiliser Firebase/backend de test ou staging pour éviter d'exposer des testeurs à des données de production.
6. Masquer les parcours non opérationnels : quiz non alimentés, comics indisponibles, ajout hors ligne absent.

### Documents et ressources à préparer

**Documents nécessaires pour une publication Play conforme et à préparer avant la diffusion :**

- **Politique de confidentialité publique** : page HTTPS active, accessible sans connexion ni restriction géographique, non fournie uniquement en PDF. Elle nomme le développeur ou l'application, détaille les données collectées/utilisées/partagées, SDK/fournisseurs, sécurité, conservation, suppression et contact. Ajouter le lien dans l'application et Play Console.
- **Formulaire Google Play Data safety** : déclarations exactes sur les données collectées et partagées par l'application et ses SDK (Firebase Auth/Firestore/Crashlytics, backend, fournisseurs externes), finalités, chiffrement, suppression, rétention et transferts. Faire correspondre les réponses à la politique et au comportement réel.
- **URL web de demande de suppression de compte et de données** : page publique permettant de demander la suppression, expliquant les étapes, vérification d'identité, données concernées, délai, rétention légale et contact. Renseigner le champ dédié dans Play Console. Le parcours de suppression dans l'application doit également être accessible et testé.
- **Contact support** : adresse et canal de retour d'expérience valides.
- **Consignes de test** : version, prérequis, parcours, limites connues, procédure de remontée et confidentialité.

**À préparer pour la suite :**
- Conditions d'utilisation et règles de contenu (recommandées pour cadrer les responsabilités et les catalogues tiers).
- Questionnaire de classification du contenu, public cible et déclarations demandées par Play Console.
- Inventaire des SDK/fournisseurs, licences, attributions et finalités.
- Notes de version, icône, captures et fiche Play.

Google précise que les applications actives uniquement sur le canal de test interne peuvent être exemptées de l'affichage Data safety pendant ce test. Ne pas considérer cela comme une exemption générale pour les versions diffusées plus largement. Les exigences de suppression de compte restent à traiter pour une application avec création de compte. Références :
- User Data policy : https://support.google.com/googleplay/android-developer/answer/10144311
- Account deletion requirements : https://support.google.com/googleplay/android-developer/answer/13327111

### Déroulement recommandé

- **A — qualification interne** : créer le canal Internal testing, ajouter une liste contrôlée d'adresses Google, définir le contact feedback et publier l'AAB qualifié.
- **B — smoke tests** : inscription/connexion, déconnexion, navigation, recherche, ajout/édition/suppression de collection, favoris/watchlist, erreurs réseau, permissions et suppression de compte.
- **C — multi-appareils** : versions Android, tailles d'écran, états réseau, reprise après fermeture et mise à jour depuis la version précédente.
- **D — triage** : chaque anomalie reçoit une sévérité, appareil, version, étapes de reproduction, logs et statut.
- **E — décision** : ne passer au test fermé qu'après validation des parcours essentiels, stabilité, suppression et déclarations.

**Compte développeur personnel créé après le 13 novembre 2023 :** le test interne seul ne suffit pas à obtenir l'accès production. Google exige un test fermé avec au moins 12 testeurs inscrits en continu pendant 14 jours, puis une demande d'accès production. Cette exigence dépend du type et de la date de création du compte. Source : https://support.google.com/googleplay/android-developer/answer/14151465

Aucune bêta n'a été créée ou publiée par cet audit. Aucun changement Play Console ou déploiement n'a été effectué.

## 6. Décision et actions

- PR #24 : **OPEN**, non fusionnée.
- Lockfile : non régénéré.
- Run #179 : **FAILURE** ; deux jobs échoués à la résolution Pub.
- APK release R8 : non produit ; taille inconnue.
- Manifeste fusionné et provenance finale des permissions : non vérifiés.
- pip-audit : étape ajoutée dans le workflow, mais rapport non exécuté/disponible.
- Migration legacy : non exécutée ; aucun accès aux données de production.
- Appareil physique : non testé.
- Fusion squash : non effectuée.

Le chiffre historique 56/100 de l'audit initial est une estimation heuristique subjective, non une mesure objective. Il ne doit pas être présenté comme pourcentage de complétude ou comme indicateur certifié. Le commit courant de la PR #24 est `7d1a2416bdb74ea41f3d97ecc38ad2df200819d1` ; le run #186 n'était pas terminé au moment de cet addendum.

**Conclusion : NO-GO pour fusionner PR #24.** Attendre la régénération contrôlée du lockfile, un CI entièrement vert, un artefact release signé qualifié, les tests sur téléphone et la revue finale de la PR.

## 7. Mise à jour opérationnelle PR #24 — run #194

Contrôle du 13 décembre 2026, après régénération contrôlée de `pubspec.lock`.

### Actions sur la branche de PR

- Workflow temporaire `.github/workflows/regenerate-pubspec-lock.yml` créé uniquement sur `fix/lot-c-docker-android-20261212`.
- Déclenchement push limité à cette branche et aux chemins du workflow temporaire et de `pubspec.yaml`.
- Permissions du workflow temporaire : `contents: write`.
- Flutter 3.50.3 installé ; `flutter pub get` exécuté sans `--enforce-lockfile`.
- Commit automatique réussi : `5af066f5b2d2f8af30ca45a204ba6900e170a83e`, message exact `chore: regenerate pubspec.lock`, seul fichier modifié `pubspec.lock` (21 insertions, 29 suppressions).
- Artefact de secours `regenerated-pubspec-lock` également publié : https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49074446466
- Commit vide poussé : `aecb6a2c3aa2ee7e16d2ec346a9bbeb7d6279e28`.
- Workflow temporaire supprimé ensuite : commit `d71813f7b94baecb10968b1d6270d23e06516212`.
- Aucun PR vers `main), aucune fusion, aucun déploiement.
- Dans le workflow CI normal de PR #24, le job `backend-security-audit` a `continue-on-error: true`. Le rapport reste archivé ; les versions backend n'ont pas été modifiées dans cette PR.

### Run normal #194

https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49074572929

SHA contrôlé : `d71813f7b94baecb10968b1d6270d23e06516212`.

| Job | État observé |
|---|---|
| Secret scan | SUCCESS |
| Backend dependency security audit (pip-audit) | FAILURE (rapport seulement, `continue-on-error: true`) |
| Account deletion Auth + Firestore emulator integration | SUCCESS |
| Android release build + merged manifest audit | FAILURE |
| Firestore rules emulator tests | SUCCESS |
| Backend lint + pytest | SUCCESS — 37 passed, 3 skipped, 57 warnings |
| Docker build + runtime healthcheck | IN_PROGRESS au dernier contrôle |
| Flutter analyze + test | SUCCESS — format/analyze et 10 tests passés |

Le rapport pip-audit continue d'indiquer 178 vulnérabilités connues dans 13 paquets ; artefact : https://github.com/wenslyferdinand-Mudoo/Collect-Story/actions/runs/49074572929/artifacts/16659039517

### Android / AGP 9

La résolution Pub est désormais SUCCESS. Le job Android atteint Gradle, mais la tâche `:app:processReleaseMainManifest` échoue pendant la configuration du plugin `package_info_plus 9.0.1` :

- `Failed to apply plugin 'org.jetbrains.kotlin.android'`.
- Message Gradle : le plugin Kotlin Android n'est plus requis depuis AGP 9.0.
- Second problème : `package_info_plus` ne déclare pas `compileSdk` dans son `build.gradle`.

La génération du manifeste fusionné release échoue donc avant création du fichier. Le rapport merger et le manifeste ne sont pas présents ; aucune provenance finale de permissions ne peut être fournie.

Les étapes suivantes sont SKIPPED :
- vérification que la signature refuse de signer sans credentials ;
- génération de la clé CI éphémère ;
- build APK release avec R8 ;
- vérification des secrets réels ;
- build APK/AAB signé ;
- upload APK/AAB.

**APK R8 : non produit ; taille inconnue. Résultat du refus de signature : NON TESTÉ (étape SKIPPED), pas un refus confirmé.**

Les avertissements Flutter indiquent aussi que Gradle 9.3.1 et AGP 9.1.1 approchent des versions qui ne seront plus supportées dans de futures versions Flutter. Le blocage immédiat démontré reste le plugin Kotlin appliqué par `package_info_plus 9.0.1` sous AGP 9.

### Décision

La régénération du lockfile est **VALIDÉE**. Le CI global n'est pas vert. Le build Android n'atteint ni la génération du manifeste, ni R8, ni la signature. La PR #24 reste ouverte et non fusionnée. Aucun changement Android correctif n'a été entrepris, conformément au périmètre autorisé.
