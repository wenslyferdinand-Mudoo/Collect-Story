import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dartz/dartz.dart';
import 'package:logger/logger.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/failures.dart';
import '../../domain/entities/badge_entity.dart';
import '../../domain/repositories/gamification_repository.dart';

/// Implementation of [GamificationRepository] using Firestore
///
/// XP Formula: XP(n) = 100 × n^1.5
/// Level Progression with Titles
class GamificationRepositoryImpl implements GamificationRepository {
  GamificationRepositoryImpl({
    FirebaseFirestore? firestore,
    Logger? logger,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _logger = logger ?? Logger();
  final FirebaseFirestore _firestore;
  final Logger _logger;

  /// Get user document reference
  DocumentReference<Map<String, dynamic>> _getUserRef(String userId) {
    return _firestore.collection('users').doc(userId);
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> getUserXp(String userId) async {
    try {
      final doc = await _getUserRef(userId).get();

      if (!doc.exists) {
        return const Right({'totalXp': 0, 'currentLevel': 1});
      }

      final data = doc.data()!;
      final xp = (data['xp'] as num?)?.toInt() ?? 0;
      final level = (data['level'] as num?)?.toInt() ?? 1;
      return Right({'totalXp': xp, 'currentLevel': level});
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(ServerFailure(message: 'Failed to get user XP'));
    } catch (e) {
      _logger.e('Error getting user XP: $e');
      return const Left(
          UnknownFailure(message: 'An unexpected error occurred'));
    }
  }

  // calculateXpForLevel - synchronous method
  @override
  int calculateXpForLevel(int level) {
    return (100 * level * 1.5).round();
  }

  // checkAndUnlockBadges - not implemented
  @override
  Future<Either<Failure, List<BadgeEntity>>> checkAndUnlockBadges(
    String userId,
  ) async {
    return const Right([]);
  }

  // getXpHistory - not implemented
  @override
  Future<Either<Failure, List<Map<String, dynamic>>>> getXpHistory({
    required String userId,
    int limit = 50,
  }) async {
    return const Right([]);
  }

  // recordActivity - not implemented
  @override
  Future<Either<Failure, void>> recordActivity(String userId) async {
    return const Right(null);
  }

  @override
  Future<Either<Failure, int>> addXp({
    required String userId,
    required int amount,
    required String source,
    String? sourceId,
  }) async {
    try {
      final userRef = _getUserRef(userId);

      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(userRef);

        if (!snapshot.exists) {
          // Create new user with initial XP
          transaction.set(userRef, {
            'xp': amount,
            'level': 1,
            'badges': [],
            'streak': 0,
            'lastActive': FieldValue.serverTimestamp(),
          });
        } else {
          final data = snapshot.data()!;
          final currentXp = (data['xp'] as num?)?.toInt() ?? 0;
          final currentLevel = (data['level'] as num?)?.toInt() ?? 1;
          final newXp = currentXp + amount;

          // Calculate new level
          final newLevel = _calculateLevel(newXp);

          transaction.update(userRef, {
            'xp': newXp,
            'level': newLevel > currentLevel ? newLevel : currentLevel,
            'lastActive': FieldValue.serverTimestamp(),
          });

          if (newLevel > currentLevel) {
            _logger
                .i('User $userId leveled up! Level $currentLevel -> $newLevel');
          }
        }
      });

      // Return new XP amount
      final updatedDoc = await userRef.get();
      final newXp = (updatedDoc.data()?['xp'] as num?)?.toInt() ?? 0;

      return Right(newXp);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(ServerFailure(message: 'Failed to add XP'));
    } catch (e) {
      _logger.e('Error adding XP: $e');
      return const Left(
          UnknownFailure(message: 'An unexpected error occurred'));
    }
  }

  @override
  String getLevelTitle(int level) {
    return AppConstants.levelTitles[level] ?? 'Cinema Explorer';
  }

  @override
  Future<Either<Failure, List<BadgeEntity>>> getAllBadges() async {
    try {
      // Return predefined badges
      return const Right(BadgeEntity.predefinedBadges);
    } catch (e) {
      _logger.e('Error getting all badges: $e');
      return const Left(UnknownFailure(message: 'Failed to get badges'));
    }
  }

  @override
  Future<Either<Failure, List<BadgeEntity>>> getUserBadges(
    String userId,
  ) async {
    try {
      final doc = await _getUserRef(userId).get();

      if (!doc.exists) {
        return const Right([]);
      }

      final data = doc.data()!;
      final badgeIds = (data['badges'] as List<dynamic>?)?.cast<String>() ?? [];

      final badges = BadgeEntity.predefinedBadges
          .where((badge) => badgeIds.contains(badge.id))
          .map((badge) => badge.copyWith(isUnlocked: true))
          .toList();

      return Right(badges);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(ServerFailure(message: 'Failed to get user badges'));
    } catch (e) {
      _logger.e('Error getting user badges: $e');
      return const Left(
          UnknownFailure(message: 'An unexpected error occurred'));
    }
  }

  @override
  Future<Either<Failure, BadgeEntity>> unlockBadge({
    required String userId,
    required String badgeId,
  }) async {
    try {
      final userRef = _getUserRef(userId);

      // Find the badge
      final badge = BadgeEntity.predefinedBadges.firstWhere(
        (b) => b.id == badgeId,
        orElse: () => throw Exception('Badge not found'),
      );

      await userRef.update({
        'badges': FieldValue.arrayUnion([badgeId]),
      });

      _logger.i('Badge unlocked: $badgeId for user: $userId');
      return Right(badge.copyWith(isUnlocked: true));
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(ServerFailure(message: 'Failed to unlock badge'));
    } catch (e) {
      _logger.e('Error unlocking badge: $e');
      return const Left(
          UnknownFailure(message: 'An unexpected error occurred'));
    }
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> getStreakInfo(
    String userId,
  ) async {
    try {
      final doc = await _getUserRef(userId).get();

      if (!doc.exists) {
        return const Right({
          'currentStreak': 0,
          'longestStreak': 0,
          'lastActiveDate': null,
        });
      }

      final data = doc.data()!;
      return Right({
        'currentStreak': data['currentStreak'] ?? 0,
        'longestStreak': data['longestStreak'] ?? 0,
        'lastActiveDate': data['lastActiveDate'],
      });
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(ServerFailure(message: 'Failed to get streak info'));
    } catch (e) {
      _logger.e('Error getting streak info: $e');
      return const Left(
          UnknownFailure(message: 'An unexpected error occurred'));
    }
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> updateStreak(
    String userId,
  ) async {
    try {
      final userRef = _getUserRef(userId);
      final now = DateTime.now();

      final snapshot = await userRef.get();

      if (!snapshot.exists) {
        // First time user
        await userRef.set(
          {
            'currentStreak': 1,
            'longestStreak': 1,
            'lastActiveDate': Timestamp.fromDate(now),
          },
          SetOptions(merge: true),
        );

        return const Right({
          'currentStreak': 1,
          'streakIncreased': true,
          'newStreak': true,
        });
      }

      final data = snapshot.data()!;
      final lastActive = (data['lastActiveDate'] as Timestamp?)?.toDate();
      var currentStreak = (data['currentStreak'] as num?)?.toInt() ?? 0;
      var longestStreak = (data['longestStreak'] as num?)?.toInt() ?? 0;
      final previousStreak = currentStreak;

      if (lastActive != null) {
        final difference = now.difference(lastActive).inDays;

        if (difference == 0) {
          // Already active today
          return Right({
            'currentStreak': currentStreak,
            'streakIncreased': false,
            'newStreak': false,
          });
        } else if (difference == 1) {
          // Consecutive day
          currentStreak++;
          if (currentStreak > longestStreak) {
            longestStreak = currentStreak;
          }
        } else {
          // Streak broken
          currentStreak = 1;
        }
      } else {
        currentStreak = 1;
      }

      await userRef.update({
        'currentStreak': currentStreak,
        'longestStreak': longestStreak,
        'lastActiveDate': Timestamp.fromDate(now),
      });

      _logger.i('Streak updated for user $userId: $currentStreak days');

      return Right({
        'currentStreak': currentStreak,
        'streakIncreased': true,
        'newStreak': currentStreak == 1 && previousStreak > 1,
      });
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(ServerFailure(message: 'Failed to update streak'));
    } catch (e) {
      _logger.e('Error updating streak: $e');
      return const Left(
          UnknownFailure(message: 'An unexpected error occurred'));
    }
  }

  @override
  Future<Either<Failure, List<Map<String, dynamic>>>> getLeaderboard({
    int limit = 10,
    String? timeRange,
  }) async {
    try {
      final snapshot = await _firestore
          .collection('users')
          .orderBy('xp', descending: true)
          .limit(limit)
          .get();

      final leaderboard = snapshot.docs.map((doc) {
        final data = doc.data();
        return {
          'userId': doc.id,
          'displayName': data['displayName'] ?? 'Anonymous',
          'photoUrl': data['photoUrl'],
          'xp': data['xp'] ?? 0,
          'level': data['level'] ?? 1,
        };
      }).toList();

      return Right(leaderboard);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(ServerFailure(message: 'Failed to get leaderboard'));
    } catch (e) {
      _logger.e('Error getting leaderboard: $e');
      return const Left(
          UnknownFailure(message: 'An unexpected error occurred'));
    }
  }

  /// Calculate level based on XP using formula: XP(n) = 100 × n^1.5
  int _calculateLevel(int xp) {
    var level = 1;
    while (true) {
      final xpForNextLevel = (100 * level * 1.5).round();
      if (xp < xpForNextLevel) {
        break;
      }
      level++;
    }
    return level;
  }
}
