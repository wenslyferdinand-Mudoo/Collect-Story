# Permissions Android — Collect Story

Ce manifeste est volontairement minimal. Les permissions doivent être justifiées par un flux applicatif actif et par le manifeste fusionné de la variante release.

## Permissions conservées

- INTERNET et ACCESS_NETWORK_STATE : réseau, Dio, Firebase et connectivity_plus.
- ACCESS_WIFI_STATE et CHANGE_NETWORK_STATE : dépendances et suivi de connectivité.
- READ_EXTERNAL_STORAGE (maxSdk 32), WRITE_EXTERNAL_STORAGE (maxSdk 32) et READ_MEDIA_IMAGES (API 33+) : flux d'accès aux images via PermissionService.requestStoragePermission.
- POST_NOTIFICATIONS, VIBRATE et WAKE_LOCK : demande de notifications et services Android associés.
- FOREGROUND_SERVICE et FOREGROUND_SERVICE_DATA_SYNC : permissions requises par les composants Android qui déclarent des services de premier plan.
- USE_BIOMETRIC et USE_FINGERPRINT : stockage sécurisé et intégration biométrique Android.
- CAMERA n'est pas requise actuellement : aucune fonctionnalité caméra active n'est livrée. La méthode morte de demande CAMERA a été retirée avec la permission.

## Permissions retirées

NFC : aucune API NFC ni dépendance de lecture NFC.
READ_MEDIA_AUDIO et READ_MEDIA_VIDEO : aucun flux applicatif ne demande l'accès à ces médias ; seule la sélection d'images est implémentée.
RECEIVE_BOOT_COMPLETED : aucun package WorkManager ni tâche applicative de redémarrage n'est configuré.
GET_ACCOUNTS : aucun accès direct à AccountManager ou aux comptes système ; Google Sign-In gère son propre parcours.
READ_PHONE_STATE : aucune lecture de l'état téléphonique ou d'identifiant SIM.
uses-sdk : les versions SDK sont exclusivement définies par Gradle.

La CI génère le manifeste fusionné release et échoue si les permissions retirées réapparaissent. La validation du manifeste fusionné doit réussir avant toute publication.

## Sécurité réseau

La ressource principale network_security_config.xml impose HTTPS et n'inclut aucune adresse IP LAN ni domaine backend factice. La variante debug remplace la ressource par une politique de trafic HTTP permissive limitée aux builds debug ; elle n'est pas incluse dans l'APK/AAB release.
