import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';

import '../../domain/entities/collection_item_entity.dart';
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
import '../../features/media/presentation/screens/media_details_screen.dart';
import '../../features/gamification/presentation/screens/badges_screen.dart';
import '../../features/gamification/presentation/screens/gamification_screen.dart';
import '../../features/gamification/presentation/screens/quiz_hub_screen.dart';
import '../../features/gamification/presentation/screens/quiz_screen.dart';
import '../../features/profile/presentation/screens/dashboard_screen.dart';
import '../../features/profile/presentation/screens/edit_profile_screen.dart';
import '../../features/profile/presentation/screens/premium_screen.dart';
import '../../features/profile/presentation/screens/profile_screen.dart';
import '../../features/profile/presentation/screens/settings_screen.dart';
import '../../features/profile/presentation/screens/sub/language_settings_screen.dart';
import '../../features/profile/presentation/screens/sub/notifications_settings_screen.dart';
import '../../features/profile/presentation/screens/sub/privacy_settings_screen.dart';
import '../../features/shell/presentation/screens/main_shell_screen.dart';
import '../constants/app_constants.dart';
import '../theme/app_theme.dart';
import 'router_providers.dart';

/// Single source of truth for navigation. Listens to:
///   - [authProvider]       (auth state machine: initial/loading/auth/unauth/error)
///   - [splashCompletedProvider] (splash animation finished)
///
/// All navigation decisions live here. Screens (Splash, Login, Register)
/// never call `context.go()` to change auth-related routes — that would
/// race with the redirect and cause loops/black screens.
class _RouterNotifier extends ChangeNotifier {
  _RouterNotifier(this._ref) {
    _ref
      ..listen<AuthState>(authProvider, (prev, next) {
        _logger.d('[Router] auth: ${prev?.status} → ${next.status}');
        notifyListeners();
      })
      ..listen<bool>(splashCompletedProvider, (_, completed) {
        _logger.d('[Router] splashCompleted = $completed');
        notifyListeners();
      });
  }

  final Ref _ref;
  final Logger _logger = Logger();

  String? redirect(BuildContext context, GoRouterState state) {
    final auth = _ref.read(authProvider);
    final splashCompleted = _ref.read(splashCompletedProvider);
    final hasSeenOnboarding = _ref.read(hasSeenOnboardingProvider);
    final path = state.matchedLocation;

    final isSplash = path == AppConstants.routeSplash;
    final isOnboarding = path == AppConstants.routeOnboarding;
    final isLogin = path == AppConstants.routeLogin;
    final isRegister = path == AppConstants.routeRegister;
    final isAuthRoute = isLogin || isRegister;

    _logger.d('[Router] redirect path=$path '
        'auth=${auth.status} splash=$splashCompleted onboarded=$hasSeenOnboarding');

    // ── Phase 1: Wait for Firebase first event AND splash animation ─────────
    // Both gates must be open before any auth-driven redirect happens.
    if (auth.isInitial || !splashCompleted) {
      return isSplash ? null : AppConstants.routeSplash;
    }

    // ── Phase 2: An auth operation is mid-flight ────────────────────────────
    // Don't redirect — let the screen show its loading indicator.
    if (auth.isLoading) return null;

    // ── Phase 3: Authenticated user ─────────────────────────────────────────
    if (auth.isAuthenticated) {
      if (isSplash || isOnboarding || isAuthRoute) {
        _logger.i('[Router] authenticated → routeHome');
        return AppConstants.routeHome;
      }
      return null;
    }

    // ── Phase 4: Unauthenticated (incl. error state) ────────────────────────
    if (isSplash) {
      final dest = hasSeenOnboarding
          ? AppConstants.routeLogin
          : AppConstants.routeOnboarding;
      _logger.i('[Router] unauth from splash → $dest');
      return dest;
    }
    if (isOnboarding || isAuthRoute) return null;

    _logger.i('[Router] unauth on protected route → routeLogin');
    return AppConstants.routeLogin;
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final notifier = _RouterNotifier(ref);

  return GoRouter(
    initialLocation: AppConstants.routeSplash,
    refreshListenable: notifier,
    redirect: notifier.redirect,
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
            builder: (context, state) {
              final type = state.uri.queryParameters['type'];
              return SearchScreen(
                key: ValueKey(type ?? 'movie'),
                initialType: type,
              );
            },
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

      // Details (legacy route, kept for backward compatibility)
      GoRoute(
        path: '${AppConstants.routeDetails}/:id',
        name: 'details',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          final type = state.uri.queryParameters['type'] ?? 'movie';
          return DetailsScreen(contentId: id, contentType: type);
        },
      ),

      // Media Details (production route)
      GoRoute(
        path: '${AppConstants.routeMedia}/:type/:id',
        name: 'media-details',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          final type = state.pathParameters['type'] ?? 'movie';
          return MediaDetailsScreen(contentId: id, contentType: type);
        },
      ),

