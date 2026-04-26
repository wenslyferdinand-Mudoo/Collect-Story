import 'package:collect_story/core/constants/env_config.dart';
import 'package:collect_story/core/di/injection.dart';
import 'package:collect_story/core/services/permission_service.dart';
import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/presentation/app.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:logger/logger.dart';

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

  // Initialize Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Initialize Crashlytics
  FlutterError.onError = (errorDetails) {
    FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };

  // Initialize Hive
  await Hive.initFlutter();

  // Request startup permissions (notifications etc.)
  await PermissionService.requestStartupPermissions();

  // Initialize dependency injection
  await configureDependencies();

  // Set system UI overlay style
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.background,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  runApp(
    const ProviderScope(
      child: CollectStoryApp(),
    ),
  );
}
