import 'package:logger/logger.dart';

import '../../core/constants/app_constants.dart';
import '../../domain/entities/user_entity.dart';
import '../datasources/remote/backend_api_service.dart';
import '../datasources/remote/firestore_user_service.dart'
    show StreakDelta, XpDelta;

/// Centralized rule engine that turns "user activity events" into XP, streak
/// and badge unlocks by calling the server-authoritative FastAPI endpoints.
///
/// The backend owns the canonical gamification state (users/{uid}). This class
/// decides *when* actions are triggered and sends the appropriate events to the
/// backend, which then applies atomic Firestore transactions.
class GamificationEngine {
  GamificationEngine({
    BackendApiService? api,
    Logger? logger,
  })  : _api = api ?? BackendApiService(),
        _logger = logger ?? Logger();

  final BackendApiService _api;
  final Logger _logger;

  // ── Sources of XP (mirrors backend XP_* env vars) ─────────────────────
  static const _xpAddItem = AppConstants.xpPerMovie; // 10
  static const _xpAddAnime = AppConstants.xpPerAnime; // 12
  static const _xpReview = AppConstants.xpPerReview; // 8
  static const _xpMemoryTag = AppConstants.xpPerMemoryTag; // 7
  static const _xpQuizCorrect = 50;
  static const _xpQuizPerfect = 100;

  /// Called when the user opens the app for the day.
  /// Records activity on the backend and triggers streak-based badge unlocks.
  Future<StreakDelta?> onAppOpened(UserEntity user) async {
    try {
      final response = await _api.recordActivity();
      final data = response.data;
      if (data == null) return null;

      final delta = StreakDelta(
        previousStreak: (data['previous_streak'] as num?)?.toInt() ?? 0,
        newStreak: (data['new_streak'] as num?)?.toInt() ?? 0,
        longestStreak: (data['longest_streak'] as num?)?.toInt() ?? 0,
        countedToday: data['counted_today'] as bool? ?? true,
      );

      if (delta.extended) {
        await _checkStreakBadges(user.id, delta.newStreak);
      }
      return delta;
    } catch (e) {
      _logger.w('[GamificationEngine] onAppOpened failed: $e');
      return null;
    }
  }

  /// Called when the user adds a content (movie/series/anime/manga) to their
  /// collection. Awards XP on the backend and evaluates count-based badge
  /// unlocks based on the projected post-add user snapshot.
  ///
  /// Returns the XP delta so the UI can play a level-up animation.
  ///
  /// When [awardBaseXp] is `false` (e.g. the backend collection endpoint
  /// already awarded base XP), only review and memory-tag bonuses are granted.
  Future<XpDelta?> onContentAdded({
    required UserEntity user,
    required String contentType,
    bool hasReview = false,
    bool hasMemoryTag = false,
    bool awardBaseXp = true,
  }) async {
    try {
      // 1) XP — all mutations go through the backend.
      var xp = 0;
      if (awardBaseXp) {
        xp += contentType == AppConstants.typeAnime ? _xpAddAnime : _xpAddItem;
      }
      if (hasReview) xp += _xpReview;
      if (hasMemoryTag) xp += _xpMemoryTag;

      XpDelta? delta;
      if (xp > 0) {
        final response = await _api.awardXp(
          amount: xp,
          source: 'content_added:$contentType',
        );
        final data = response.data;
        if (data != null) {
          delta = XpDelta(
            previousXp: (data['previous_xp'] as num?)?.toInt() ?? 0,
            newXp: (data['new_xp'] as num?)?.toInt() ?? 0,
            previousLevel: (data['previous_level'] as num?)?.toInt() ?? 1,
            newLevel: (data['new_level'] as num?)?.toInt() ?? 1,
            source: 'content_added:$contentType',
          );
        }
      }

      // 2) Badges (counts include the freshly added item).
      final newTotal = user.totalItems + 1;
      final newMovies = contentType == AppConstants.typeMovie
          ? user.totalMovies + 1
          : user.totalMovies;
      final newAnime = contentType == AppConstants.typeAnime
          ? user.totalAnime + 1
          : user.totalAnime;
      final newSeries =
          (contentType == AppConstants.typeSeries || contentType == 'tv')
              ? user.totalSeries + 1
              : user.totalSeries;

      await _evaluateCountBadges(
        uid: user.id,
        totalItems: newTotal,
        movies: newMovies,
        anime: newAnime,
        series: newSeries,
        hasReview: hasReview,
        hasMemoryTag: hasMemoryTag,
      );

      // 3) Level-based badges
      if (delta != null && delta.leveledUp) {
        await _checkLevelBadges(user.id, delta.newLevel);
      }
      return delta;
    } catch (e) {
      _logger.w('[GamificationEngine] onContentAdded failed: $e');
      return null;
    }
  }

  /// Called after the user finishes a quiz.
  Future<XpDelta?> onQuizCompleted({
    required String uid,
    required int correctAnswers,
    required int totalQuestions,
  }) async {
    if (totalQuestions <= 0) return null;
    final perfect = correctAnswers == totalQuestions;
    final xp = correctAnswers * _xpQuizCorrect + (perfect ? _xpQuizPerfect : 0);
    if (xp <= 0) return null;
    try {
      final response = await _api.awardXp(amount: xp, source: 'quiz');
      final data = response.data;
      XpDelta? delta;
      if (data != null) {
        delta = XpDelta(
          previousXp: (data['previous_xp'] as num?)?.toInt() ?? 0,
          newXp: (data['new_xp'] as num?)?.toInt() ?? 0,
          previousLevel: (data['previous_level'] as num?)?.toInt() ?? 1,
          newLevel: (data['new_level'] as num?)?.toInt() ?? 1,
          source: 'quiz',
        );
      }
      if (perfect) {
        await _api.awardBadge(badgeId: 'quiz_wizard');
      }
      return delta;
    } catch (e) {
      _logger.w('[GamificationEngine] onQuizCompleted failed: $e');
      return null;
    }
  }

  // ── Internal helpers ──────────────────────────────────────────────────

  Future<void> _checkStreakBadges(String uid, int streak) async {
    if (streak >= 7) await _api.awardBadge(badgeId: 'streak_7');
    if (streak >= 30) await _api.awardBadge(badgeId: 'consistency_master');
    if (streak >= 365) await _api.awardBadge(badgeId: 'streak_365');
  }

  Future<void> _checkLevelBadges(String uid, int level) async {
    if (level >= 20) await _api.awardBadge(badgeId: 'level_20');
    if (level >= 50) await _api.awardBadge(badgeId: 'level_50');
  }

  Future<void> _evaluateCountBadges({
    required String uid,
    required int totalItems,
    required int movies,
    required int anime,
    required int series,
    required bool hasReview,
    required bool hasMemoryTag,
  }) async {
    final badges = <String>[
      if (totalItems >= 1) 'first_watch',
      if (movies >= 5) 'cinema_explorer',
      if (anime >= 1) 'anime_starter',
      if (totalItems >= 100) '100_collection_club',
      if (totalItems >= 500) '500_collection_club',
      if (totalItems >= 1000) 'legendary_collector',
      if (hasReview) 'critic',
      if (hasMemoryTag) 'memory_builder',
    ];

    await Future.wait(
      badges.map((id) => _api.awardBadge(badgeId: id)),
      eagerError: false,
    );
  }
}
