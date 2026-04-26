import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/entities/content_entity.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/onboarding_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/collection/presentation/screens/add_to_collection_screen.dart';
import '../../features/collection/presentation/screens/collection_screen.dart';
import '../../features/discovery/presentation/screens/details_screen.dart';
import '../../features/discovery/presentation/screens/home_screen.dart';
import '../../features/discovery/presentation/screens/search_screen.dart';
import '../../features/gamification/presentation/screens/badges_screen.dart';
import '../../features/gamification/presentation/screens/gamification_screen.dart';
import '../../features/gamification/presentation/screens/quiz_screen.dart';
import '../../features/profile/presentation/screens/dashboard_screen.dart';
import '../../features/profile/presentation/screens/premium_screen.dart';
import '../../features/profile/presentation/screens/profile_screen.dart';
import '../../features/profile/presentation/screens/settings_screen.dart';
import '../../features/shell/presentation/screens/main_shell_screen.dart';
import '../constants/app_constants.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authProvider);

  return GoRouter(
    initialLocation: AppConstants.routeSplash,
    redirect: (context, state) {
      final isLoggedIn = authState.isAuthenticated;
      final isSplash = state.matchedLocation == AppConstants.routeSplash;
      final isOnboarding =
          state.matchedLocation == AppConstants.routeOnboarding;
      final isAuthRoute = state.matchedLocation == AppConstants.routeLogin ||
          state.matchedLocation == AppConstants.routeRegister;

      if (isSplash || isOnboarding) return null;
      if (!isLoggedIn && !isAuthRoute) return AppConstants.routeLogin;
      if (isLoggedIn && isAuthRoute) return AppConstants.routeHome;
      return null;
    },
    routes: [
      // Splash & Onboarding
      GoRoute(
        path: AppConstants.routeSplash,
        name: 'splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppConstants.routeOnboarding,
        name: 'onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),

      // Auth
      GoRoute(
        path: AppConstants.routeLogin,
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppConstants.routeRegister,
        name: 'register',
        builder: (context, state) => const RegisterScreen(),
      ),

      // Main Shell with Bottom Navigation
      ShellRoute(
        builder: (context, state, child) => MainShellScreen(child: child),
        routes: [
          GoRoute(
            path: AppConstants.routeHome,
            name: 'home',
            builder: (context, state) => const HomeScreen(),
          ),
          GoRoute(
            path: AppConstants.routeSearch,
            name: 'search',
            builder: (context, state) => const SearchScreen(),
          ),
          GoRoute(
            path: AppConstants.routeCollection,
            name: 'collection',
            builder: (context, state) => const CollectionScreen(),
          ),
          GoRoute(
            path: AppConstants.routeGamification,
            name: 'gamification',
            builder: (context, state) => const GamificationScreen(),
          ),
          GoRoute(
            path: AppConstants.routeProfile,
            name: 'profile',
            builder: (context, state) => const ProfileScreen(),
          ),
        ],
      ),

      // Details
      GoRoute(
        path: '${AppConstants.routeDetails}/:id',
        name: 'details',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          final type = state.uri.queryParameters['type'] ?? 'movie';
          return DetailsScreen(contentId: id, contentType: type);
        },
      ),

      // Add to Collection
      GoRoute(
        path: AppConstants.routeAddToCollection,
        name: 'add-to-collection',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          final content = extra?['content'] as ContentEntity?;
          if (content == null) return const SizedBox.shrink();
          return AddToCollectionScreen(content: content);
        },
      ),

      // Gamification Sub-screens
      GoRoute(
        path: AppConstants.routeBadges,
        name: 'badges',
        builder: (context, state) => const BadgesScreen(),
      ),

      // Quiz
      GoRoute(
        path: '${AppConstants.routeQuiz}/:contentId',
        name: 'quiz',
        builder: (context, state) {
          final contentId = state.pathParameters['contentId']!;
          return QuizScreen(contentId: contentId);
        },
      ),

      // Profile Sub-screens
      GoRoute(
        path: AppConstants.routeDashboard,
        name: 'dashboard',
        builder: (context, state) => const DashboardScreen(),
      ),
      GoRoute(
        path: AppConstants.routeSettings,
        name: 'settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: AppConstants.routePremium,
        name: 'premium',
        builder: (context, state) => const PremiumScreen(),
      ),
    ],

    // Error page
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Text(
          'Page not found: ${state.uri.path}',
          style: const TextStyle(color: Colors.white),
        ),
      ),
    ),
  );
});

// Navigation helpers extension
extension GoRouterExtension on BuildContext {
  void goToHome() => GoRouter.of(this).go(AppConstants.routeHome);
  void goToCollection() => GoRouter.of(this).go(AppConstants.routeCollection);
  void goToGamification() =>
      GoRouter.of(this).go(AppConstants.routeGamification);
  void goToProfile() => GoRouter.of(this).go(AppConstants.routeProfile);
  void goToSearch() => GoRouter.of(this).push(AppConstants.routeSearch);
  void goToDetails(String id, {String type = 'movie'}) =>
      GoRouter.of(this).push('${AppConstants.routeDetails}/$id?type=$type');
  void goToAddToCollection({Map<String, dynamic>? extra}) =>
      GoRouter.of(this).push(AppConstants.routeAddToCollection, extra: extra);
  void goToBadges() => GoRouter.of(this).push(AppConstants.routeBadges);
  void goToQuiz(String contentId) =>
      GoRouter.of(this).push('${AppConstants.routeQuiz}/$contentId');
  void goToDashboard() => GoRouter.of(this).push(AppConstants.routeDashboard);
  void goToSettings() => GoRouter.of(this).push(AppConstants.routeSettings);
  void goToPremium() => GoRouter.of(this).push(AppConstants.routePremium);
  void goToLogin() => GoRouter.of(this).go(AppConstants.routeLogin);
  void goToRegister() => GoRouter.of(this).go(AppConstants.routeRegister);
  void goToOnboarding() => GoRouter.of(this).go(AppConstants.routeOnboarding);
  void goBack() => GoRouter.of(this).pop();
}
