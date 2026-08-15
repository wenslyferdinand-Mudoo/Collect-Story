import 'package:dartz/dartz.dart';
import 'package:logger/logger.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/failures.dart';
import '../../data/datasources/remote/backend_api_service.dart';
import '../../domain/entities/badge_entity.dart';
import '../../domain/repositories/gamification_repository.dart';

/// Implementation of [GamificationRepository] backed by the FastAPI server.
///
/// Uses the canonical data model shared with the backend:
/// - `totalXp` / `total_xp`
/// - `currentLevel` / `current_level`
/// - `levelTitle`
/// - `currentStreak`, `longestStreak`, `lastActivityDate`
/// - `badges` as a list of maps `{id, awardedAt}`
///
/// XP formula: XP(n) = 100 × n^1.5 (mirrors backend and Flutter engine).
class GamificationRepositoryImpl implements GamificationRepository {

  GamificationRepositoryImpl({
    BackendApiService? backendApi,
    Logger? logger,
  })  : _backendApi = backendApi ?? BackendApiService(),
        _logger = logger ?? Logger();
  final BackendApiService _backendApi;
  final Logger _logger;

  // ====================
  // XP / Level
  // ====================

  @override
  Future<Either<Failure, Map<String, dynamic>>> getUserXp(String userId) async {
    try {
      final response = await _backendApi.getGamificationStats();
      final data = response.data ?? {};

      final totalXp = _readInt(data, ['totalXp', 'total_xp']) ?? 0;
      final currentLevel = _readInt(data, ['currentLevel', 'current_level']) ?? 1;

      return Right({
        'totalXp': totalXp,
        'currentLevel': currentLevel,
        'levelTitle': data['levelTitle'] ?? getLevelTitle(currentLevel),
        'nextLevelXp': calculateXpForLevel(currentLevel),
      });
    } catch (e) {
      _logger.e('Error getting user XP: $e');
      return const Left(ServerFailure(message: 'Failed to get user XP'));
    }
  }

  @override
  Future<Either<Failure, int>> addXp({
    required String userId,
    required int amount,
    required String source,
    String? sourceId,
  }) async {
    try {
      final response = await _backendApi.awardXp(
        amount: amount,
        source: source,
      );
      final data = response.data ?? {};
      final newXp = _readInt(data, ['newXp', 'new_xp']);
      return Right(newXp ?? amount);
    } catch (e) {
      _logger.e('Error adding XP: $e');
      return const Left(ServerFailure(message: 'Failed to add XP'));
    }
  }

  @override
  int calculateXpForLevel(int level) => AppConstants.calculateXpForLevel(level);

  @override
  String getLevelTitle(int level) {
    if (level >= 50) return 'Immortel du Cinéma';
    if (level >= 30) return 'Ultimate Collector';
    if (level >= 25) return 'Cinema Legend';
    if (level >= 20) return 'Master Collector';
    if (level >= 15) return 'Series Master';
    if (level >= 10) return 'Movie Archivist';
    if (level >= 5) return 'Cinema Explorer';
    return 'Beginner Watcher';
  }

  // ====================
  // Badges
  // ====================

  @override
  Future<Either<Failure, List<BadgeEntity>>> getAllBadges() async {
    try {
      return const Right(BadgeEntity.predefinedBadges);
    } catch (e) {
      _logger.e('Error getting all badges: $e');
      return const Left(UnknownFailure(message: 'Failed to get badges'));
    }
  }

  @override
  Future<Either<Failure, List<BadgeEntity>>> getUserBadges(
      String userId,) async {
    try {
      final response = await _backendApi.getUserBadges();
      final data = response.data ?? {};
      final rawBadges = data['badges'] ?? [];
      final ids = _extractBadgeIds(rawBadges);

      final badges = BadgeEntity.predefinedBadges
          .where((badge) => ids.contains(badge.id))
          .map((badge) => badge.copyWith(isUnlocked: true))
          .toList();

      return Right(badges);
    } catch (e) {
      _logger.e('Error getting user badges: $e');
      return const Left(ServerFailure(message: 'Failed to get user badges'));
    }
  }

  @override
  Future<Either<Failure, List<BadgeEntity>>> checkAndUnlockBadges(
      String userId,) async {
    try {
      final statsResult = await getUserXp(userId);
      final stats = statsResult.getOrElse(() => {'totalXp': 0, 'currentLevel': 1});
      final totalXp = (stats['totalXp'] as num?)?.toInt() ?? 0;
      final currentLevel = (stats['currentLevel'] as num?)?.toInt() ?? 1;

      final streakResult = await getStreakInfo(userId);
      final streak = streakResult.getOrElse(() => {'currentStreak': 0});
      final currentStreak = (streak['currentStreak'] as num?)?.toInt() ?? 0;

      final existingBadgesResult = await getUserBadges(userId);
      final existingIds = existingBadgesResult
          .getOrElse(() => [])
          .map((b) => b.id)
          .toSet();

      final newlyUnlocked = <BadgeEntity>[];

      Future<void> tryUnlock(String id, bool condition) async {
        if (!condition || existingIds.contains(id)) return;
        final badge = BadgeEntity.getById(id);
        if (badge == null) return;

        final result = await unlockBadge(userId: userId, badgeId: id);
        result.fold(
          (failure) => _logger.w('Failed to unlock badge $id: ${failure.message}'),
          newlyUnlocked.add,
        );
      }

      await tryUnlock('first_watch', totalXp > 0);
      await tryUnlock('streak_7', currentStreak >= 7);
      await tryUnlock('consistency_master', currentStreak >= 30);
      await tryUnlock('streak_365', currentStreak >= 365);
      await tryUnlock('level_20', currentLevel >= 20);
      await tryUnlock('level_50', currentLevel >= 50);

      return Right(newlyUnlocked);
    } catch (e) {
      _logger.e('Error checking and unlocking badges: $e');
      return const Left(ServerFailure(message: 'Failed to check badges'));
    }
  }

