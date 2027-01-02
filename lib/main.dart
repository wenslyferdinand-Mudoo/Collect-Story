import 'dart:async';

import 'package:collect_story/core/di/injection.dart';
import 'package:collect_story/core/services/permission_service.dart';
import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/presentation/app.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/router/router_providers.dart';
import 'core/services/crash_report_service.dart';
import 'firebase_options.dart';

final logger = Logger();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Set preferred orientations
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Initialize Firebase from public build-time options, with native config fallback
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    logger.i('[main] Firebase initialized with build-time options');
  } catch (e) {
    logger.w(
      '[main] Build-time Firebase options unavailable ($e), retrying with native config',
    );
    try {
      await Firebase.initializeApp();
      logger.i('[main] ✅ Firebase initialized with native config');
    } catch (e2) {
      logger.e('[main] ❌ Firebase initialization failed: $e2');
      // Continue — app will run without Firebase features
    }
  }

  // Crashlytics automatic transmission remains disabled, including before
  // Dart starts via the native manifest. Manual submission is opt-in only.
  await crashReportService.initialize();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    unawaited(crashReportService.record('Framework failure', details.stack));
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    unawaited(crashReportService.record('Unhandled application failure', stack));
    return false;
  };

  // Initialize Hive
  await Hive.initFlutter();
  logger.i('[main] ✅ Hive initialized');

  // Initialize intl date formatting for fr_FR (required before any
  // locale-aware DateFormat usage, e.g. DateFormat.yMMMMd('fr_FR')).
  await initializeDateFormatting('fr_FR');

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
