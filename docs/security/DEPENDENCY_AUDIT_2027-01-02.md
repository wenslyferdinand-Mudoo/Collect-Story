# Collect Story — audit des dépendances, 2 janvier 2027
Périmètre : candidat de recette isolé à partir de `005ddb2360838a0ab5f76fe05da9b9a7aba15ec3`. Aucun système de production ni service payant.

## Résultats et portée
| Graphe effectivement contrôlé | Source de signalement | Résultat |
|---|---|---|
| Backend : 96 coordonnées Python résolues, identiques sous 3.11.18 et 3.12.16 | OSV PyPI querybatch | 0 correspondance retournée sur ces versions |
| Flutter : 203 coordonnées hébergées du pubspec.lock (4 paquets SDK exclus) | OSV Pub querybatch | 0 correspondance retournée sur ces versions |
| npm racine initial : 691 coordonnées de recette, lockfile v3 | npm audit | 33 entrées : 1 critique, 11 élevées, 21 modérées |
| npm racine candidat : 661 coordonnées de recette | npm audit | 3 entrées modérées ; 0 critique et 0 élevée |

Les entrées npm sont des objets d'audit incluant des dépendances affectées indirectement ; elles ne sont pas 33 CVE uniques. Les réponses OSV constituent une observation datée du graphe, pas une preuve d'absence générale de vulnérabilités. Les couches natives Android, JDK/OS et Docker effectif ne sont pas couvertes par ces chiffres.

## Impact et décision
Les trois dépendances npm racine sont réservées à la recette Firestore. L'ancien graphe comportait notamment des alertes sur `tar` (dont [GHSA-23hp-3jrh-7fpw](https://github.com/advisories/GHSA-23hp-3jrh-7fpw)), `ws`, `basic-ftp` et le transport `@grpc/grpc-js`. Aucun scénario d'exploitation en production n'a été reproduit. Ne pas importer de fichiers non approuvés dans la recette.

Mise à niveau isolée et fixée : `firebase-tools 13.29.2 → 16.0.1`, `firebase 11.10.0 → 13.5.1` (déclaration antérieure ^11.0.0), `@firebase/rules-unit-testing → 6.0.0`. Graphes directement verrouillés ; aucune modification du SDK Flutter, du code Android, des règles ni des dépendances serveur Python.

