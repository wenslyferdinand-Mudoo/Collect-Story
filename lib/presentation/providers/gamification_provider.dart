import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/remote/backend_api_service.dart';
import '../../domain/entities/badge_entity.dart';
import '../../domain/entities/user_entity.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';

class BadgeQualification {
  const BadgeQualification({
    required this.current,
    required this.target,
    required this.maxBonus,
  });
  final int current;
  final int target;
  final int maxBonus;
  double get ratio => (current / target).clamp(0.0, 1.0);
}

class GamificationState {
  const GamificationState({
    this.user,
    this.totalXp = 0,
    this.currentLevel = 1,
    this.levelTitle = 'Beginner Watcher',
    this.levelProgress = 0.0,
    this.xpToNextLevel = 300,
    this.allBadges = const [],
    this.unlockedBadges = const [],
    this.badgeProgress = const {},
    this.badgeXpAwarded = const {},
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.isLoading = false,
    this.hasConfirmedStats = false,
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
  final Map<String, BadgeQualification> badgeProgress;
  final Map<String, int> badgeXpAwarded;
  final int currentStreak;
  final int longestStreak;
  final bool isLoading;
  final bool hasConfirmedStats;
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
    Map<String, BadgeQualification>? badgeProgress,
    Map<String, int>? badgeXpAwarded,
    int? currentStreak,
    int? longestStreak,
    bool? isLoading,
    bool? hasConfirmedStats,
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
      badgeProgress: badgeProgress ?? this.badgeProgress,
      badgeXpAwarded: badgeXpAwarded ?? this.badgeXpAwarded,
      currentStreak: currentStreak ?? this.currentStreak,
      longestStreak: longestStreak ?? this.longestStreak,
      isLoading: isLoading ?? this.isLoading,
      hasConfirmedStats: hasConfirmedStats ?? this.hasConfirmedStats,
      error: error,
      recentXpGains: recentXpGains ?? this.recentXpGains,
      showLevelUpAnimation: showLevelUpAnimation ?? this.showLevelUpAnimation,
      newlyUnlockedBadge: newlyUnlockedBadge ?? this.newlyUnlockedBadge,
    );
  }

  // XP(n) = 100 × n × 1.5 is the linear cumulative level threshold.
  int get xpForCurrentLevel =>
      currentLevel <= 1 ? 0 : (100 * currentLevel * 1.5).round();

  int get xpForNextLevelCalc => (100 * (currentLevel + 1) * 1.5).round();
}

class GamificationNotifier extends StateNotifier<GamificationState> {
  GamificationNotifier(
    this._api, {
    String? ownerId,
    UserEntity? initialUser,
    bool Function()? isCurrentOwner,
  })  : _ownerId = ownerId,
        _isCurrentOwner = isCurrentOwner,
        super(_initial(ownerId, initialUser));

  static GamificationState _initial(String? ownerId, UserEntity? user) {
    if (user == null || user.id != ownerId) {
      return GamificationState(allBadges: BadgeEntity.predefinedBadges);
    }
    return GamificationState(
      user: user,
      totalXp: user.totalXp,
      currentLevel: user.currentLevel,
      levelTitle: user.levelTitle,
      levelProgress: user.levelProgress,
      xpToNextLevel: user.xpToNextLevel.clamp(0, 2147483647),
      currentStreak: user.currentStreak,
      longestStreak: user.longestStreak,
      allBadges: BadgeEntity.predefinedBadges,
      unlockedBadges: user.badges,
    );
  }

  final BackendApiService _api;
  final String? _ownerId;
  final bool Function()? _isCurrentOwner;
  int _epoch = 0;
  bool _submitting = false;

  bool get _active =>
      mounted &&
      (_ownerId?.isNotEmpty ?? false) &&
      (_isCurrentOwner?.call() ?? true);
  bool _current(int epoch) => _active && _epoch == epoch;

  Map<String, dynamic> _verified(Map<String, dynamic>? map, int? status) {
    if (status != 200 || map == null || map['userId'] != _ownerId) {
      throw StateError('Progression non confirmée pour ce compte.');
    }
    return map;
  }

  int _readInt(Map<String, dynamic> map, String key, {int minimum = 0}) {
    final value = map[key];
    if (value is! num ||
        !value.isFinite ||
        value != value.roundToDouble() ||
        value < minimum) {
      throw StateError('Progression non confirmée.');
    }
    return value.toInt();
  }

