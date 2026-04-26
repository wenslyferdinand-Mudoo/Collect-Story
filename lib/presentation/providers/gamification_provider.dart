import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  GamificationNotifier() : super(const GamificationState()) {
    _initializeBadges();
  }

  void _initializeBadges() {
    state = state.copyWith(allBadges: BadgeEntity.predefinedBadges);
  }

  Future<void> loadUserData() async {
    state = state.copyWith(isLoading: true);
    try {
      // TODO: Implement actual loading
      await Future.delayed(const Duration(seconds: 1));
      state = state.copyWith(isLoading: false);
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
    // TODO: Implement badge unlock checks
  }

  Future<void> updateStreak() async {
    // TODO: Implement streak update
  }

  void clearLevelUpAnimation() {
    state = state.copyWith(showLevelUpAnimation: false);
  }

  void clearNewBadge() {
    state = state.copyWith();
  }
}

// Provider
final gamificationProvider = StateNotifierProvider<GamificationNotifier, GamificationState>((ref) {
  return GamificationNotifier();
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
