---
description: Configure Android permissions for Android 10+ support
tags: [android, permissions, manifest, security, backup]
---

# Android Permissions Configuration

## Overview

Configuration complète des permissions et de la sécurité Android pour Collect Story, compatible avec Android 10+ (API 29+).

## Files Created/Modified

### 1. AndroidManifest.xml
Location: `android/app/src/main/AndroidManifest.xml`

Contains:
- 15+ permissions for network, storage, notifications, biometric, camera, NFC
- SDK versions (min: 21, target: 34)
- Firebase services configuration
- WorkManager initialization
- Security flags (cleartext disabled, backup enabled)

### 2. Network Security Config
Location: `android/app/src/main/res/xml/network_security_config.xml`

- HTTPS enforcement
- Domain-specific certificate pinning
- Debug overrides (remove in production)

### 3. Backup Configuration

**Legacy (Android 6-11):**
`android/app/src/main/res/xml/backup_descriptor.xml`

**Modern (Android 12+):**
`android/app/src/main/res/xml/data_extraction_rules.xml`

## Quick Commands

### Rebuild with New Permissions
```bash
flutter clean
flutter pub get
flutter run
```

### Check Permissions on Device
```bash
# List app permissions
adb shell pm list permissions | grep collect_story

# Check permission status
adb shell dumpsys package com.example.collect_story | grep permission
```

### Grant Permissions Manually (Debug)
```bash
# Grant notification permission (Android 13+)
adb shell pm grant com.example.collect_story android.permission.POST_NOTIFICATIONS

# Grant camera
adb shell pm grant com.example.collect_story android.permission.CAMERA
```

## Runtime Permissions (Android 6+)

These permissions require user approval at runtime:

### Android 13+ (API 33+)
- `POST_NOTIFICATIONS` - Notifications
- `READ_MEDIA_IMAGES` - Photo gallery access
- `READ_MEDIA_VIDEO` - Video gallery access

### Android 10-12 (API 29-32)
- `READ_EXTERNAL_STORAGE` - Storage access

### All Android Versions
- `CAMERA` - Camera access
- `USE_BIOMETRIC` - Fingerprint/Face unlock

## Implementation in Flutter

```dart
import 'package:permission_handler/permission_handler.dart';

Future<void> requestRequiredPermissions() async {
  // Notifications (Android 13+)
  if (await Permission.notification.isDenied) {
    await Permission.notification.request();
  }
  
  // Photos (Android 13+)
  if (await Permission.photos.isDenied) {
    await Permission.photos.request();
  }
  
  // Camera (optional)
  if (await Permission.camera.isDenied) {
    await Permission.camera.request();
  }
}
```

Add to `pubspec.yaml`:
```yaml
dependencies:
  permission_handler: ^11.0.1
```

## Security Checklist

Before production release:

- [ ] Remove `debug-overrides` from `network_security_config.xml`
- [ ] Set `cleartextTrafficPermitted="false"` everywhere
- [ ] Verify no sensitive data in backups
- [ ] Remove unused permissions
- [ ] Test on Android 10, 11, 12, 13, 14

## Troubleshooting

### "Permission denied" errors
1. Check permission is in `AndroidManifest.xml`
2. Request runtime permission if Android 6+
3. Check if permission is granted: `Settings > Apps > Collect Story > Permissions`

### Backup not working
1. Check Google account is configured on device
2. Verify `android:allowBackup="true"`
3. Check `data_extraction_rules.xml` for Android 12+

### Network errors on Android 10+
1. Check `network_security_config.xml` includes your domain
2. Verify `usesCleartextTraffic` is false for production
3. Ensure backend uses HTTPS in production

## Documentation

Full details: `docs/ANDROID_PERMISSIONS.md`
