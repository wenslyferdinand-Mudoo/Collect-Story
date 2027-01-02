import 'package:collect_story/core/constants/app_constants.dart';
import 'package:collect_story/core/router/router_providers.dart';
import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/features/auth/presentation/screens/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final light in [false, true]) {
    testWidgets('onboarding fits 320dp 2x and completes with durable preference light=$light', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 600);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final router = GoRouter(
        initialLocation: AppConstants.routeOnboarding,
        routes: [
          GoRoute(path: AppConstants.routeOnboarding, builder: (_, __) => const OnboardingScreen()),
          GoRoute(path: AppConstants.routeLogin, builder: (_, __) => const Scaffold(body: Text('Connexion de recette'))),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2), disableAnimations: true),
            child: child!,
          ),
        ),
      ),);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'étape 1');
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text('Suivant'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'étape ${i + 2}');
      }
      await tester.tap(find.text('Commencer'));
      await tester.pumpAndSettle();
      expect(find.text('Connexion de recette'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('has_seen_onboarding'), isTrue);
      expect(container.read(hasSeenOnboardingProvider), isTrue);
    });
  }
}