      // Add to Collection
      GoRoute(
        path: AppConstants.routeAddToCollection,
        name: 'add-to-collection',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          final content = extra?['content'] as ContentEntity?;
          if (content == null) {
            return Scaffold(
              backgroundColor: context.palette.background,
              body: Center(
                child: Text(
                  'Contenu introuvable',
                  style: TextStyle(color: context.palette.textPrimary),
                ),
              ),
            );
          }
          return AddToCollectionScreen(
            content: content,
            existingItem: extra?['existingItem'] as CollectionItemEntity?,
          );
        },
      ),

      // Gamification Sub-screens
      GoRoute(
        path: AppConstants.routeBadges,
        name: 'badges',
        builder: (context, state) => const BadgesScreen(),
      ),

      // Quiz Studio (hub) + Quiz
      GoRoute(
        path: AppConstants.routeQuiz,
        name: 'quiz-hub',
        builder: (context, state) => const QuizHubScreen(),
      ),
      GoRoute(
        path: '${AppConstants.routeQuiz}/:contentId',
        name: 'quiz',
        builder: (context, state) {
          final contentId = state.pathParameters['contentId']!;
          final quiz = state.extra is Map<String, dynamic>
              ? state.extra as Map<String, dynamic>
              : null;
          return QuizScreen(contentId: contentId, quiz: quiz, contentType: state.uri.queryParameters['type']);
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
        path: AppConstants.routeSettingsNotifications,
        name: 'settings-notifications',
        builder: (context, state) => const NotificationsSettingsScreen(),
      ),
      GoRoute(
        path: AppConstants.routeSettingsPrivacy,
        name: 'settings-privacy',
        builder: (context, state) => const PrivacySettingsScreen(),
      ),
      GoRoute(
        path: AppConstants.routeSettingsLanguage,
        name: 'settings-language',
        builder: (context, state) => const LanguageSettingsScreen(),
      ),
      GoRoute(
        path: AppConstants.routeEditProfile,
        name: 'edit-profile',
        builder: (context, state) => const EditProfileScreen(),
      ),
      GoRoute(
        path: AppConstants.routePremium,
        name: 'premium',
        builder: (context, state) => const PremiumScreen(),
      ),
    ],

    // Error page
    errorBuilder: (context, state) => Scaffold(
      backgroundColor: context.palette.background,
      body: Center(
        child: Text(
          'Page introuvable: ${state.uri.path}',
          style: TextStyle(color: context.palette.textPrimary),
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
  void goToQuizHub() => GoRouter.of(this).push(AppConstants.routeQuiz);
  void goToQuiz(String contentId, {Map<String, dynamic>? quiz}) =>
      GoRouter.of(this).push('${AppConstants.routeQuiz}/$contentId',
          extra: quiz);
  void goToDashboard() => GoRouter.of(this).push(AppConstants.routeDashboard);
  void goToSettings() => GoRouter.of(this).push(AppConstants.routeSettings);
  void goToPremium() => GoRouter.of(this).push(AppConstants.routePremium);
  void goToLogin() => GoRouter.of(this).go(AppConstants.routeLogin);
  void goToRegister() => GoRouter.of(this).go(AppConstants.routeRegister);
  void goToOnboarding() => GoRouter.of(this).go(AppConstants.routeOnboarding);
  void goBack() => GoRouter.of(this).pop();
}
