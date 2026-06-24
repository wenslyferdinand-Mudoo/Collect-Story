import 'package:logger/logger.dart';

import '../../core/constants/app_constants.dart';
import '../../domain/entities/badge_entity.dart';
import '../../domain/entities/user_entity.dart';
import '../datasources/remote/firestore_user_service.dart';

/// Centralized rule engine that turns "user activity events" into XP, badge
/// unlocks and streak updates persisted in Firestore.
///
/// All gamification mutations go through this service so the rules stay in
/// one place and Firestore writes are batched/atomic.
class GamificationEngine {
  GamificationEngine({
    FirestoreUserService? firestore,
    Logger? logger,
  })  : _fs = firestore ?? FirestoreUserService(),
        _logger = logger ?? Logger();

  final FirestoreUserService _fs;
  final Logger _logger;

  // ── Sources of XP (mirrors backend XP_* env vars) ─────────────────────
  static const _xpAddItem = AppConstants.xpPerMovie; // 10
  static const _xpAddAnime = AppConstants.xpPerAnime; // 12
  static const _xpReview = AppConstants.xpPerReview; // 8
  static const _xpMemoryTag = AppConstants.xpPerMemoryTag; // 7
  static const _xpQuizCorrect = 50;
  static const _xpQuizPerfect = 100;

  /// Called when the user opens the app for the day.
  /// Updates the streak and triggers streak-based badge unlocks.
  Future<StreakDelta?> onAppOpened(UserEntity user) async {
    try {
      final delta = await _fs.recordActivity(user.id);
      if (delta.extended) {
        await _checkStreakBadges(user.id, delta.newStreak);
      }
      return delta;
    } catch (e) {
      _logger.w('[GamificationEngine] onAppOpened failed: $e');
      return null;
    }
  }

  /// Called when the user adds a content (movie/series/anime/manga) to
  /// their collection. Awards XP, increments per-type counter, and
  /// evaluates count-based badge unlocks based on the resulting [user]
  /// snapshot (the caller passes the **post-update** user — typically the
  /// live entity from authProvider after the write has been mirrored).
  ///
  /// Returns the XP delta so the UI can play a level-up animation.
  ///
  /// When [awardBaseXp] is `false` (e.g. the backend collection endpoint
  /// already awarded base XP), only review and memory-tag bonuses are
  /// granted.
  Future<XpDelta?> onContentAdded({
    required UserEntity user,
    required String contentType,
    bool hasReview = false,
    bool hasMemoryTag = false,
    bool awardBaseXp = true,
  }) async {
    try {
      // 1) per-type counter
      await _fs.incrementContentCount(user.id, contentType);

      // 2) XP
      var xp = 0;
      if (awardBaseXp) {
        xp += contentType == AppConstants.typeAnime ? _xpAddAnime : _xpAddItem;
      }
      if (hasReview) xp += _xpReview;
      if (hasMemoryTag) xp += _xpMemoryTag;
      XpDelta? delta;
      if (xp > 0) {
        delta = await _fs.incrementXp(
          user.id,
          xp,
          source: 'content_added:$contentType',
        );
      }

      // 3) Badges (counts include the freshly added item).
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

      // 4) Level-based badges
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
      final delta = await _fs.incrementXp(uid, xp, source: 'quiz');
      if (perfect) {
        await _fs.unlockBadge(uid, _badgeMap('quiz_wizard'));
      }
      return delta;
    } catch (e) {
      _logger.w('[GamificationEngine] onQuizCompleted failed: $e');
      return null;
    }
  }

  // ── Internal helpers ──────────────────────────────────────────────────

  Future<void> _checkStreakBadges(String uid, int streak) async {
    if (streak >= 7) await _fs.unlockBadge(uid, _badgeMap('streak_7'));
    if (streak >= 30) {
      await _fs.unlockBadge(uid, _badgeMap('consistency_master'));
    }
    if (streak >= 365) await _fs.unlockBadge(uid, _badgeMap('streak_365'));
  }

  Future<void> _checkLevelBadges(String uid, int level) async {
    if (level >= 20) await _fs.unlockBadge(uid, _badgeMap('level_20'));
    if (level >= 50) await _fs.unlockBadge(uid, _badgeMap('level_50'));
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
    if (totalItems >= 1) await _fs.unlockBadge(uid, _badgeMap('first_watch'));
    if (movies >= 5) await _fs.unlockBadge(uid, _badgeMap('cinema_explorer'));
    if (anime >= 1) await _fs.unlockBadge(uid, _badgeMap('anime_starter'));
    if (totalItems >= 100) {
      await _fs.unlockBadge(uid, _badgeMap('100_collection_club'));
    }
    if (totalItems >= 500) {
      await _fs.unlockBadge(uid, _badgeMap('500_collection_club'));
    }
    if (totalItems >= 1000) {
      await _fs.unlockBadge(uid, _badgeMap('legendary_collector'));
    }
    if (hasReview) await _fs.unlockBadge(uid, _badgeMap('critic'));
    if (hasMemoryTag) await _fs.unlockBadge(uid, _badgeMap('memory_builder'));
  }

  /// Convert a predefined [BadgeEntity] (lookup by id) into the JSON shape
  /// stored in Firestore. Falls back to a minimal map if the id is unknown.
  Map<String, dynamic> _badgeMap(String id) {
    final entity = BadgeEntity.getById(id);
    if (entity == null) return {'id': id};
    return {
      'id': entity.id,
      'name': entity.name,
      'description': entity.description,
      'iconPath': entity.iconPath,
      'rarity': entity.rarity.name,
      if (entity.xpBonus != null) 'xpBonus': entity.xpBonus,
    };
  }
}
