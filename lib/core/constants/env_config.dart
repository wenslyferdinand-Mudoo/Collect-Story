import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Environment Configuration
///
/// This class provides a secure way to access environment variables.
/// All API keys and sensitive data are stored in .env file and loaded
/// using flutter_dotenv package.
///
/// IMPORTANT: Never commit .env file to version control!
class EnvConfig {
  EnvConfig._();

  /// Initialize environment variables
  /// Call this in main.dart before runApp()
  static Future<void> initialize() async {
    await dotenv.load();
  }

  // ====================
  // API Keys
  // ====================

  /// TMDb API Key
  /// Get from: https://www.themoviedb.org/settings/api
  static String get tmdbApiKey => dotenv.env['TMDB_API_KEY'] ?? '';

  /// AniList Client ID (for OAuth)
  /// Get from: https://anilist.co/settings/developer
  static String get anilistClientId => dotenv.env['ANILIST_CLIENT_ID'] ?? '';

  /// AniList Client Secret (for OAuth)
  static String get anilistClientSecret =>
      dotenv.env['ANILIST_CLIENT_SECRET'] ?? '';

  /// YouTube Data API v3 Key
  /// Get from: https://console.developers.google.com/
  static String get youtubeApiKey => dotenv.env['YOUTUBE_API_KEY'] ?? '';

  // ====================
  // Backend URLs
  // ====================

  /// FastAPI Backend Base URL.
  ///
  /// Behavior:
  /// - Reads `FASTAPI_BASE_URL` from `.env` if present.
  /// - On Android emulator (debug), set `ANDROID_EMULATOR_LOCALHOST=true` to
  ///   rewrite `localhost`/`127.0.0.1` to `10.0.2.2`.
  /// - Physical devices can use `adb reverse tcp:8000 tcp:8000` and keep
  ///   `FASTAPI_BASE_URL=http://localhost:8000` without rewriting.
  /// - Falls back to `https://api.collectstory.app` (production default).
  static String get fastApiBaseUrl {
    final raw = (dotenv.env['FASTAPI_BASE_URL'] ?? '').trim();
    final base = raw.isNotEmpty ? raw : 'https://api.collectstory.app';

    if (kDebugMode && !kIsWeb) {
      try {
        final useEmulatorLocalhost =
            (dotenv.env['ANDROID_EMULATOR_LOCALHOST'] ?? 'false')
                .toLowerCase() ==
                'true';
        if (useEmulatorLocalhost &&
            Platform.isAndroid &&
            (base.contains('localhost') || base.contains('127.0.0.1'))) {
          return base
              .replaceFirst('localhost', '10.0.2.2')
              .replaceFirst('127.0.0.1', '10.0.2.2');
        }
      } catch (_) {/* Platform may be unavailable in some test envs */}
    }
    return base;
  }

  /// FastAPI internal API key. Falls back to legacy `INTERNAL_API_KEY` so the
  /// app keeps working even if the .env still uses the old variable name.
  static String get fastApiApiKey =>
      dotenv.env['FASTAPI_API_KEY'] ?? dotenv.env['INTERNAL_API_KEY'] ?? '';

  // ====================
  // Firebase - Web
  // ====================
  static String get firebaseWebApiKey =>
      dotenv.env['FIREBASE_WEB_API_KEY'] ?? '';
  static String get firebaseWebAppId => dotenv.env['FIREBASE_WEB_APP_ID'] ?? '';
  static String get firebaseWebMessagingSenderId =>
      dotenv.env['FIREBASE_WEB_MESSAGING_SENDER_ID'] ?? '';
  static String get firebaseWebProjectId =>
      dotenv.env['FIREBASE_WEB_PROJECT_ID'] ?? '';
  static String get firebaseWebAuthDomain =>
      dotenv.env['FIREBASE_WEB_AUTH_DOMAIN'] ?? '';
  static String get firebaseWebStorageBucket =>
      dotenv.env['FIREBASE_WEB_STORAGE_BUCKET'] ?? '';
  static String get firebaseWebMeasurementId =>
      dotenv.env['FIREBASE_WEB_MEASUREMENT_ID'] ?? '';

