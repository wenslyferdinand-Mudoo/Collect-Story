import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/remote/backend_api_service.dart';
import '../../domain/entities/badge_entity.dart';
import '../../domain/entities/user_entity.dart';

// Gamification state
class GamificationState {
  const GamificationState({
    this.user,
    this.totalXp = 0,
    this.currentLevel = 1,
    this.levelTitle = 'Beginner Watcher',
    this.levelProgress = 0.0,
    this.xpToNextLevel = 150,
    this.allBadges = const [],
    this.unlockedBadges = const [],
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.isLoading = false,
    this.error,
    this.recentXpGains = const [],
    this.showLevelUpAnimation = false,
    this.newlyUnlockedBadge,
  });
  final UserEntity? user;
  final int totalXp;
  final int currentLevel;
  final String levelTitle;
  final double levelProgress;
  final int xpToNextLevel;
  final List<BadgeEntity> allBadges;
  final List<BadgeEntity> unlockedBadges;
  final int currentStreak;
  final int longestStreak;
  final bool isLoading;
  final String? error;
  final List<Map<String, dynamic>> recentXpGains;
  final bool showLevelUpAnimation;
  final BadgeEntity? newlyUnlockedBadge;

  GamificationState copyWith({
    UserEntity? user,
    int? totalXp,
    int? currentLevel,
    String? levelTitle,
    double? levelProgress,
    int? xpToNextLevel,
    List<BadgeEntity>? allBadges,
    List<BadgeEntity>? unlockedBadges,
    int? currentStreak,
    int? longestStreak,
    bool? isLoading,
    String? error,
    List<Map<String, dynamic>>? recentXpGains,
    bool? showLevelUpAnimation,
    BadgeEntity? newlyUnlockedBadge,
  }) {
    return GamificationState(
      user: user ?? this.user,
      totalXp: totalXp ?? this.totalXp,
      currentLevel: currentLevel ?? this.currentLevel,
      levelTitle: levelTitle ?? this.levelTitle,
      levelProgress: levelProgress ?? this.levelProgress,
      xpToNextLevel: xpToNextLevel ?? this.xpToNextLevel,
      allBadges: allBadges ?? this.allBadges,
      unlockedBadges: unlockedBadges ?? this.unlockedBadges,
      currentStreak: currentStreak ?? this.currentStreak,
      longestStreak: longestStreak ?? this.longestStreak,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      recentXpGains: recentXpGains ?? this.recentXpGains,
      showLevelUpAnimation: showLevelUpAnimation ?? this.showLevelUpAnimation,
      newlyUnlockedBadge: newlyUnlockedBadge ?? this.newlyUnlockedBadge,
    );
  }

  // Calculate XP for next level: XP(n) = 100 × n^1.5
  int get xpForCurrentLevel {
    return (100 * currentLevel * 1.5).round();
  }

  int get xpForNextLevelCalc {
    final nextLevel = currentLevel + 1;
    return (100 * nextLevel * 1.5).round();
  }
}

// Gamification notifier
class GamificationNotifier extends StateNotifier<GamificationState> {
  GamificationNotifier(this._api) : super(const GamificationState()) {
    state = state.copyWith(allBadges: BadgeEntity.predefinedBadges);
  }

  final BackendApiService _api;

  int _readInt(Map<String, dynamic>? map, List<String> keys, int fallback) {
    if (map == null) return fallback;
    for (final key in keys) {
      final value = map[key];
      if (value is num) return value.toInt();
    }
    return fallback;
  }

  Set<String> _extractBadgeIds(dynamic raw) {
    final ids = <String>{};

    Iterable<dynamic> source;
    if (raw is List) {
      source = raw;
    } else if (raw is Map<String, dynamic>) {
      final nested = raw['badges'];
      source = nested is List ? nested : const [];
    } else {
      source = const [];
    }

    for (final item in source) {
      if (item is! Map) continue;
      final badge = Map<String, dynamic>.from(item);
      final id = (badge['badge_id'] ?? badge['id'])?.toString();
      if (id != null && id.isNotEmpty) {
        ids.add(id);
      }
    }

    return ids;
  }

