import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:collect_story/core/constants/env_config.dart';
import 'package:collect_story/core/di/injection.dart';
import 'package:collect_story/core/errors/exceptions.dart';
import 'package:collect_story/core/services/firestore_instance.dart';
import 'package:collect_story/core/services/permission_service.dart';
import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/presentation/app.dart';
import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/router/router_providers.dart';
import 'firebase_options.dart';

final logger = Logger();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load environment variables FIRST (before Firebase)
  try {
    await EnvConfig.initialize();
    logger.i('Environment variables loaded successfully');

    // Log configuration status in debug mode
    if (kDebugMode) {
      final config = EnvConfig.validateConfiguration();
      logger.d('Configuration status: $config');
    }
  } catch (e) {
    logger.e('Failed to load environment variables: $e');
    // Continue anyway - Firebase can use default values
  }

  // Set preferred orientations
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Initialize Firebase — try env options first, fall back to native google-services.json
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    logger.i('[main] ✅ Firebase initialized with env options');
  } catch (e) {
    logger.w(
      '[main] Firebase env options failed ($e), retrying with native config',
    );
    try {
      await Firebase.initializeApp();
      logger.i('[main] ✅ Firebase initialized with native config');
    } catch (e2) {
      logger.e('[main] ❌ Firebase initialization failed: $e2');
      // Continue — app will run without Firebase features
    }
  }

  // Set Firestore settings — the database ID 'default' is handled by
  // firestoreInstance (see lib/core/services/firestore_instance.dart).
  try {
    firestoreInstance.settings = const Settings(
      persistenceEnabled: true,
    );
    logger.i('[main] ✅ Firestore settings applied (databaseId=default)');
  } catch (e) {
    logger.w('[main] Firestore settings failed: $e');
  }

  // Initialize Crashlytics (only if Firebase initialized)
  try {
    FlutterError.onError = (errorDetails) {
      FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      if (_isExpectedNetworkError(error)) {
        if (kDebugMode) {
          logger.d('[Crashlytics] Ignored expected network error: $error');
        }
        return true;
      }
      FirebaseCrashlytics.instance.recordError(error, stack);
      return true;
    };
  } catch (e) {
    logger.w('Crashlytics setup failed: $e');
  }

  // Initialize Hive
  await Hive.initFlutter();
  logger.i('[main] ✅ Hive initialized');

  // Initialize dependency injection
  await configureDependencies();
  logger.i('[main] ✅ DI initialized');

  // Set system UI overlay style
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.background,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  // Pre-load onboarding flag synchronously so the GoRouter redirect can
  // read it without async work (prevents flicker / race conditions).
  var hasSeenOnboarding = false;
  try {
    final prefs = await SharedPreferences.getInstance();
    hasSeenOnboarding = prefs.getBool('has_seen_onboarding') ?? false;
    logger.i('[main] ✅ hasSeenOnboarding=$hasSeenOnboarding');
  } catch (e) {
    logger.w('[main] Could not read hasSeenOnboarding: $e');
  }

  logger.i('[main] ✅ runApp starting');

  runApp(
    ProviderScope(
      overrides: [
        hasSeenOnboardingProvider.overrideWithValue(hasSeenOnboarding),
      ],
      child: const CollectStoryApp(),
    ),
  );

  // Defer permission requests — NEVER block runApp with dialogs
  unawaited(PermissionService.requestStartupPermissions());
}

bool _isExpectedNetworkError(Object error) {
  if (error is NetworkException) return true;
  if (error is DioException) {
    return error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.cancel;
  }
  return false;
}
