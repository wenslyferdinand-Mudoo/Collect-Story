import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/remote/backend_api_service.dart';
import '../../domain/entities/badge_entity.dart';
import '../../domain/entities/user_entity.dart';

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

  // XP(n) = 100 × n × 1.5 is the linear cumulative level threshold.
  int get xpForCurrentLevel => currentLevel <= 1 ? 0 : (100 * currentLevel * 1.5).round();

  int get xpForNextLevelCalc =>
      (100 * (currentLevel + 1) * 1.5).round();
}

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

  List<BadgeEntity> _mapUnlockedBadges(dynamic raw) {
    if (raw is! List) return const [];
    final badges = <BadgeEntity>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final id = (item['id'] ?? item['badge_id'])?.toString();
      if (id == null) continue;
      final badge = BadgeEntity.getById(id);
      if (badge == null) continue;
      final unlockedAt = DateTime.tryParse(item['unlockedAt']?.toString() ?? '');
      badges.add(badge.copyWith(isUnlocked: true, unlockedAt: unlockedAt));
    }
    return badges;
  }

  Future<void> loadUserData() async {
    state = state.copyWith(isLoading: true);
    try {
      final stats = (await _api.getGamificationStats()).data ?? <String, dynamic>{};
      final badgesResponse = (await _api.getUserBadges()).data;
      final historyResponse = (await _api.getXpHistory()).data;

      final totalXp = _readInt(stats, const ['total_xp', 'totalXp'], 0);
      final level = _readInt(stats, const ['current_level', 'currentLevel'], 1);
      final nextLevelXp = _readInt(
        stats,
        const ['next_level_xp'],
        (100 * (level + 1) * 1.5).round(),
      );
      final progress = (stats['level_progress'] as num?)?.toDouble() ?? 0.0;
      final currentStreak = _readInt(
        stats,
        const ['current_streak', 'currentStreak'],
        0,
      );
      final longestStreak = _readInt(
        stats,
        const ['longest_streak', 'longestStreak'],
        0,
      );
      final unlocked = _mapUnlockedBadges(badgesResponse?['badges']);
      final rawEvents = historyResponse?['events'];
      final history = rawEvents is List
          ? rawEvents.whereType<Map<dynamic, dynamic>>().map((event) {
              final item = Map<String, dynamic>.from(event);
              return {
                'amount': item['awardedXp'] ?? 0,
                'source': item['source'] ?? '',
                'timestamp': item['createdAt'],
              };
            }).toList(growable: false)
          : <Map<String, dynamic>>[];

      state = state.copyWith(
        isLoading: false,
        totalXp: totalXp,
        currentLevel: level,
        levelTitle: stats['level_title']?.toString() ??
            stats['levelTitle']?.toString() ??
            'Beginner Watcher',
        levelProgress: progress.clamp(0.0, 1.0).toDouble(),
        xpToNextLevel: nextLevelXp - totalXp,
        currentStreak: currentStreak,
        longestStreak: longestStreak,
        unlockedBadges: unlocked,
        recentXpGains: history.take(10).toList(growable: false),
      );
    } catch (error) {
      state = state.copyWith(isLoading: false, error: error.toString());
    }
  }

  /// Requests server-side daily activity recording; never mutates local XP.
  Future<void> updateStreak() async {
    try {
      await _api.recordActivity();
      await loadUserData();
    } catch (error) {
      state = state.copyWith(error: error.toString());
    }
  }

  /// Refresh after the collection API has committed its verified event.
  Future<void> onCollectionItemAdded({
    required int newTotal,
    required int movieCount,
    required bool hasReview,
    required bool hasMemoryTag,
  }) =>
      loadUserData();

  Future<Map<String, dynamic>?> submitQuiz({
    required String quizId,
    required List<int> answers,
  }) async {
    try {
      final response = await _api.completeQuiz(
        quizId: quizId,
        answers: answers,
      );
      await loadUserData();
      return response.data;
    } catch (error) {
      state = state.copyWith(error: error.toString());
      return null;
    }
  }

  void clearLevelUpAnimation() {
    state = state.copyWith(showLevelUpAnimation: false);
  }

  void clearNewBadge() {
    state = state.copyWith();
  }

  Future<void> refresh() => loadUserData();
}

final gamificationProvider =
    StateNotifierProvider<GamificationNotifier, GamificationState>((ref) {
  return GamificationNotifier(BackendApiService());
});

final currentLevelProvider = Provider<int>((ref) {
  return ref.watch(gamificationProvider).currentLevel;
});

final levelProgressProvider = Provider<double>((ref) {
  return ref.watch(gamificationProvider).levelProgress;
});

final unlockedBadgesProvider = Provider<List<BadgeEntity>>((ref) {
  return ref.watch(gamificationProvider).unlockedBadges;
});
