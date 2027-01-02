# Permissions Android — Collect Story

Ce manifeste est volontairement minimal. Les permissions doivent être justifiées par un flux applicatif actif et par le manifeste fusionné de la variante release.

## Permissions conservées

- INTERNET et ACCESS_NETWORK_STATE : réseau, Dio, Firebase et connectivity_plus.
- ACCESS_NETWORK_STATE : permet à ConnectivityService, via connectivity_plus, de lire l'état de la connectivité. CHANGE_NETWORK_STATE n'est pas nécessaire à cette lecture et a été retirée.
- Aucun accès à la bibliothèque d'images n'est actuellement démontré : image_picker et file_picker sont absents de pubspec.lock et aucun appel applicatif de sélection d'image n'a été identifié. READ_MEDIA_IMAGES est retirée ; toute future fonction d'import devra utiliser le sélecteur système (Photo Picker / Storage Access Framework) plutôt qu'un accès global.
- Aucun appel de vibration ni fonctionnalité de maintien en éveil n'est actuellement identifié ; VIBRATE et WAKE_LOCK sont donc retirées du manifeste source et interdites par la CI.
- FOREGROUND_SERVICE et FOREGROUND_SERVICE_DATA_SYNC sont retirées : aucun service applicatif de premier plan ni type dataSync n'est déclaré dans le code Android ou les dépendances Flutter déclarées.
- USE_BIOMETRIC et USE_FINGERPRINT sont retirées : aucune intégration BiometricPrompt/local_auth n'est présente. flutter_secure_storage utilise le stockage chiffré Android/Keystore ; cela ne justifie pas à lui seul ces permissions.
- android:allowBackup="false" : désactive les sauvegardes cloud et transferts de l'application afin d'éviter l'exfiltration de préférences ou de jetons par une sauvegarde Android.
- CAMERA n'est pas requise actuellement : aucune fonctionnalité caméra active n'est livrée. La méthode morte de demande CAMERA a été retirée avec la permission.

## Permissions retirées

POST_NOTIFICATIONS : aucun transport de notification ni rappel système n'est
implémenté dans ce candidat. Les choix de notification sont des préférences
locales, désactivées par défaut, et ne constituent pas un consentement OS.
Aucun dialogue au démarrage ; la permission pourra être réintroduite
uniquement avec une fonctionnalité vérifiée et un choix explicite.
Le manifeste source et la liste de contrôle du manifeste fusionné la refusent.
La validation finale du manifeste fusionné et la recette physique restent dues.

NFC : aucune API NFC ni dépendance de lecture NFC.
READ_EXTERNAL_STORAGE et WRITE_EXTERNAL_STORAGE : aucun appel actif ne demande l'accès général au stockage ; le stockage cloisonné et les sélecteurs système doivent être privilégiés.
READ_MEDIA_IMAGES : aucun flux applicatif ni plugin de sélection d'images n'est actuellement identifié.
READ_MEDIA_AUDIO et READ_MEDIA_VIDEO : aucun flux applicatif ne demande l'accès à ces médias.
WAKE_LOCK, VIBRATE et CHANGE_NETWORK_STATE : aucun appel ou plugin applicatif ne justifie actuellement ces permissions.
RECEIVE_BOOT_COMPLETED : aucun package WorkManager ni tâche applicative de redémarrage n'est configuré.
GET_ACCOUNTS : aucun accès direct à AccountManager ou aux comptes système ; Google Sign-In gère son propre parcours.
READ_PHONE_STATE : aucune lecture de l'état téléphonique ou d'identifiant SIM.
uses-sdk : les versions SDK sont exclusivement définies par Gradle.

La CI génère le manifeste fusionné release et échoue si les permissions retirées réapparaissent. La validation du manifeste fusionné doit réussir avant toute publication.

## Sécurité réseau

La ressource principale network_security_config.xml impose HTTPS et n'inclut aucune adresse IP LAN ni domaine backend factice. La variante debug remplace la ressource par une politique de trafic HTTP permissive limitée aux builds debug ; elle n'est pas incluse dans l'APK/AAB release.

## Sauvegarde Android désactivée

La sauvegarde Android (cloud et transfert d’appareil) est désactivée par l’attribut `android:allowBackup="false"` de la balise `<application>` dans le manifeste principal. Les ressources `backup_descriptor.xml` et `data_extraction_rules.xml` ne sont pas utilisées et ont été supprimées. Toute réactivation future devra faire l’objet d’une décision de sécurité explicite et d’une politique protégeant les jetons d’authentification.
