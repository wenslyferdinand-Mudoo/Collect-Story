import 'package:dartz/dartz.dart';
import 'package:logger/logger.dart';

import '../../core/errors/failures.dart';
import '../../domain/entities/badge_entity.dart';
import '../../domain/repositories/gamification_repository.dart';
import '../datasources/remote/backend_api_service.dart';

/// Repository adapter for the Firebase-authenticated gamification API.
/// It intentionally contains no Firestore writes or client-side reward logic.
class GamificationRepositoryImpl implements GamificationRepository {
  GamificationRepositoryImpl({
    BackendApiService? api,
    Logger? logger,
  })  : _api = api ?? BackendApiService(),
        _logger = logger ?? Logger();

  final BackendApiService _api;
  final Logger _logger;

  @override
  Future<Either<Failure, Map<String, dynamic>>> getUserXp(String userId) async {
    try {
      final response = await _api.getGamificationStats();
      return Right(response.data ?? <String, dynamic>{});
    } catch (error) {
      _logger.e('Failed to load gamification stats: $error');
      return const Left(ServerFailure(message: 'Failed to get user XP'));
    }
  }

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

  List<BadgeEntity> _mapBadgeCatalogue(dynamic raw) {
    if (raw is! List) return const [];
    final badges = <BadgeEntity>[];
    for (final value in raw) {
      if (value is! Map<dynamic, dynamic>) continue;
      final id = value['id']?.toString();
      if (id == null) continue;
      final badge = BadgeEntity.getById(id);
      if (badge != null) badges.add(badge);
    }
    return badges;
  }

  List<BadgeEntity> _mapBadges(dynamic raw) {
    if (raw is! List) return const [];
    final result = <BadgeEntity>[];
    for (final value in raw) {
      if (value is! Map) continue;
      final map = Map<String, dynamic>.from(value);
      final id = (map['id'] ?? map['badge_id'])?.toString();
      if (id == null) continue;
      final badge = BadgeEntity.getById(id);
      if (badge == null) continue;
      final unlockedAt = DateTime.tryParse(map['unlockedAt']?.toString() ?? '');
      result.add(badge.copyWith(isUnlocked: true, unlockedAt: unlockedAt));
    }
    return result;
  }

  @override
  Future<Either<Failure, List<BadgeEntity>>> getAllBadges() async {
    try {
      final response = await _api.getAvailableBadges();
      return Right(_mapBadgeCatalogue(response.data?['badges']));
    } catch (error) {
      _logger.e('Failed to load badge catalogue: $error');
      return const Left(ServerFailure(message: 'Failed to get badges'));
    }
  }

  @override
  Future<Either<Failure, List<BadgeEntity>>> getUserBadges(String userId) async {
    try {
      final response = await _api.getUserBadges();
      return Right(_mapBadges(response.data?['badges']));
    } catch (error) {
      _logger.e('Failed to load user badges: $error');
      return const Left(ServerFailure(message: 'Failed to get user badges'));
    }
  }

  @override
  Future<Either<Failure, List<BadgeEntity>>> checkAndUnlockBadges(String userId) {
    // Unlock conditions are evaluated by the backend when a verified event is
    // committed. This method is read-only for backwards-compatible callers.
    return getUserBadges(userId);
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> getStreakInfo(String userId) async {
    try {
      final response = await _api.getStreakInfo();
      return Right(response.data ?? <String, dynamic>{});
    } catch (error) {
      _logger.e('Failed to load streak: $error');
      return const Left(ServerFailure(message: 'Failed to get streak'));
    }
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> updateStreak(String userId) async {
    try {
      final response = await _api.recordActivity();
      return Right(response.data ?? <String, dynamic>{});
    } catch (error) {
      _logger.e('Failed to record activity: $error');
      return const Left(ServerFailure(message: 'Failed to update streak'));
    }
  }

  @override
  Future<Either<Failure, void>> recordActivity(String userId) async {
    try {
      await _api.recordActivity();
      return const Right(null);
    } catch (error) {
      _logger.e('Failed to record activity: $error');
      return const Left(ServerFailure(message: 'Failed to record activity'));
    }
  }

  @override
  Future<Either<Failure, List<Map<String, dynamic>>>> getXpHistory({
    required String userId,
    int limit = 50,
  }) async {
    try {
      final response = await _api.getXpHistory(limit: limit);
      final events = response.data?['events'];
      if (events is! List) return const Right([]);
      return Right(events
          .whereType<Map<dynamic, dynamic>>()
          .map(Map<String, dynamic>.from)
          .toList(growable: false));
    } catch (error) {
      _logger.e('Failed to load XP history: $error');
      return const Left(ServerFailure(message: 'Failed to get XP history'));
    }
  }
}
