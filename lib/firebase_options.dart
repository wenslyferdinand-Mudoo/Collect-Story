import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

import 'core/constants/env_config.dart';

/// Firebase Options using environment variables
///
/// All sensitive configuration is loaded from .env file
/// via EnvConfig class. Never hardcode API keys here!
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for windows - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static FirebaseOptions get web => FirebaseOptions(
        apiKey: EnvConfig.firebaseWebApiKey,
        appId: EnvConfig.firebaseWebAppId,
        messagingSenderId: EnvConfig.firebaseWebMessagingSenderId,
        projectId: EnvConfig.firebaseWebProjectId.isNotEmpty
            ? EnvConfig.firebaseWebProjectId
            : 'collect-story',
        authDomain: EnvConfig.firebaseWebAuthDomain.isNotEmpty
            ? EnvConfig.firebaseWebAuthDomain
            : 'collect-story.firebaseapp.com',
        storageBucket: EnvConfig.firebaseWebStorageBucket.isNotEmpty
            ? EnvConfig.firebaseWebStorageBucket
            : 'collect-story.firebasestorage.app',
        measurementId: EnvConfig.firebaseWebMeasurementId,
      );

  static FirebaseOptions get android => FirebaseOptions(
        apiKey: EnvConfig.firebaseAndroidApiKey,
        appId: EnvConfig.firebaseAndroidAppId,
        messagingSenderId: EnvConfig.firebaseAndroidMessagingSenderId,
        projectId: EnvConfig.firebaseAndroidProjectId.isNotEmpty
            ? EnvConfig.firebaseAndroidProjectId
            : 'collect-story',
        storageBucket: EnvConfig.firebaseAndroidStorageBucket.isNotEmpty
            ? EnvConfig.firebaseAndroidStorageBucket
            : 'collect-story.firebasestorage.app',
      );

  static FirebaseOptions get ios => FirebaseOptions(
        apiKey: EnvConfig.firebaseIosApiKey,
        appId: EnvConfig.firebaseIosAppId,
        messagingSenderId: EnvConfig.firebaseIosMessagingSenderId,
        projectId: EnvConfig.firebaseIosProjectId.isNotEmpty
            ? EnvConfig.firebaseIosProjectId
            : 'collect-story',
        storageBucket: EnvConfig.firebaseIosStorageBucket.isNotEmpty
            ? EnvConfig.firebaseIosStorageBucket
            : 'collect-story.firebasestorage.app',
        iosBundleId: EnvConfig.firebaseIosBundleId.isNotEmpty
            ? EnvConfig.firebaseIosBundleId
            : 'com.collectstory.app',
      );

  static FirebaseOptions get macos => FirebaseOptions(
        apiKey: EnvConfig.firebaseMacosApiKey,
        appId: EnvConfig.firebaseMacosAppId,
        messagingSenderId: EnvConfig.firebaseMacosMessagingSenderId,
        projectId: EnvConfig.firebaseMacosProjectId.isNotEmpty
            ? EnvConfig.firebaseMacosProjectId
            : 'collect-story',
        storageBucket: EnvConfig.firebaseMacosStorageBucket.isNotEmpty
            ? EnvConfig.firebaseMacosStorageBucket
            : 'collect-story.firebasestorage.app',
        iosBundleId: EnvConfig.firebaseMacosBundleId.isNotEmpty
            ? EnvConfig.firebaseMacosBundleId
            : 'com.collectstory.app',
      );
}
