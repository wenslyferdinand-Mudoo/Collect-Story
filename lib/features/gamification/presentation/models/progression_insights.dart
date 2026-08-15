import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../domain/entities/badge_entity.dart';
import '../../../../domain/entities/collection_item_entity.dart';
import '../../../../features/auth/presentation/providers/auth_provider.dart';
import '../../../../presentation/providers/collection_provider.dart';
import '../../../../presentation/providers/gamification_provider.dart';

class GoalProgress {
  const GoalProgress({
    required this.id,
    required this.title,
    required this.current,
    required this.target,
    required this.rewardXp,
    required this.periodLabel,
    this.done = false,
  });

  final String id;
  final String title;
  final int current;
  final int target;
  final int rewardXp;
  final String periodLabel;
  final bool done;

  double get progress {
    if (target <= 0) return 0;
    return (current / target).clamp(0.0, 1.0);
  }
}

class AiRecommendation {
  const AiRecommendation({
    required this.title,
    required this.description,
    required this.priority,
  });

  final String title;
  final String description;
  final String priority;
}

class ActivityEvent {
  const ActivityEvent({
    required this.title,
    required this.subtitle,
    required this.date,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final DateTime date;
  final String icon;
}

class RankValue {
  const RankValue({required this.label, required this.value});

  final String label;
  final double value;
}

class YearCount {
  const YearCount({required this.year, required this.count});

  final int year;
  final int count;
}

class ProgressionInsights {
  const ProgressionInsights({
    required this.username,
    required this.totalXp,
    required this.currentLevel,
    required this.levelProgress,
    required this.xpToNextLevel,
    required this.totalItems,
    required this.movies,
    required this.series,
    required this.anime,
    required this.manga,
    required this.comics,
    required this.favorites,
    required this.totalRuntimeMinutes,
    required this.averageRating,
    required this.collectionScore,
    required this.collectionScoreSummary,
    required this.monthlyCounts,
    required this.genrePercents,
    required this.categoryPercents,
    required this.topGenres,
    required this.topOrigins,
    required this.byYear,
    required this.weekdayActivity,
    required this.activityHeatmap,
    required this.activeGoals,
    required this.completedGoals,
    required this.aiRecommendations,
    required this.badges,
    required this.unlockedBadges,
    required this.inProgressBadges,
    required this.recentActivities,
    required this.ongoingSeries,
    required this.monthRuntimeMinutes,
    required this.weekRuntimeMinutes,
    required this.todayRuntimeMinutes,
  });

  final String username;
  final int totalXp;
  final int currentLevel;
  final double levelProgress;
  final int xpToNextLevel;

  final int totalItems;
  final int movies;
  final int series;
  final int anime;
  final int manga;
  final int comics;
  final int favorites;
  final int totalRuntimeMinutes;
  final double averageRating;

  final int collectionScore;
  final String collectionScoreSummary;

  final List<int> monthlyCounts;
  final List<RankValue> genrePercents;
  final List<RankValue> categoryPercents;
  final List<RankValue> topGenres;
  final List<RankValue> topOrigins;
  final List<YearCount> byYear;
  final List<int> weekdayActivity;
  final List<List<int>> activityHeatmap;

  final List<GoalProgress> activeGoals;
  final List<GoalProgress> completedGoals;
  final List<AiRecommendation> aiRecommendations;

  final List<BadgeEntity> badges;
  final List<BadgeEntity> unlockedBadges;
  final List<BadgeEntity> inProgressBadges;

  final List<ActivityEvent> recentActivities;
  final List<CollectionItemEntity> ongoingSeries;

  final int monthRuntimeMinutes;
  final int weekRuntimeMinutes;
  final int todayRuntimeMinutes;

  String get totalXpText => totalXp.toString();

  String get totalTimeText => _formatMinutes(totalRuntimeMinutes);

  String get monthTimeText => _formatMinutes(monthRuntimeMinutes);

  String get weekTimeText => _formatMinutes(weekRuntimeMinutes);

  String get todayTimeText => _formatMinutes(todayRuntimeMinutes);

  String get avgRatingText =>
      averageRating == 0 ? '--' : averageRating.toStringAsFixed(1);

  int get activeDays {
    var count = 0;
    for (final week in activityHeatmap) {
      for (final value in week) {
        if (value > 0) count++;
      }
    }
    return count;
  }

  int get rareCount =>
      unlockedBadges.where((b) => b.rarity == BadgeRarity.rare).length;

  int get legendaryCount =>
      unlockedBadges.where((b) => b.rarity == BadgeRarity.legendary).length;

  double progressForBadge(BadgeEntity badge) {
    if (unlockedBadges.any((b) => b.id == badge.id)) return 1;

    switch (badge.id) {
      case 'first_watch':
        return (totalItems / 1).clamp(0.0, 1.0);
      case 'cinema_explorer':
        return (movies / 5).clamp(0.0, 1.0);
      case '100_collection_club':
        return (totalItems / 100).clamp(0.0, 1.0);
      case '500_collection_club':
        return (totalItems / 500).clamp(0.0, 1.0);
      case 'legendary_collector':
        return (totalItems / 1000).clamp(0.0, 1.0);
      case 'streak_7':
        return (weekdayActivity.fold<int>(0, (a, b) => a + b > 0 ? 7 : 0) / 7)
            .clamp(0.0, 1.0);
      case 'level_20':
        return (currentLevel / 20).clamp(0.0, 1.0);
      case 'level_50':
        return (currentLevel / 50).clamp(0.0, 1.0);
      default:
        return (collectionScore / 100).clamp(0.0, 1.0);
    }
  }

  static ProgressionInsights from({
    required List<CollectionItemEntity> items,
    required GamificationState gamificationState,
    required List<BadgeEntity> allBadges,
    required List<BadgeEntity> unlockedBadges,
    String? displayName,
  }) {
    final normalizedItems = List<CollectionItemEntity>.from(items);
    final now = DateTime.now();

    var movies = 0;
    var series = 0;
    var anime = 0;
    var manga = 0;
    var comics = 0;
    var favorites = 0;
    var totalRuntime = 0;
    var monthRuntime = 0;
    var weekRuntime = 0;
    var todayRuntime = 0;

    final genreCount = <String, int>{};
    final originCount = <String, int>{};
    final yearlyCount = <int, int>{};
    final monthlyCount = List<int>.filled(12, 0);
    final weekdayActivity = List<int>.filled(7, 0);
    final dayCount = <DateTime, int>{};

    final ratings = <double>[];

    for (final item in normalizedItems) {
      final type = _normalizeType(item.contentType);
      switch (type) {
        case 'movie':
          movies++;
          break;
        case 'series':
          series++;
          break;
        case 'anime':
          anime++;
          break;
        case 'manga':
          manga++;
          break;
        case 'comic':
          comics++;
          break;
      }

      if (item.isFavorite) favorites++;

      final runtime = item.content?.runtime ?? _runtimeForType(type);
      totalRuntime += runtime;

      final sourceDate = item.watchedDate ?? item.addedAt ?? now;
      if (sourceDate.year == now.year) {
        monthlyCount[sourceDate.month - 1] += 1;
      }
      yearlyCount[sourceDate.year] = (yearlyCount[sourceDate.year] ?? 0) + 1;
      weekdayActivity[sourceDate.weekday - 1] += 1;
      final day = DateTime(sourceDate.year, sourceDate.month, sourceDate.day);
      dayCount[day] = (dayCount[day] ?? 0) + 1;

      final monthStart = DateTime(now.year, now.month);
      final weekStart = now.subtract(Duration(days: now.weekday - 1));
      final dayStart = DateTime(now.year, now.month, now.day);

      if (sourceDate.isAfter(monthStart)) {
        monthRuntime += runtime;
      }
      if (sourceDate.isAfter(weekStart)) {
        weekRuntime += runtime;
      }
      if (sourceDate.isAfter(dayStart)) {
        todayRuntime += runtime;
      }

      for (final genre in item.content?.genres ?? const <String>[]) {
        final g = genre.trim();
        if (g.isEmpty) continue;
        genreCount[g] = (genreCount[g] ?? 0) + 1;
      }

      final origin = _readOrigin(item);
      originCount[origin] = (originCount[origin] ?? 0) + 1;

      final rating = _readRating(item);
      if (rating > 0) ratings.add(rating);
    }

    final totalItems = normalizedItems.length;
    final avgRating = ratings.isEmpty
        ? 0.0
        : ratings.reduce((a, b) => a + b) / ratings.length;

    final normalizedTopGenres = _topRankValues(genreCount, 5);
    final normalizedTopOrigins = _topRankValues(originCount, 5);

    final categoryCount = <String, int>{
      'Films': movies,
      'Séries': series,
      'Animes': anime,
      'Mangas': manga,
      'Comics': comics,
    };

    final categoryPercents = _toPercentages(categoryCount, 5);
    final genrePercents = _toPercentages(genreCount, 5);

    final byYear = yearlyCount.entries.toList()
      ..sort((a, b) => b.key.compareTo(a.key));

    final weeks = _buildHeatmap(dayCount, now: now, weeks: 12);

    final watchGoal = GoalProgress(
      id: 'weekly_watch',
      title: 'Regarde 10 films cette semaine',
      current: movies.clamp(0, 10),
      target: 10,
      rewardXp: 120,
      periodLabel: 'Hebdomadaire',
      done: movies >= 10,
    );
    final reviewGoal = GoalProgress(
      id: 'monthly_reviews',
      title: 'Écris 8 reviews ce mois-ci',
      current: normalizedItems.where((i) => i.hasReview).length.clamp(0, 8),
      target: 8,
      rewardXp: 100,
      periodLabel: 'Mensuel',
      done: normalizedItems.where((i) => i.hasReview).length >= 8,
    );
    final diversityGoal = GoalProgress(
      id: 'diversity',
      title: 'Découvre 6 genres différents',
      current: genreCount.length.clamp(0, 6),
      target: 6,
      rewardXp: 90,
      periodLabel: 'Mensuel',
      done: genreCount.length >= 6,
    );

    final goals = [watchGoal, reviewGoal, diversityGoal];
    final activeGoals = goals.where((g) => !g.done).toList(growable: false);
    final completedGoals = goals.where((g) => g.done).toList(growable: false);

    final score = _computeCollectionScore(
      totalItems: totalItems,
      distinctTypes: categoryCount.values.where((v) => v > 0).length,
      distinctGenres: genreCount.length,
      avgRating: avgRating,
      favorites: favorites,
      streak: gamificationState.currentStreak,
      unlockedBadges: unlockedBadges.length,
    );

    final aiRecommendations = _buildAiRecommendations(
      totalItems: totalItems,
      streak: gamificationState.currentStreak,
      genreCount: genreCount,
      favorites: favorites,
      averageRating: avgRating,
      activeGoals: activeGoals,
    );

    final recentActivities = _buildRecentActivities(normalizedItems);

    return ProgressionInsights(
      username: displayName?.trim().isNotEmpty ?? false
          ? displayName!.trim()
          : 'Cinéphile',
      totalXp: gamificationState.totalXp,
      currentLevel: gamificationState.currentLevel,
      levelProgress: gamificationState.levelProgress,
      xpToNextLevel: gamificationState.xpToNextLevel,
      totalItems: totalItems,
      movies: movies,
      series: series,
      anime: anime,
      manga: manga,
      comics: comics,
      favorites: favorites,
      totalRuntimeMinutes: totalRuntime,
      averageRating: avgRating,
      collectionScore: score,
      collectionScoreSummary: _scoreSummary(score),
      monthlyCounts: monthlyCount,
      genrePercents: genrePercents,
      categoryPercents: categoryPercents,
      topGenres: normalizedTopGenres,
      topOrigins: normalizedTopOrigins,
      byYear: byYear
          .take(8)
          .map((e) => YearCount(year: e.key, count: e.value))
          .toList(),
      weekdayActivity: weekdayActivity,
      activityHeatmap: weeks,
      activeGoals: activeGoals,
      completedGoals: completedGoals,
      aiRecommendations: aiRecommendations,
      badges: allBadges,
      unlockedBadges: unlockedBadges,
      inProgressBadges: allBadges
          .where((b) => !unlockedBadges.any((u) => u.id == b.id))
          .toList(growable: false),
      recentActivities: recentActivities,
      ongoingSeries: normalizedItems
          .where((i) {
            final type = _normalizeType(i.contentType);
            return type == 'series' && !i.isRewatched;
          })
          .take(8)
          .toList(growable: false),
      monthRuntimeMinutes: monthRuntime,
      weekRuntimeMinutes: weekRuntime,
      todayRuntimeMinutes: todayRuntime,
    );
  }

  static String _normalizeType(String raw) {
    final type = raw.toLowerCase();
    if (type == 'tv') return 'series';
    return type;
  }

  static int _runtimeForType(String type) {
    switch (type) {
      case 'movie':
        return 120;
      case 'series':
        return 45;
      case 'anime':
        return 24;
      case 'manga':
        return 35;
      case 'comic':
        return 25;
      default:
        return 60;
    }
  }

  static double _readRating(CollectionItemEntity item) {
    final contentRating = item.content?.rating;
    if (contentRating != null && contentRating > 0) {
      return contentRating;
    }

    final value = item.rating?.toLowerCase().trim();
    switch (value) {
      case 'adoré':
      case 'adore':
      case 'loved':
        return 9;
      case 'aimé':
      case 'aime':
      case 'liked':
        return 7;
      case 'neutre':
      case 'ok':
        return 5;
      case 'détesté':
      case 'deteste':
      case 'disliked':
        return 2;
      default:
        return 0;
    }
  }

  static String _readOrigin(CollectionItemEntity item) {
    final countries = item.content?.productionCountries;
    if (countries != null && countries.isNotEmpty) {
      return countries.first;
    }
    final language = item.content?.originalLanguage;
    if (language == null || language.isEmpty) return 'Monde';
    switch (language) {
      case 'en':
        return 'USA/UK';
      case 'fr':
        return 'France';
      case 'ja':
        return 'Japon';
      case 'ko':
        return 'Corée';
      default:
        return language.toUpperCase();
    }
  }

  static List<RankValue> _topRankValues(Map<String, int> source, int limit) {
    final list = source.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return list
        .take(limit)
        .map((e) => RankValue(label: e.key, value: e.value.toDouble()))
        .toList();
  }

  static List<RankValue> _toPercentages(Map<String, int> source, int limit) {
    final top = _topRankValues(source, limit);
    final total = top.fold<double>(0, (sum, e) => sum + e.value);
    if (total <= 0) return top;
    return top
        .map((e) => RankValue(label: e.label, value: (e.value / total) * 100))
        .toList(growable: false);
  }

  static List<List<int>> _buildHeatmap(
    Map<DateTime, int> dayCount, {
    required DateTime now,
    required int weeks,
  }) {
    final start = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: (weeks * 7) - 1));

    final grid = List.generate(weeks, (_) => List<int>.filled(7, 0));
    for (var d = 0; d < weeks * 7; d++) {
      final date = start.add(Duration(days: d));
      final count = dayCount[date] ?? 0;
      final intensity = count == 0
          ? 0
          : count < 2
              ? 1
              : count < 4
                  ? 2
                  : count < 6
                      ? 3
                      : 4;
      final weekIndex = d ~/ 7;
      final dayIndex = d % 7;
      grid[weekIndex][dayIndex] = intensity;
    }

    return grid;
  }

