import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// Public application configuration injected at build time.
///
/// Only non-secret Firebase client configuration and the public backend URL
/// belong in a Flutter binary. Provider API keys and backend credentials must
/// remain on the server.
class EnvConfig {
  EnvConfig._();

  static const String _fastApiBaseUrl = String.fromEnvironment(
    'FASTAPI_BASE_URL',
    // There is no verified production backend by default. A release must
    // explicitly supply its approved HTTPS origin.
    defaultValue: kDebugMode ? 'http://localhost:8000' : '',
  );

  /// Firestore database ID used by all client Firestore instances.
  ///
  /// This candidate targets the named database `default`. The actual
  /// production project/database and cross-client alignment are release gates.
  static const String firestoreDatabaseId = String.fromEnvironment(
    'FIRESTORE_DATABASE_ID',
    defaultValue: 'default',
  );

  static const String firebaseWebApiKey =
      String.fromEnvironment('FIREBASE_WEB_API_KEY');
  static const String firebaseWebAppId =
      String.fromEnvironment('FIREBASE_WEB_APP_ID');
  static const String firebaseWebMessagingSenderId =
      String.fromEnvironment('FIREBASE_WEB_MESSAGING_SENDER_ID');
  static const String firebaseWebProjectId =
      String.fromEnvironment('FIREBASE_WEB_PROJECT_ID',
          defaultValue: 'collect-story');
  static const String firebaseWebAuthDomain =
      String.fromEnvironment('FIREBASE_WEB_AUTH_DOMAIN',
          defaultValue: 'collect-story.firebaseapp.com');
  static const String firebaseWebStorageBucket =
      String.fromEnvironment('FIREBASE_WEB_STORAGE_BUCKET',
          defaultValue: 'collect-story.appspot.com');
  static const String firebaseWebMeasurementId =
      String.fromEnvironment('FIREBASE_WEB_MEASUREMENT_ID');

  static const String firebaseAndroidApiKey =
      String.fromEnvironment('FIREBASE_ANDROID_API_KEY');
  static const String firebaseAndroidAppId =
      String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const String firebaseAndroidMessagingSenderId =
      String.fromEnvironment('FIREBASE_ANDROID_MESSAGING_SENDER_ID');
  static const String firebaseAndroidProjectId =
      String.fromEnvironment('FIREBASE_ANDROID_PROJECT_ID',
          defaultValue: 'collect-story');
  static const String firebaseAndroidStorageBucket =
      String.fromEnvironment('FIREBASE_ANDROID_STORAGE_BUCKET',
          defaultValue: 'collect-story.appspot.com');

  static const String firebaseIosApiKey =
      String.fromEnvironment('FIREBASE_IOS_API_KEY');
  static const String firebaseIosAppId =
      String.fromEnvironment('FIREBASE_IOS_APP_ID');
  static const String firebaseIosMessagingSenderId =
      String.fromEnvironment('FIREBASE_IOS_MESSAGING_SENDER_ID');
  static const String firebaseIosProjectId =
      String.fromEnvironment('FIREBASE_IOS_PROJECT_ID',
          defaultValue: 'collect-story');
  static const String firebaseIosStorageBucket =
      String.fromEnvironment('FIREBASE_IOS_STORAGE_BUCKET',
          defaultValue: 'collect-story.appspot.com');
  static const String firebaseIosBundleId =
      String.fromEnvironment('FIREBASE_IOS_BUNDLE_ID',
          defaultValue: 'com.collectstory.collectStory');

  static const String firebaseMacosApiKey =
      String.fromEnvironment('FIREBASE_MACOS_API_KEY');
  static const String firebaseMacosAppId =
      String.fromEnvironment('FIREBASE_MACOS_APP_ID');
  static const String firebaseMacosMessagingSenderId =
      String.fromEnvironment('FIREBASE_MACOS_MESSAGING_SENDER_ID');
  static const String firebaseMacosProjectId =
      String.fromEnvironment('FIREBASE_MACOS_PROJECT_ID',
          defaultValue: 'collect-story');
  static const String firebaseMacosStorageBucket =
      String.fromEnvironment('FIREBASE_MACOS_STORAGE_BUCKET',
          defaultValue: 'collect-story.appspot.com');
  static const String firebaseMacosBundleId =
      String.fromEnvironment('FIREBASE_MACOS_BUNDLE_ID',
          defaultValue: 'com.collectstory.collectStory');

  /// Set `--dart-define=PHYSICAL_DEVICE=true` when running a debug build on
  /// a physical device reaching the backend through `adb reverse` instead of
  /// the emulator's `10.0.2.2` host alias.
  static const bool _physicalDevice = bool.fromEnvironment('PHYSICAL_DEVICE');

  /// Resolve only an explicitly configured origin, never a guessed host.
  /// Cleartext is limited to local debug transports used by QA.
  static Uri? resolveBackendOrigin({
    required String configured,
    required bool debugMode,
    bool android = false,
    bool physicalDevice = false,
  }) {
    try {
      final uri = Uri.tryParse(configured.trim());
      if (uri == null ||
          !uri.hasAuthority ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          uri.hasQuery ||
          uri.hasFragment ||
          (uri.path.isNotEmpty && uri.path != '/') ||
          uri.port < 1 ||
          uri.port > 65535) {
        return null;
      }
      if (uri.scheme == 'https') {
        return Uri.parse(uri.origin);
      }
      const localHosts = {'localhost', '127.0.0.1', '::1', '10.0.2.2'};
      if (!debugMode ||
          uri.scheme != 'http' ||
          !localHosts.contains(uri.host)) {
        return null;
      }
      if (android &&
          !physicalDevice &&
          (uri.host == 'localhost' || uri.host == '127.0.0.1')) {
        return Uri.parse(uri.replace(host: '10.0.2.2').origin);
      }
      return Uri.parse(uri.origin);
    } catch (_) {
      return null;
    }
  }

  static Uri? get backendOrigin {
    var android = false;
    if (!kIsWeb) {
      try {
        android = Platform.isAndroid;
      } catch (_) {
        // Platform may be unavailable in a test environment.
      }
    }
    return resolveBackendOrigin(
      configured: _fastApiBaseUrl,
      debugMode: kDebugMode,
      android: android,
      physicalDevice: _physicalDevice,
    );
  }

  static String get fastApiBaseUrl => backendOrigin?.origin ?? '';

  static bool isFirebaseConfigured(String platform) {
    switch (platform) {
      case 'web':
        return firebaseWebApiKey.isNotEmpty &&
            firebaseWebAppId.isNotEmpty &&
            firebaseWebMessagingSenderId.isNotEmpty;
      case 'android':
        return firebaseAndroidApiKey.isNotEmpty &&
            firebaseAndroidAppId.isNotEmpty &&
            firebaseAndroidMessagingSenderId.isNotEmpty;
      case 'ios':
        return firebaseIosApiKey.isNotEmpty &&
            firebaseIosAppId.isNotEmpty &&
            firebaseIosMessagingSenderId.isNotEmpty;
      case 'macos':
        return firebaseMacosApiKey.isNotEmpty &&
            firebaseMacosAppId.isNotEmpty &&
            firebaseMacosMessagingSenderId.isNotEmpty;
      default:
        return false;
    }
  }

  static Map<String, bool> validateConfiguration() => {
        'firebase_web': isFirebaseConfigured('web'),
        'firebase_android': isFirebaseConfigured('android'),
        'firebase_ios': isFirebaseConfigured('ios'),
        'firebase_macos': isFirebaseConfigured('macos'),
        'fastapi': fastApiBaseUrl.isNotEmpty,
      };
}
