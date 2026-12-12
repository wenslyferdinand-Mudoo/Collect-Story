import 'package:dartz/dartz.dart';

import '../../core/errors/failures.dart';
import '../entities/badge_entity.dart';

/// Read and request activity through the authenticated backend.
///
/// No client API accepts an XP amount or a badge ID for mutation.
abstract class GamificationRepository {
  Future<Either<Failure, Map<String, dynamic>>> getUserXp(String userId);

  String getLevelTitle(int level);

  Future<Either<Failure, List<BadgeEntity>>> getAllBadges();

  Future<Either<Failure, List<BadgeEntity>>> getUserBadges(String userId);

  /// Returns badges already unlocked by the server; it does not unlock them.
  Future<Either<Failure, List<BadgeEntity>>> checkAndUnlockBadges(String userId);

  Future<Either<Failure, Map<String, dynamic>>> getStreakInfo(String userId);

  Future<Either<Failure, Map<String, dynamic>>> updateStreak(String userId);

  Future<Either<Failure, void>> recordActivity(String userId);

  Future<Either<Failure, List<Map<String, dynamic>>>> getXpHistory({
    required String userId,
    int limit = 50,
  });
}