  static int _computeCollectionScore({
    required int totalItems,
    required int distinctTypes,
    required int distinctGenres,
    required double avgRating,
    required int favorites,
    required int streak,
    required int unlockedBadges,
  }) {
    final volume = math.min(30, totalItems ~/ 3);
    final diversity = math.min(20, distinctTypes * 3 + distinctGenres);
    final quality = math.min(15, avgRating.round() + (favorites ~/ 2));
    final consistency = math.min(20, streak + (totalItems > 0 ? 5 : 0));
    final badgePower = math.min(15, unlockedBadges * 2);
    return (volume + diversity + quality + consistency + badgePower)
        .clamp(0, 100);
  }

  static String _scoreSummary(int score) {
    if (score >= 85) {
      return 'Collection élite : excellente régularité et diversité.';
    }
    if (score >= 65) {
      return 'Très bon niveau : continue sur ce rythme pour passer élite.';
    }
    if (score >= 40) {
      return 'Bon démarrage : augmente la diversité et la régularité.';
    }
    return 'Base en construction : ajoute des contenus et fixe des objectifs hebdo.';
  }

  static List<AiRecommendation> _buildAiRecommendations({
    required int totalItems,
    required int streak,
    required Map<String, int> genreCount,
    required int favorites,
    required double averageRating,
    required List<GoalProgress> activeGoals,
  }) {
    final recs = <AiRecommendation>[];

    if (totalItems < 15) {
      recs.add(
        const AiRecommendation(
          title: 'Consolide ta base',
          description:
              'Ajoute 5 nouveaux contenus cette semaine pour améliorer ton Collection Score.',
          priority: 'Haute',
        ),
      );
    }

    if (streak < 3) {
      recs.add(
        const AiRecommendation(
          title: 'Relance ton rythme',
          description:
              'Regarde un contenu aujourd’hui pour repartir sur une streak quotidienne.',
          priority: 'Haute',
        ),
      );
    }

    if (genreCount.length < 4) {
      recs.add(
        const AiRecommendation(
          title: 'Diversifie tes genres',
          description:
              'Explore au moins 2 nouveaux genres pour booster ton engagement.',
          priority: 'Moyenne',
        ),
      );
    }

    if (favorites < (totalItems / 5)) {
      recs.add(
        const AiRecommendation(
          title: 'Affûte tes favoris',
          description:
              'Marque tes meilleures œuvres en favoris pour personnaliser les prochains objectifs.',
          priority: 'Moyenne',
        ),
      );
    }

    if (averageRating > 8) {
      recs.add(
        const AiRecommendation(
          title: 'Passe en mode expert',
          description:
              'Ton niveau d’exigence est élevé : tente le challenge “Critique avancé”.',
          priority: 'Basse',
        ),
      );
    }

    if (activeGoals.isNotEmpty) {
      recs.add(
        AiRecommendation(
          title: 'Priorité objectif',
          description:
              'Concentre-toi sur « ${activeGoals.first.title} » pour un gain rapide de XP.',
          priority: 'Haute',
        ),
      );
    }

    return recs.take(4).toList(growable: false);
  }