Les trois entrées modérées restantes sont `firebase-tools`, `glob` 14.0.9/10.5.0 et `minimatch` 9.0.9 (propagation des alertes). Exemples : [GHSA-w4g8-mp59-hhc3](https://github.com/advisories/GHSA-w4g8-mp59-hhc3), [GHSA-ph72-6qx5-m2gq](https://github.com/advisories/GHSA-ph72-6qx5-m2gq), [GHSA-c859-jr93-m5j4](https://github.com/advisories/GHSA-c859-jr93-m5j4). La suggestion npm de rétrograder le CLI à 13.11.2 n'est pas une résolution validée. Écraser plusieurs versions majeures de glob hors des contraintes de leurs dépendants n'a pas été retenu sans recette des usages non couverts. Ces outils ne sont pas livrés dans l'application.

## Recette
- Node 24.24.0 (compatible exigences de `rules-unit-testing 6.0.0`).
- CLI 16.0.1 nécessite Java 25 (le premier essai Java 21 a échoué avant de démarrer). Installation Temurin 25.0.5.1+2 officielle, SHA256 éditeur `760f91b22c3efc9bd1b64ff950598231be82928cc807e30691a0e7a2995a62c0`, sans changement du JDK Android.
- Émulateur Firestore 1.23.0, archive officielle SHA256 déclarée par CLI `05fc86a1b77fd2c2cb145b54a23755a48fdd990699aff2916b8d560bff55867a`.
- npm ci --ignore-scripts --no-audit --no-fund : exit0, 661 paquets.
- npm audit --audit-level=high --json : exit0, **3 modérées révélées**, aucune élevée/critique. Audit sans niveau filtrant : exit1, correctement conservé comme preuve de risque résiduel.
- 25/25 règles exactes, aucun skip et CLI0 ; 225/225 backend Python 3.11.18, Auth+Firestore démo loopback, pytest0/CLI0, 126 avertissements. Actionlint 1.7.7 sur les deux workflows : exit0.
- Le workflow impose npm audit --audit-level=high avant la recette de règles. Node et Java de ces jobs sont adaptés ; Android et sa chaîne Gradle restent inchangés. Aucune CI distante déclenchée.

## Empreintes des preuves
- Lock npm initial `0ac8e3daa65bc9d2bfc26d378582f2ae153f46b68eaa7230564051258e7110df`
- Lock npm candidat `65b5f136ad21b8186f460e0c4695848311178daf6652b14429d3cbe594d3d123`
- Réponse OSV PyPI `a322d10785382c522a116847a1e91031dc1b8651dbf1f8d0ebc6208b25d198ff`
- Réponse OSV Pub `8a7844c9043a966b5d0fbeacf029813fe29bab21b586a1b566d739112b63bb27`
- npm audit initial `fe7a69e3abffadcaf5e65faf33459c26474fbd344ac95a44abf7d6a0b505c25e`
- npm audit candidat (high gate) `a5ff2a0d9dbf2b8f694f1839e74e038cafbcbf3de9c5debc83dcf83b3d6928ac`

## Restant
Réévaluer les modérées lors d'une nouvelle version amont, contrôler les dépendances natives et l'image Docker effective, conserver la séparation entre QA et production. Aucun audit de dépendances ne dispense de tests réels sur appareil ni de la validation opérationnelle de Firebase.

## Addendum — verrou Python et gate de couverture (lot BN)
- Le graphe 96 identique sous Python 3.11.18 et 3.12.16 a été converti en `backend/requirements-linux.lock` : 96 versions exactes, 2050 SHA256. Première résolution avec la mineure 3.11 seule ajoutait un paquet conditionnel pour un patch antérieur ; rejetée. Génération sur 3.11.18, coordonnées strictement égales au graphe audité, SHA256 `4750804adac6119e80e9655f1a7d3b4a9c65fb9fd34b9c287cf2d7dd7cf5f78f`. Installation vierge Linux x86_64 Python3.11.18 `pip install --require-hashes --only-binary=:all:` exit0, pip check sans conflit, inventaire 96 identique. Résolution/dry-run Python3.12.16 sur ce lock également exit0.
- pip-audit 2.10.1 isolé, service PyPI : première invocation 95 entrées (packaging absent), audit direct `--disable-pip --no-deps --require-hashes` 96/96, 0 résultat, 0 skip, exit0, sans exception PyJWT. JSON complet SHA256 `e5c891f961b29bf6daed31e1fef5b8490dd7baaa5fdf1d0ebd68e7979aa53903`. Gate de couverture refuse une coordonnée manquante, version divergente, doublon, skip, constat ou lock non validé. Sept tests synthétiques et vérification du rapport réel réussis. L'ancien ignore et le continue-on-error historique sont enlevés du job de sécurité : un futur signalement devra être traité, pas masqué.
- GitHub Actions manifest officiel confirme 3.11.18 Linux x64 ; CI verrouille cette version et utilise le lock. Image Docker officielle `python:3.11.18-slim` digest multiarchitecture confirmé `sha256:460ebf263e489b10d56154d7e3f4380623a3dbbb28c1c71d49a0a9766864801d` (amd64 `sha256:0601b079dbe4641570f9a6f8094aa12f927dca72f81bf7419fb32fd40184dbcb`). Le Dockerfile pince ce digest et installe les seules roues hashées, mais Docker n'est pas disponible ici et apt/OS restent à contrôler. Windows/ARM non validés, requirements.txt d'origine préservé.
- Test final Python3.11.18 à partir du lock, nouveau CLI16/Java25 et Auth+Firestore démo : 232/232, pytest0, CLI0, 126 avertissements ; lint CI avec vérificateur, actionlint : exit0. Firebase déployé, CI distante, Docker effectif et appareil : NON VÉRIFIÉS.