  Future<void> loadUserData() async {
    state = state.copyWith(isLoading: true);
    try {
      Map<String, dynamic>? statsRaw;
      dynamic badgesRaw;
      Map<String, dynamic>? streakRaw;
      try {
        statsRaw = (await _api.getGamificationStats()).data;
      } catch (_) {}
      try {
        badgesRaw = (await _api.getUserBadges()).data;
      } catch (_) {}
      try {
        streakRaw = (await _api.getStreakInfo()).data;
      } catch (_) {}

      final totalXp = _readInt(
        statsRaw,
        const ['total_xp', 'totalXp', 'xp'],
        state.totalXp,
      );
      final newLevel = _calculateLevel(totalXp);
      final currentStreak = _readInt(
        streakRaw,
        const ['current_streak', 'currentStreak'],
        state.currentStreak,
      );
      final longestStreak = _readInt(
        streakRaw,
        const ['longest_streak', 'longestStreak'],
        state.longestStreak,
      );

      final unlockedIds = _extractBadgeIds(badgesRaw);
      final unlocked = BadgeEntity.predefinedBadges
          .where((b) => unlockedIds.contains(b.id))
          .map(
            (b) => b.copyWith(
              isUnlocked: true,
              unlockedAt: DateTime.now(),
            ),
          )
          .toList();

      state = state.copyWith(
        isLoading: false,
        totalXp: totalXp,
        currentLevel: newLevel,
        levelTitle: _getLevelTitle(newLevel),
        levelProgress: _calculateProgress(totalXp, newLevel),
        xpToNextLevel: _calculateXpToNextLevel(totalXp, newLevel),
        currentStreak: currentStreak,
        longestStreak: longestStreak,
        unlockedBadges: unlocked,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> addXp(int amount, String source) async {
    final newTotal = state.totalXp + amount;
    final newLevel = _calculateLevel(newTotal);
    final didLevelUp = newLevel > state.currentLevel;

    final newXpGain = {
      'amount': amount,
      'source': source,
      'timestamp': DateTime.now(),
    };

    state = state.copyWith(
      totalXp: newTotal,
      currentLevel: newLevel,
      levelTitle: _getLevelTitle(newLevel),
      levelProgress: _calculateProgress(newTotal, newLevel),
      xpToNextLevel: _calculateXpToNextLevel(newTotal, newLevel),
      recentXpGains: [newXpGain, ...state.recentXpGains.take(9)],
      showLevelUpAnimation: didLevelUp,
    );

    // Check for badge unlocks
    await _checkBadgeUnlocks();
  }

  int _calculateLevel(int totalXp) {
    var level = 1;
    while (_xpForLevel(level + 1) <= totalXp) {
      level++;
    }
    return level;
  }

  int _xpForLevel(int level) {
    return (100 * level * 1.5).round();
  }

  double _calculateProgress(int totalXp, int level) {
    final xpForCurrent = _xpForLevel(level);
    final xpForNext = _xpForLevel(level + 1);
    final xpInLevel = totalXp - xpForCurrent;
    final needed = xpForNext - xpForCurrent;
    return (xpInLevel / needed).clamp(0.0, 1.0);
  }

  int _calculateXpToNextLevel(int totalXp, int level) {
    return _xpForLevel(level + 1) - totalXp;
  }

  String _getLevelTitle(int level) {
    if (level >= 50) return 'Immortel du Cinéma';
    if (level >= 30) return 'Ultimate Collector';
    if (level >= 25) return 'Cinema Legend';
    if (level >= 20) return 'Master Collector';
    if (level >= 15) return 'Series Master';
    if (level >= 10) return 'Movie Archivist';
    if (level >= 5) return 'Cinema Explorer';
    return 'Beginner Watcher';
  }

  Future<void> _checkBadgeUnlocks() async {
    final alreadyUnlocked = state.unlockedBadges.map((b) => b.id).toSet();
    final newlyUnlocked = <BadgeEntity>[];

    void tryUnlock(String id) {
      if (alreadyUnlocked.contains(id)) return;
      final badge = BadgeEntity.getById(id);
      if (badge == null) return;
      newlyUnlocked.add(
        badge.copyWith(isUnlocked: true, unlockedAt: DateTime.now()),
      );
      alreadyUnlocked.add(id);
    }

    if (state.totalXp > 0) tryUnlock('first_watch');
    if (state.currentLevel >= 20) tryUnlock('level_20');
    if (state.currentLevel >= 50) tryUnlock('level_50');
    if (state.currentStreak >= 7) tryUnlock('streak_7');
    if (state.currentStreak >= 30) tryUnlock('consistency_master');
    if (state.currentStreak >= 365) tryUnlock('streak_365');

    if (newlyUnlocked.isNotEmpty) {
      final allUnlocked = [...state.unlockedBadges, ...newlyUnlocked];
      state = state.copyWith(
        unlockedBadges: allUnlocked,
        newlyUnlockedBadge: newlyUnlocked.last,
      );
    }
  }

  Future<void> updateStreak() async {
    try {
      final response = await _api.getStreakInfo();
      final data = response.data;
      if (data == null) return;
      final current = (data['current_streak'] as num?)?.toInt() ?? 0;
      final longest = (data['longest_streak'] as num?)?.toInt() ?? 0;
      state = state.copyWith(
        currentStreak: current,
        longestStreak: longest,
      );
      await _checkBadgeUnlocks();
    } catch (_) {
      // Non-blocking
    }
  }

  /// Called when user adds content — also unlocks count-based badges.
  Future<void> onCollectionItemAdded({
    required int newTotal,
    required int movieCount,
    required bool hasReview,
    required bool hasMemoryTag,
  }) async {
    final alreadyUnlocked = state.unlockedBadges.map((b) => b.id).toSet();

    void tryUnlock(String id) {
      if (alreadyUnlocked.contains(id)) return;
      final badge = BadgeEntity.getById(id);
      if (badge == null) return;
      state = state.copyWith(
        unlockedBadges: [
          ...state.unlockedBadges,
          badge.copyWith(isUnlocked: true, unlockedAt: DateTime.now()),
        ],
        newlyUnlockedBadge: badge.copyWith(isUnlocked: true),
      );
      alreadyUnlocked.add(id);
    }

    if (newTotal >= 1) tryUnlock('first_watch');
    if (movieCount >= 5) tryUnlock('cinema_explorer');
    if (newTotal >= 100) tryUnlock('100_collection_club');
    if (newTotal >= 500) tryUnlock('500_collection_club');
    if (newTotal >= 1000) tryUnlock('legendary_collector');
    if (hasReview) await _checkBadgeUnlocks();
    if (hasMemoryTag) await _checkBadgeUnlocks();
  }

  void clearLevelUpAnimation() {
    state = state.copyWith(showLevelUpAnimation: false);
  }

  void clearNewBadge() {
    state = state.copyWith();
  }

  Future<void> refresh() => loadUserData();
}

// Provider
final gamificationProvider =
    StateNotifierProvider<GamificationNotifier, GamificationState>((ref) {
  return GamificationNotifier(BackendApiService());
});

// Derived providers
final currentLevelProvider = Provider<int>((ref) {
  return ref.watch(gamificationProvider).currentLevel;
});

final levelProgressProvider = Provider<double>((ref) {
  return ref.watch(gamificationProvider).levelProgress;
});

final unlockedBadgesProvider = Provider<List<BadgeEntity>>((ref) {
  return ref.watch(gamificationProvider).unlockedBadges;
});
