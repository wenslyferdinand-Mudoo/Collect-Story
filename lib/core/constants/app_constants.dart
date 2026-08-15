import 'env_config.dart';

/// Application Constants
///
/// IMPORTANT: API keys and sensitive configuration are stored in
/// environment variables (see .env file), NOT hardcoded here.
/// Use [EnvConfig] class to access secure configuration.
class AppConstants {
  AppConstants._();

  // App Info
  static const String appName = 'Collect Story';
  static const String tagline = 'Le cerveau de ta vie cinématographique';
  static const String version = '1.0.0';
  static const String supportEmail = 'support@collectstory.app';
  static const String privacyPolicyUrl = 'https://collectstory.app/privacy';
  static const String termsUrl = 'https://collectstory.app/terms';

  // API Keys - Use EnvConfig for secure access
  /// Get TMDb API key from environment variables
  /// See: EnvConfig.tmdbApiKey
  static String get tmdbApiKey => EnvConfig.tmdbApiKey;

  /// Get AniList Client ID from environment variables
  /// See: EnvConfig.anilistClientId
  static String get anilistClientId => EnvConfig.anilistClientId;

  /// FastAPI Backend Base URL
  static String get fastApiBaseUrl => EnvConfig.fastApiBaseUrl;

  // API Endpoints
  static const String tmdbBaseUrl = 'https://api.themoviedb.org/3';
  static const String tmdbImageBaseUrl = 'https://image.tmdb.org/t/p';
  static const String anilistBaseUrl = 'https://graphql.anilist.co';

  // Image Sizes
  static const String posterSizeW342 = 'w342';
  static const String posterSizeW500 = 'w500';
  static const String posterSizeOriginal = 'original';
  static const String backdropSizeW780 = 'w780';
  static const String backdropSizeOriginal = 'original';

  // Pagination
  static const int defaultPageSize = 20;
  static const int maxPageSize = 50;

  // Cache
  static const Duration cacheDuration = Duration(hours: 24);
  static const Duration searchCacheDuration = Duration(minutes: 30);

  // Gamification
  static const int xpPerMovie = 10;
  static const int xpPerAnime = 12;
  static const int xpPerReview = 8;
  static const int xpPerMemoryTag = 7;
  static const double streakMultiplier = 1.5;

  // XP Formula: XP(n) = 100 × n^1.5
  static int calculateXpForLevel(int level) {
    return (100 * level * 1.5).round();
  }

  // Level Titles
  static const Map<int, String> levelTitles = {
    1: 'Beginner Watcher',
    5: 'Cinema Explorer',
    10: 'Movie Archivist',
    15: 'Series Master',
    20: 'Master Collector',
    25: 'Cinema Legend',
    30: 'Ultimate Collector',
  };

  // Memory Tags
  static const List<String> memoryTags = [
    'enfance',
    'adolescence',
    'adulte',
    'récemment',
    'plus jeune âge',
  ];

  // Rating Options
  static const List<String> ratingOptions = [
    'aimé',
    'adoré',
    'détesté',
  ];

  // Recommendation Options
  static const List<String> recommendationOptions = [
    'à conseiller',
    'pour amis',
    'pour enfants',
    'privé',
  ];

  // Content Types
  static const String typeMovie = 'movie';
  static const String typeSeries = 'series';
  static const String typeAnime = 'anime';
  static const String typeManga = 'manga';
  static const String typeComic = 'comic';

  // Routes
  static const String routeSplash = '/';
  static const String routeOnboarding = '/onboarding';
  static const String routeLogin = '/login';
  static const String routeRegister = '/register';
  static const String routeHome = '/home';
  static const String routeSearch = '/search';
  static const String routeDetails = '/details';
  static const String routeMedia = '/media';
  static const String routeCollection = '/collection';
  static const String routeAddToCollection = '/add-to-collection';
  static const String routeGamification = '/gamification';
  static const String routeBadges = '/badges';
  static const String routeQuiz = '/quiz';
  static const String routeDashboard = '/dashboard';
  static const String routeLifetimeDashboard = '/lifetime-dashboard';
  static const String routeProfile = '/profile';
  static const String routeEditProfile = '/profile/edit';
  static const String routeSettings = '/settings';
  static const String routeSettingsNotifications = '/settings/notifications';
  static const String routeSettingsPrivacy = '/settings/privacy';
  static const String routeSettingsLanguage = '/settings/language';
  static const String routePremium = '/premium';

  // Premium Limits
  static const int freeCollectionLimit = 50;
  static const int freeStatsHistory = 30; // days
}
