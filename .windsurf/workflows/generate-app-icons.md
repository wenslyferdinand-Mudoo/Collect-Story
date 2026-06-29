---
description: Generate app launcher icons for Android and iOS
tags: [flutter, icons, launcher, android, ios]
---

# Generate App Launcher Icons

## Prerequisites

- Image source: `assets/icon/collect_story_app_icon.png`
- Recommended size: **1024×1024 pixels minimum** (pour éviter flou)
- Format: **PNG uniquement** (pas de JPG)
- Package: `flutter_launcher_icons: ^0.13.1` (déjà dans dev_dependencies)

## Configuration

### Main Configuration (pubspec.yaml)

```yaml
flutter_launcher_icons:
  android: true
  ios: true
  image_path: "assets/icon/collect_story_app_icon.png"
  remove_alpha_ios: false       # Garde la transparence (style icon officiel Flutter)
  adaptive_icon_background: "#FFFFFF"
  adaptive_icon_foreground: "assets/icon/collect_story_app_icon.png"
```

### Alternative: White Background Version

Fichier: `pubspec_icon_white.yaml`

```yaml
flutter_launcher_icons:
  android: "launcher_icon_white"
  ios: false
  image_path: "assets/icon/collect_story_app_icon.png"
  adaptive_icon_background: "#FFFFFF"
  adaptive_icon_foreground: "assets/icon/collect_story_app_icon.png"
```

## Generate Icons

### Version Standard (Transparent iOS + Android)

```bash
flutter pub run flutter_launcher_icons:main
```

Génère:
- **Android**: `android/app/src/main/res/mipmap-*/`
- **iOS**: `ios/Runner/Assets.xcassets/AppIcon.appiconset/`

### Version avec Fond Blanc (Android uniquement)

```bash
flutter pub run flutter_launcher_icons:main -f pubspec_icon_white.yaml
```

Génère:
- **Android**: `android/app/src/main/res/mipmap-*/launcher_icon_white.png`

## Output Files

### Android
```
android/app/src/main/res/
├── mipmap-hdpi/           (72×72)
├── mipmap-mdpi/           (48×48)
├── mipmap-xhdpi/          (96×96)
├── mipmap-xxhdpi/         (144×144)
├── mipmap-xxxhdpi/        (192×192)
└── mipmap-anydpi-v26/     (Adaptive icons)
    └── ic_launcher.xml
```

### iOS
```
ios/Runner/Assets.xcassets/AppIcon.appiconset/
├── Icon-App-1024x1024@1x.png
├── Icon-App-20x20@1x.png, @2x.png, @3x.png
├── Icon-App-29x29@1x.png, @2x.png, @3x.png
├── Icon-App-40x40@1x.png, @2x.png, @3x.png
├── Icon-App-60x60@2x.png, @3x.png
└── Icon-App-76x76@1x.png, @2x.png
```

## Important Warnings ⚠️

### 1. Image Size
- **Minimum**: 1024×1024 pixels
- **Plus c'est grand, mieux c'est** pour éviter flou
- Flutter downscale automatiquement

### 2. Format
- ✅ **PNG** uniquement
- ❌ **JPG** - Ne pas utiliser (pas de transparence)

### 3. Clean Build (si icône non visible)

```bash
flutter clean
flutter pub get
cd android && ./gradlew clean && cd ..
flutter run
```

### 4. iOS Alpha Channel Warning
Si message: *"Icons with alpha channel are not allowed in the Apple App Store"*

**Solutions:**
1. Ignorer pour développement
2. Pour App Store: `remove_alpha_ios: true` (supprime transparence)
3. Ou créer icône sans transparence

## Deux Versions (Transparent + Blanc)

| Version | Config | iOS | Android |
|---------|--------|-----|---------|
| **Standard** | `pubspec.yaml` | ✅ Transparent | ✅ Fond blanc adaptive |
| **Blanc** | `pubspec_icon_white.yaml` | ❌ | ✅ Fond blanc |

### Utiliser la version blanche

Dans `AndroidManifest.xml`:
```xml
<application
    android:icon="@mipmap/launcher_icon_white"
    ... >
</application>
```

## Vérification

Après génération:
1. Exécuter l'app sur device/simulateur
2. Vérifier l'icône sur écran d'accueil
3. Pour Android: vérifier icône adaptative (forme selon device)

## Troubleshooting

| Problème | Solution |
|----------|----------|
| Icône floue | Image source trop petite (min 1024px) |
| Icône ne change pas | `flutter clean` + rebuild |
| Erreur alpha iOS | `remove_alpha_ios: true` ou ignorer pour dev |
| Android adaptive non visible | Vérifier `adaptive_icon_*` config |

## Fichiers Modifiés par le Package

- `android/app/src/main/res/mipmap-*/ic_launcher.png`
- `android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml`
- `android/app/src/main/res/values/colors.xml` (créé si absent)
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png`

**Ne pas modifier manuellement** - Utiliser `flutter_launcher_icons` à la place.