  @override
  Future<Either<Failure, BadgeEntity>> unlockBadge({
    required String userId,
    required String badgeId,
  }) async {
    try {
      final badge = BadgeEntity.getById(badgeId);
      if (badge == null) {
        return const Left(
          ValidationFailure(message: 'Badge not found', errors: {}),
        );
      }

      await _backendApi.awardBadge(badgeId: badgeId);
      _logger.i('Badge unlocked: $badgeId for user: $userId');
      return Right(badge.copyWith(isUnlocked: true));
    } catch (e) {
      _logger.e('Error unlocking badge: $e');
      return const Left(ServerFailure(message: 'Failed to unlock badge'));
    }
  }

  // ====================
  // Streaks
  // ====================

  @override
  Future<Either<Failure, Map<String, dynamic>>> getStreakInfo(
      String userId,) async {
    try {
      final response = await _backendApi.getStreakInfo();
      final data = response.data ?? {};

      return Right({
        'currentStreak': _readInt(data, ['currentStreak', 'current_streak']) ?? 0,
        'longestStreak': _readInt(data, ['longestStreak', 'longest_streak']) ?? 0,
        'lastActivityDate': data['lastActivityDate'] ?? data['last_activity_date'],
      });
    } catch (e) {
      _logger.e('Error getting streak info: $e');
      return const Left(ServerFailure(message: 'Failed to get streak info'));
    }
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> updateStreak(
      String userId,) async {
    try {
      final response = await _backendApi.recordActivity();
      final data = response.data ?? {};

      return Right({
        'currentStreak': _readInt(data, ['currentStreak', 'new_streak', 'current_streak']) ?? 0,
        'longestStreak': _readInt(data, ['longestStreak', 'longest_streak']) ?? 0,
        'countedToday': (data['countedToday'] ?? data['counted_today']) == true,
      });
    } catch (e) {
      _logger.e('Error updating streak: $e');
      return const Left(ServerFailure(message: 'Failed to update streak'));
    }
  }

  @override
  Future<Either<Failure, void>> recordActivity(String userId) async {
    final result = await updateStreak(userId);
    return result.fold(Left.new, (_) => const Right(null));
  }

  // ====================
  // Leaderboard
  // ====================

  @override
  Future<Either<Failure, List<Map<String, dynamic>>>> getLeaderboard({
    int limit = 10,
    String? timeRange,
  }) async {
    try {
      final response = await _backendApi.getLeaderboard();
      final data = response.data ?? {};
      final entries = data['entries'] ?? data['leaderboard'] ?? [];
      if (entries is! List) return const Right([]);

      final leaderboard = entries.whereType<Map<String, dynamic>>().map((entry) {
        return {
          'userId': entry['user_id'] ?? entry['userId'] ?? entry['id'] ?? '',
          'displayName': entry['display_name'] ??
              entry['displayName'] ??
              'Anonymous',
          'photoUrl': entry['photo_url'] ?? entry['photoUrl'],
          'totalXp': _readNum(entry, ['total_xp', 'totalXp', 'xp']) ?? 0,
          'currentLevel': _readNum(entry, ['current_level', 'currentLevel', 'level']) ?? 1,
        };
      }).toList();

      return Right(leaderboard);
    } catch (e) {
      _logger.e('Error getting leaderboard: $e');
      return const Left(ServerFailure(message: 'Failed to get leaderboard'));
    }
  }

  // ====================
  // XP History
  // ====================

  @override
  Future<Either<Failure, List<Map<String, dynamic>>>> getXpHistory({
    required String userId,
    int limit = 50,
  }) async {
    // No backend endpoint exists yet for XP history. Return empty.
    return const Right([]);
  }

  // ====================
  // Helpers
  // ====================

  static int? _readInt(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      final value = data[key];
      if (value is num) return value.toInt();
      if (value is String) return int.tryParse(value);
    }
    return null;
  }

  static num? _readNum(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      final value = data[key];
      if (value is num) return value;
      if (value is String) return num.tryParse(value);
    }
    return null;
  }

  static Set<String> _extractBadgeIds(dynamic raw) {
    final ids = <String>{};
    if (raw is! List) return ids;

    for (final item in raw) {
      if (item is String) {
        ids.add(item);
      } else if (item is Map<String, dynamic>) {
        final id = item['id'] ?? item['badge_id'] ?? item['badgeId'];
        if (id != null) ids.add(id.toString());
      }
    }
    return ids;
  }
}