  static List<ActivityEvent> _buildRecentActivities(
    List<CollectionItemEntity> items,
  ) {
    final sorted = [...items]..sort((a, b) {
        final ad = a.updatedAt ??
            a.addedAt ??
            a.watchedDate ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final bd = b.updatedAt ??
            b.addedAt ??
            b.watchedDate ??
            DateTime.fromMillisecondsSinceEpoch(0);
        return bd.compareTo(ad);
      });

    return sorted.take(8).map((item) {
      final date =
          item.updatedAt ?? item.addedAt ?? item.watchedDate ?? DateTime.now();
      final title = item.content?.title ?? 'Contenu #${item.contentId}';
      final subtitle = item.hasReview
          ? 'Review ajoutée'
          : item.isFavorite
              ? 'Ajouté aux favoris'
              : 'Ajout à la collection';
      final icon = item.hasReview
          ? '📝'
          : item.isFavorite
              ? '❤️'
              : '🎬';
      return ActivityEvent(
        title: title,
        subtitle: subtitle,
        date: date,
        icon: icon,
      );
    }).toList(growable: false);
  }

  static String _formatMinutes(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h <= 0) return '${m}m';
    return '${h}h ${m}m';
  }
}

/// Derived provider computing [ProgressionInsights] once per state change,
/// instead of recomputing it inline in `GamificationScreen.build()` (which
/// used to re-run this fairly heavy aggregation on every rebuild, including
/// rebuilds unrelated to collection/gamification data).
///
/// Riverpod caches this provider's output between rebuilds and only
/// recomputes it when one of the watched providers actually emits a new
/// state, so widgets that only need `insights` (not the raw collection or
/// gamification state) rebuild strictly less often.
final progressionInsightsProvider = Provider<ProgressionInsights>((ref) {
  final collectionState = ref.watch(collectionProvider);
  final gamificationState = ref.watch(gamificationProvider);
  final user = ref.watch(authProvider).user;

  return ProgressionInsights.from(
    items: collectionState.items,
    gamificationState: gamificationState,
    allBadges: gamificationState.allBadges,
    unlockedBadges: gamificationState.unlockedBadges,
    displayName: user?.displayName,
  );
});
