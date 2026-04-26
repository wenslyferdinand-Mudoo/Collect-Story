# Permissions Android - Collect Story

## Configuration Complète pour Android 10+ (API 29+)

Ce document décrit toutes les permissions et configurations Android pour que l'application fonctionne parfaitement.

---

## 📱 Permissions Demandées

### 1. Réseau & Internet

```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
<uses-permission android:name="android.permission.ACCESS_WIFI_STATE" />
```

**Usage:**
- Connexion au backend FastAPI
- Requêtes API (TMDB, AniList)
- Firebase Auth et Firestore
- Téléchargement d'images

---

### 2. Stockage (Scoped Storage - Android 10+)

**Android 10-12 (API 29-32):**
```xml
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32" />
<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="32" />
```

**Android 13+ (API 33+):**
```xml
<uses-permission android:name="android.permission.READ_MEDIA_IMAGES" android:minSdkVersion="33" />
<uses-permission android:name="android.permission.READ_MEDIA_VIDEO" android:minSdkVersion="33" />
<uses-permission android:name="android.permission.READ_MEDIA_AUDIO" android:minSdkVersion="33" />
```

**Usage:**
- Caching d'images (cached_network_image)
- Sauvegarde de collections offline
- Export de données utilisateur

**Note:** Avec `requestLegacyExternalStorage="false"`, l'app utilise le Scoped Storage moderne.

---

### 3. Notifications (Android 13+ requiert permission explicite)

```xml
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" android:minSdkVersion="33" />
<uses-permission android:name="android.permission.VIBRATE" />
<uses-permission android:name="android.permission.WAKE_LOCK" />
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED" />
```

**Usage:**
- Notifications de badges/niveaux
- Rappels de streak
- Updates de contenu
- WorkManager background tasks

---

### 4. Services en Arrière-plan

```xml
<uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_DATA_SYNC" android:minSdkVersion="34" />
```

**Usage:**
- Sync des collections en background
- Mise à jour des données
- WorkManager tasks

---

### 5. Authentification Biométrique

```xml
<uses-permission android:name="android.permission.USE_BIOMETRIC" />
<uses-permission android:name="android.permission.USE_FINGERPRINT" />
```

**Usage:**
- Déverrouillage sécurisé de l'app
- Protection des données sensibles

---

### 6. Caméra (Optionnel)

```xml
<uses-permission android:name="android.permission.CAMERA" />
<uses-feature android:name="android.hardware.camera" android:required="false" />
<uses-feature android:name="android.hardware.camera.autofocus" android:required="false" />
```

**Usage:**
- Scan QR code (partage de collections)
- Photo de profil

---

### 7. NFC (Optionnel)

```xml
<uses-permission android:name="android.permission.NFC" />
<uses-feature android:name="android.hardware.nfc" android:required="false" />
```

**Usage:**
- Partage de collections (futur)

---

## 🔒 Configuration de Sécurité

### Network Security Config (`res/xml/network_security_config.xml`)

- **HTTPS uniquement** pour la production
- **Certificate pinning** pour les APIs tierces
- **Debug overrides** pour le développement (à retirer en prod)

```xml
<base-config cleartextTrafficPermitted="false">
    <trust-anchors>
        <certificates src="system"/>
    </trust-anchors>
</base-config>
```

---

## 💾 Configuration de Backup

### Backup Descriptor (`res/xml/backup_descriptor.xml`)
Pour Android 6.0-11 (API 23-30)

### Data Extraction Rules (`res/xml/data_extraction_rules.xml`)
Pour Android 12+ (API 31+)

**Inclus dans le backup:**
- ✅ Préférences utilisateur
- ✅ Données de collections
- ✅ Database locale

**Exclus du backup (sécurité):**
- ❌ Tokens d'authentification
- ❌ Données de flutter_secure_storage
- ❌ Cache d'images

---

## 📋 Configuration Application

```xml
<application
    android:label="Collect Story"
    android:name="${applicationName}"
    android:icon="@mipmap/ic_launcher"
    android:roundIcon="@mipmap/ic_launcher_round"
    android:usesCleartextTraffic="false"
    android:networkSecurityConfig="@xml/network_security_config"
    android:requestLegacyExternalStorage="false"
    android:preserveLegacyExternalStorage="false"
    android:allowBackup="true"
    android:fullBackupContent="@xml/backup_descriptor"
    android:dataExtractionRules="@xml/data_extraction_rules"
    android:enableOnBackInvokedCallback="true">
```

---

## 🎯 SDK Versions

```xml
<uses-sdk 
    android:minSdkVersion="21" 
    android:targetSdkVersion="34" />
```

- **Min SDK**: 21 (Android 5.1 - 95%+ des devices)
- **Target SDK**: 34 (Android 14 - dernière version stable)

---

## 🚀 Pour Rebuild avec les Nouvelles Permissions

```bash
# Clean build
flutter clean

# Get dependencies
flutter pub get

# Build debug
flutter run

# Ou build release
flutter build apk --release
```

---

## ⚠️ Permissions à l'Exécution (Runtime Permissions)

Certaines permissions nécessitent une demande à l'utilisateur sur Android 6+:

| Permission | Runtime Required | Flutter Package |
|------------|-----------------|-----------------|
| `POST_NOTIFICATIONS` | ✅ Android 13+ | `permission_handler` |
| `READ_MEDIA_IMAGES` | ✅ Android 13+ | `permission_handler` |
| `CAMERA` | ✅ | `permission_handler` |
| `READ_EXTERNAL_STORAGE` | ✅ Android 10-12 | `permission_handler` |

### Exemple de Demande de Permission

```dart
import 'package:permission_handler/permission_handler.dart';

Future<void> requestNotificationPermission() async {
  if (await Permission.notification.isDenied) {
    await Permission.notification.request();
  }
}
```

---

## 📝 Fichiers Créés/Modifiés

| Fichier | Description |
|---------|-------------|
| `AndroidManifest.xml` | Permissions + configuration complète |
| `network_security_config.xml` | Sécurité réseau HTTPS |
| `backup_descriptor.xml` | Backup legacy (Android 6-11) |
| `data_extraction_rules.xml` | Backup Android 12+ |

---

## ✅ Checklist Post-Configuration

- [ ] `flutter clean` exécuté
- [ ] `flutter pub get` exécuté
- [ ] App installée sur device Android 10+
- [ ] Test réseau OK (connexion backend)
- [ ] Test notifications OK (si Android 13+)
- [ ] Test backup cloud OK

---

**Dernière mise à jour**: Avril 2026
**Compatible avec**: Android 5.1 (API 21) à Android 14 (API 34)
