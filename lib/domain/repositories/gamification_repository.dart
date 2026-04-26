import 'package:dartz/dartz.dart';

import '../../core/errors/failures.dart';
import '../entities/badge_entity.dart';

abstract class GamificationRepository {
  /// Get user XP and level
  Future<Either<Failure, Map<String, dynamic>>> getUserXp(String userId);
  
  /// Add XP to user
  Future<Either<Failure, int>> addXp({
    required String userId,
    required int amount,
    required String source,
    String? sourceId,
  });
  
  /// Calculate XP for next level
  int calculateXpForLevel(int level);
  
  /// Get level title
  String getLevelTitle(int level);
  
  /// Get all badges
  Future<Either<Failure, List<BadgeEntity>>> getAllBadges();
  
  /// Get user badges
  Future<Either<Failure, List<BadgeEntity>>> getUserBadges(String userId);
  
  /// Check and unlock badges
  Future<Either<Failure, List<BadgeEntity>>> checkAndUnlockBadges(String userId);
  
  /// Unlock specific badge
  Future<Either<Failure, BadgeEntity>> unlockBadge({
    required String userId,
    required String badgeId,
  });
  
  /// Get streak info
  Future<Either<Failure, Map<String, dynamic>>> getStreakInfo(String userId);
  
  /// Update streak
  Future<Either<Failure, Map<String, dynamic>>> updateStreak(String userId);
  
  /// Get leaderboard
  Future<Either<Failure, List<Map<String, dynamic>>>> getLeaderboard({
    int limit = 10,
    String? timeRange, // week, month, all
  });
  
  /// Record activity for streak
  Future<Either<Failure, void>> recordActivity(String userId);
  
  /// Get XP history
  Future<Either<Failure, List<Map<String, dynamic>>>> getXpHistory({
    required String userId,
    int limit = 50,
  });
}