  List<BadgeEntity> _mapUnlockedBadges(dynamic raw) {
    if (raw is! List) throw StateError('Succès non confirmés.');
    final badges = <String, BadgeEntity>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final id = (item['id'] ?? item['badge_id'])?.toString();
      if (id == null) continue;
      final badge = BadgeEntity.getById(id);
      if (badge == null) continue;
      final unlockedAt =
          DateTime.tryParse(item['unlockedAt']?.toString() ?? '');
      badges[id] = badge.copyWith(isUnlocked: true, unlockedAt: unlockedAt);
    }
    return List.unmodifiable(badges.values);
  }

  // Older servers may omit badge qualification. Missing/malformed evidence
  // remains unknown; no local reconstruction from collection or quiz caches.
  Map<String, BadgeQualification> _readBadgeProgress(dynamic raw) {
    if (raw is! Map) return const {};
    final result = <String, BadgeQualification>{};
    for (final entry in raw.entries) {
      final id = entry.key;
      final row = entry.value;
      if (id is! String || BadgeEntity.getById(id) == null || row is! Map) {
        continue;
      }
      final current = row['current'];
      final target = row['target'];
      final bonus = row['max_bonus'];
      if (current is! int ||
          current < 0 ||
          target is! int ||
          target <= 0 ||
          bonus is! int ||
          bonus < 0) {
        continue;
      }
      result[id] =
          BadgeQualification(current: current, target: target, maxBonus: bonus);
    }
    return Map.unmodifiable(result);
  }

  Map<String, int> _readBadgeAwards(dynamic raw) {
    if (raw is! List) return const {};
    final result = <String, int>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final id = item['id'];
      final xp = item['xpAwarded'];
      if (id is String &&
          BadgeEntity.getById(id) != null &&
          xp is int &&
          xp >= 0) {
        result[id] = xp;
      }
    }
    return Map.unmodifiable(result);
  }

  Future<void> loadUserData() async {
    if (!_active) return;
    final epoch = ++_epoch;
    state = state.copyWith(isLoading: true);
    try {
      final results = await Future.wait([
        _api.getGamificationStats(),
        _api.getXpHistory(),
      ]);
      if (!_current(epoch)) return;
      final stats = _verified(results[0].data, results[0].statusCode);
      final historyResponse = _verified(results[1].data, results[1].statusCode);
      final totalXp = _readInt(stats, 'total_xp');
      final level = _readInt(stats, 'current_level', minimum: 1);
      final nextLevelXp = _readInt(stats, 'next_level_xp');
      final progress = stats['level_progress'];
      final title = stats['level_title'];
      if (progress is! num ||
          !progress.isFinite ||
          progress < 0 ||
          progress > 1 ||
          title is! String ||
          title.isEmpty) {
        throw StateError('Progression non confirmée.');
      }
      final currentStreak = _readInt(stats, 'current_streak');
      final longestStreak = _readInt(stats, 'longest_streak');
      final unlocked = _mapUnlockedBadges(stats['badges']);
      final rawEvents = historyResponse['events'];
      if (rawEvents is! List) throw StateError('Historique XP non confirmé.');
      final history = rawEvents
          .whereType<Map<String, dynamic>>()
          .where(
            (event) => event['awardedXp'] is num && event['source'] is String,
          )
          .map(
            (event) => <String, dynamic>{
              'amount': event['awardedXp'],
              'source': event['source'],
              'timestamp': event['createdAt'],
            },
          )
          .take(10)
          .toList(growable: false);

      state = state.copyWith(
        isLoading: false,
        hasConfirmedStats: true,
        totalXp: totalXp,
        currentLevel: level,
        levelTitle: title,
        levelProgress: progress.toDouble(),
        xpToNextLevel: (nextLevelXp - totalXp).clamp(0, 2147483647),
        currentStreak: currentStreak,
        longestStreak: longestStreak,
        unlockedBadges: unlocked,
        badgeProgress: _readBadgeProgress(stats['badge_progress']),
        badgeXpAwarded: _readBadgeAwards(stats['badges']),
        recentXpGains: history,
      );
    } catch (_) {
      if (_current(epoch)) {
        state = state.copyWith(
          isLoading: false,
          error: 'Progression non actualisée. Réessayez.',
        );
      }
    }
  }

  Future<void> updateStreak() async {
    if (!_active) return;
    try {
      final response = await _api.recordActivity();
      if (!_active) return;
      _verified(response.data, response.statusCode);
      await loadUserData();
    } catch (_) {
      if (_active) state = state.copyWith(error: 'Activité non confirmée.');
    }
  }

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
    if (!_active || _submitting) return null;
    _submitting = true;
    try {
      final response =
          await _api.completeQuiz(quizId: quizId, answers: answers);
      if (!_active) return null;
      final body = _verified(response.data, response.statusCode);
      if (body['quiz_id'] != quizId) throw StateError('Quiz non confirmé.');
      await loadUserData();
      return _active ? body : null;
    } catch (_) {
      if (_active) state = state.copyWith(error: 'Quiz non confirmé.');
      return null;
    } finally {
      _submitting = false;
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

final gamificationApiProvider = Provider.family<BackendApiService, String>(
  (ref, uid) => BackendApiService(expectedFirebaseUid: uid),
);

final gamificationProvider =
    StateNotifierProvider<GamificationNotifier, GamificationState>((ref) {
  final owner = ref.watch(authProvider.select((auth) => auth.user?.id));
  final api = ref.watch(gamificationApiProvider(owner ?? ''));
  final notifier = GamificationNotifier(
    api,
    ownerId: owner,
    initialUser: ref.read(authProvider).user,
    isCurrentOwner: () => ref.read(authProvider).user?.id == owner,
  );
  if (owner != null) {
    unawaited(notifier.loadUserData());
    ref.listen(
        authProvider.select(
          (auth) => (
            auth.user?.totalXp,
            auth.user?.currentLevel,
            auth.user?.currentStreak,
            auth.user?.longestStreak,
            auth.user?.badges.length,
          ),
        ), (_, __) {
      if (ref.read(authProvider).user?.id == owner) {
        unawaited(notifier.loadUserData());
      }
    });
  }
  return notifier;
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