  // ====================
  // Firebase - Android
  // ====================
  static String get firebaseAndroidApiKey =>
      dotenv.env['FIREBASE_ANDROID_API_KEY'] ?? '';
  static String get firebaseAndroidAppId =>
      dotenv.env['FIREBASE_ANDROID_APP_ID'] ?? '';
  static String get firebaseAndroidMessagingSenderId =>
      dotenv.env['FIREBASE_ANDROID_MESSAGING_SENDER_ID'] ?? '';
  static String get firebaseAndroidProjectId =>
      dotenv.env['FIREBASE_ANDROID_PROJECT_ID'] ?? '';
  static String get firebaseAndroidStorageBucket =>
      dotenv.env['FIREBASE_ANDROID_STORAGE_BUCKET'] ?? '';

  // ====================
  // Firebase - iOS
  // ====================
  static String get firebaseIosApiKey =>
      dotenv.env['FIREBASE_IOS_API_KEY'] ?? '';
  static String get firebaseIosAppId => dotenv.env['FIREBASE_IOS_APP_ID'] ?? '';
  static String get firebaseIosMessagingSenderId =>
      dotenv.env['FIREBASE_IOS_MESSAGING_SENDER_ID'] ?? '';
  static String get firebaseIosProjectId =>
      dotenv.env['FIREBASE_IOS_PROJECT_ID'] ?? '';
  static String get firebaseIosStorageBucket =>
      dotenv.env['FIREBASE_IOS_STORAGE_BUCKET'] ?? '';
  static String get firebaseIosBundleId =>
      dotenv.env['FIREBASE_IOS_BUNDLE_ID'] ?? '';

  // ====================
  // Firebase - macOS
  // ====================
  static String get firebaseMacosApiKey =>
      dotenv.env['FIREBASE_MACOS_API_KEY'] ?? '';
  static String get firebaseMacosAppId =>
      dotenv.env['FIREBASE_MACOS_APP_ID'] ?? '';
  static String get firebaseMacosMessagingSenderId =>
      dotenv.env['FIREBASE_MACOS_MESSAGING_SENDER_ID'] ?? '';
  static String get firebaseMacosProjectId =>
      dotenv.env['FIREBASE_MACOS_PROJECT_ID'] ?? '';
  static String get firebaseMacosStorageBucket =>
      dotenv.env['FIREBASE_MACOS_STORAGE_BUCKET'] ?? '';
  static String get firebaseMacosBundleId =>
      dotenv.env['FIREBASE_MACOS_BUNDLE_ID'] ?? '';

  // ====================
  // Validation
  // ====================

  /// Check if required API keys are configured
  static bool get isTmdbConfigured =>
      tmdbApiKey.isNotEmpty && tmdbApiKey != 'your_tmdb_api_key_here';

  /// Check if Firebase is configured for current platform
  static bool isFirebaseConfigured(String platform) {
    switch (platform) {
      case 'web':
        return firebaseWebApiKey.isNotEmpty;
      case 'android':
        return firebaseAndroidApiKey.isNotEmpty;
      case 'ios':
        return firebaseIosApiKey.isNotEmpty;
      case 'macos':
        return firebaseMacosApiKey.isNotEmpty;
      default:
        return false;
    }
  }

  /// Validate all required configurations
  static Map<String, bool> validateConfiguration() {
    return {
      'tmdb': isTmdbConfigured,
      'firebase_web': isFirebaseConfigured('web'),
      'firebase_android': isFirebaseConfigured('android'),
      'firebase_ios': isFirebaseConfigured('ios'),
      'firebase_macos': isFirebaseConfigured('macos'),
      'fastapi': fastApiApiKey.isNotEmpty,
    };
  }
}
