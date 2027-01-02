import 'dart:math' as math;

import '../../../../domain/entities/badge_entity.dart';
import '../../../../domain/entities/collection_item_entity.dart';
import '../../../../presentation/providers/gamification_provider.dart';

class GoalProgress {
  const GoalProgress({
    required this.id,
    required this.title,
    required this.current,
    required this.target,
    this.rewardXp,
    this.isVerified = true,
    required this.periodLabel,
    this.done = false,
  });

  final String id;
  final String title;
  final int current;
  final int target;
  final int? rewardXp;
  final bool isVerified;
  final String periodLabel;
  final bool done;

  double get progress {
    if (target <= 0) return 0;
    return (current / target).clamp(0.0, 1.0);
  }
}

class ScorePillar {
  const ScorePillar({
    required this.label,
    required this.score,
    required this.maxScore,
    required this.detail,
  });

  final String label;
  final int score;
  final int maxScore;
  final String detail;

  double get ratio => maxScore <= 0 ? 0 : (score / maxScore).clamp(0.0, 1.0);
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

const _memoryTagLabels = <String, String>{
  'enfance': 'Enfance',
  'adolescence': 'Ado',
  'adulte': 'Adulte',
  'voyage': 'Voyage',
  'famille': 'Famille',
  'soirée': 'Soirée',
  'récemment': 'Récemment',
};

class ProgressionInsights {
  const ProgressionInsights({
    required this.username,
    required this.totalXp,
    required this.currentLevel,
    required this.levelProgress,
    required this.xpToNextLevel,
    required this.currentStreak,
    required this.longestStreak,
    required this.totalItems,
    required this.movies,
    required this.series,
    required this.anime,
    required this.manga,
    required this.comics,
    required this.favorites,
    required this.totalRuntimeMinutes,
    required this.knownMovieRuntimeCount,
    required this.knownDatedMovieRuntimeCount,
    required this.averageRating,
    required this.watchedCount,
    required this.watchlistCount,
    required this.rewatchTotalCount,
    required this.reviewedCount,
    required this.memoryTaggedCount,
    required this.completionRatePercent,
    required this.collectionScore,
    required this.collectionScoreSummary,
    required this.scorePillars,
    required this.monthlyCounts,
    required this.genrePercents,
    required this.categoryPercents,
    required this.topGenres,
    required this.topOrigins,
    required this.byYear,
    required this.moodDistribution,
    required this.memoryTagDistribution,
    required this.decadeCounts,
    required this.weekdayActivity,
    required this.activityHeatmap,
    required this.activeGoals,
    required this.completedGoals,
    required this.aiRecommendations,
    required this.badges,
    required this.unlockedBadges,
    required this.inProgressBadges,
    required this.quizHistoryConfirmed,
    required this.availableQuizCount,
    required this.quizAttemptsCount,
    required this.quizAverageScore,
    required this.quizBestScore,
    required this.quizSolidCount,
    required this.cinephileArchetype,
    required this.cinephileSubtitle,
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
  final int currentStreak;
  final int longestStreak;

  final int totalItems;
  final int movies;
  final int series;
  final int anime;
  final int manga;
  final int comics;
  final int favorites;
  final int totalRuntimeMinutes;
  final int knownMovieRuntimeCount;
  final int knownDatedMovieRuntimeCount;
  final double averageRating;

  final int watchedCount;
  final int watchlistCount;
  final int rewatchTotalCount;
  final int reviewedCount;
  final int memoryTaggedCount;
  final int completionRatePercent;

  final int collectionScore;
  final String collectionScoreSummary;
  final List<ScorePillar> scorePillars;

  final List<int> monthlyCounts;
  final List<RankValue> genrePercents;
  final List<RankValue> categoryPercents;
  final List<RankValue> topGenres;
  final List<RankValue> topOrigins;
  final List<YearCount> byYear;
  final List<RankValue> moodDistribution;
  final List<RankValue> memoryTagDistribution;
  final List<RankValue> decadeCounts;
  final List<int> weekdayActivity;
  final List<List<int>> activityHeatmap;

  final List<GoalProgress> activeGoals;
  final List<GoalProgress> completedGoals;
  final List<AiRecommendation> aiRecommendations;

  final List<BadgeEntity> badges;
  final List<BadgeEntity> unlockedBadges;
  final List<BadgeEntity> inProgressBadges;

  final bool quizHistoryConfirmed;
  final int? availableQuizCount;
  final int quizAttemptsCount;
  final int quizAverageScore;
  final int quizBestScore;
  final int quizSolidCount;
  final String cinephileArchetype;
  final String cinephileSubtitle;

  final List<ActivityEvent> recentActivities;
  final List<CollectionItemEntity> ongoingSeries;

  final int monthRuntimeMinutes;
  final int weekRuntimeMinutes;
  final int todayRuntimeMinutes;

  String get totalXpText => totalXp.toString();

  String get totalTimeText =>
      knownMovieRuntimeCount == 0 ? '—' : _formatMinutes(totalRuntimeMinutes);

  String get monthTimeText => knownDatedMovieRuntimeCount == 0
      ? '—'
      : _formatMinutes(monthRuntimeMinutes);

  String get weekTimeText => knownDatedMovieRuntimeCount == 0
      ? '—'
      : _formatMinutes(weekRuntimeMinutes);

  String get todayTimeText => knownDatedMovieRuntimeCount == 0
      ? '—'
      : _formatMinutes(todayRuntimeMinutes);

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
      case 'anime_starter':
        return (anime / 1).clamp(0.0, 1.0);
      case 'memory_builder':
        return (memoryTaggedCount / 10).clamp(0.0, 1.0);
      case 'critic':
        return (reviewedCount / 10).clamp(0.0, 1.0);
      case 'streak_7':
        return (currentStreak / 7).clamp(0.0, 1.0);
      case 'quiz_wizard':
        return (quizBestScore / 100).clamp(0.0, 1.0);
      case '100_collection_club':
        return (totalItems / 100).clamp(0.0, 1.0);
      case 'consistency_master':
        return (currentStreak / 30).clamp(0.0, 1.0);
      case 'level_20':
        return (currentLevel / 20).clamp(0.0, 1.0);
      case '500_collection_club':
        return (totalItems / 500).clamp(0.0, 1.0);
      case 'genre_diversifier':
        return (topGenres.length / 15).clamp(0.0, 1.0);
      case 'legendary_collector':
        return (totalItems / 1000).clamp(0.0, 1.0);
      case 'level_50':
        return (currentLevel / 50).clamp(0.0, 1.0);
      case 'streak_365':
        return (currentStreak / 365).clamp(0.0, 1.0);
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
    List<Map<String, dynamic>>? confirmedQuizAttempts,
    int? availableQuizCount,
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
    var knownMovieRuntimeCount = 0;
    var knownDatedMovieRuntimeCount = 0;
    var monthRuntime = 0;
    var weekRuntime = 0;
    var todayRuntime = 0;
    var watchedCount = 0;
    var watchlistCount = 0;
    var rewatchTotalCount = 0;
    var reviewedCount = 0;
    var memoryTaggedCount = 0;

    final genreCount = <String, int>{};
    final originCount = <String, int>{};
    final yearlyCount = <int, int>{};
    final monthlyCount = List<int>.filled(12, 0);
    final weekdayActivity = List<int>.filled(7, 0);
    final dayCount = <DateTime, int>{};
    final moodCount = <String, int>{
      'Adoré': 0,
      'Aimé': 0,
      'Bof': 0,
      'Détesté': 0,
    };
    final memoryTagCount = <String, int>{};
    final decadeCount = <String, int>{
      '2020s': 0,
      '2010s': 0,
      '2000s': 0,
      '90s & -': 0,
    };

    final ratings = <double>[];
    final quizScores = <int>[];
    final quizIds = <String>{};
    var quizHistoryConfirmed = confirmedQuizAttempts != null;
    for (final attempt
        in confirmedQuizAttempts ?? const <Map<String, dynamic>>[]) {
      final id = attempt['quiz_id'];
      final score = attempt['score'];
      if (id is! String ||
          id.isEmpty ||
          !quizIds.add(id) ||
          score is! int ||
          score < 0 ||
          score > 100) {
        quizHistoryConfirmed = false;
        break;
      }
      quizScores.add(score);
    }
    if (!quizHistoryConfirmed) quizScores.clear();

    final monthStart = DateTime(now.year, now.month);
    final dayStart = DateTime(now.year, now.month, now.day);
    final weekStart = DateTime(now.year, now.month, now.day - now.weekday + 1);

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

      if (item.watchlist) {
        watchlistCount++;
      } else {
        watchedCount++;
      }
      rewatchTotalCount += item.rewatchCount ?? 0;
      if (item.hasReview) reviewedCount++;

      final memoryTag = item.memoryTag;
      if (memoryTag != null && memoryTag.trim().isNotEmpty) {
        memoryTaggedCount++;
        final label = _memoryTagLabels.entries
            .firstWhere(
              (e) => e.key.toLowerCase() == memoryTag.toLowerCase(),
              orElse: () => MapEntry(memoryTag, _capitalize(memoryTag)),
            )
            .value;
        if (label.isNotEmpty) {
          memoryTagCount[label] = (memoryTagCount[label] ?? 0) + 1;
        }
      }

      // Catalog film length is not measured playback time. Episode length,
      // watchlist entries and unknown metadata cannot contribute.
      final runtime = item.content?.runtime;
      final watchedDate =
          item.watchlist ? null : _validDate(item.watchedDate, now);
      if (!item.watchlist &&
          type == 'movie' &&
          runtime != null &&
          runtime > 0) {
        totalRuntime += runtime;
        knownMovieRuntimeCount++;
        if (watchedDate != null) {
          knownDatedMovieRuntimeCount++;
          if (!watchedDate.isBefore(monthStart)) monthRuntime += runtime;
          if (!watchedDate.isBefore(weekStart)) weekRuntime += runtime;
          if (!watchedDate.isBefore(dayStart)) todayRuntime += runtime;
        }
      }

      final sourceDate = watchedDate ?? _validDate(item.addedAt, now);
      if (sourceDate != null) {
        if (sourceDate.year == now.year) {
          monthlyCount[sourceDate.month - 1] += 1;
        }
        yearlyCount[sourceDate.year] = (yearlyCount[sourceDate.year] ?? 0) + 1;
        weekdayActivity[sourceDate.weekday - 1] += 1;
        final day = DateTime(sourceDate.year, sourceDate.month, sourceDate.day);
        dayCount[day] = (dayCount[day] ?? 0) + 1;
      }

      for (final genre in item.content?.genres ?? const <String>[]) {
        final g = genre.trim();
        if (g.isEmpty) continue;
        genreCount[g] = (genreCount[g] ?? 0) + 1;
      }

      for (final origin in {
        for (final country
            in item.content?.productionCountries ?? const <String>[])
          if (country.trim().isNotEmpty) country.trim(),
      }) {
        originCount[origin] = (originCount[origin] ?? 0) + 1;
      }

      switch (item.rating?.toLowerCase().trim()) {
        case 'adoré':
        case 'adore':
        case 'loved':
          moodCount['Adoré'] = (moodCount['Adoré'] ?? 0) + 1;
          break;
        case 'aimé':
        case 'aime':
        case 'liked':
          moodCount['Aimé'] = (moodCount['Aimé'] ?? 0) + 1;
          break;
        case 'bof':
        case 'neutre':
        case 'ok':
          moodCount['Bof'] = (moodCount['Bof'] ?? 0) + 1;
          break;
        case 'détesté':
        case 'deteste':
        case 'disliked':
          moodCount['Détesté'] = (moodCount['Détesté'] ?? 0) + 1;
          break;
      }

      final releaseYear = item.content?.releaseYear;
      if (releaseYear != null) {
        final bucket = releaseYear >= 2020
            ? '2020s'
            : releaseYear >= 2010
                ? '2010s'
                : releaseYear >= 2000
                    ? '2000s'
                    : '90s & -';
        decadeCount[bucket] = (decadeCount[bucket] ?? 0) + 1;
      }

      final rating = _readRating(item);
      if (rating > 0) ratings.add(rating);
    }

    final totalItems = normalizedItems.length;
    final avgRating = ratings.isEmpty
        ? 0.0
        : ratings.reduce((a, b) => a + b) / ratings.length;
    final completionRatePercent =
        totalItems == 0 ? 0 : (watchedCount * 100) ~/ totalItems;

    final normalizedTopGenres = _topRankValues(genreCount, 5);
    final normalizedTopOrigins = _topRankValues(originCount, 5);
    final memoryTagDistribution = _topRankValues(memoryTagCount, 5);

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
    final activeDays =
        weeks.fold<int>(0, (sum, w) => sum + w.where((v) => v > 0).length);

    final quizAttemptsCount = quizScores.length;
    final quizAverageScore = quizScores.isEmpty
        ? 0
        : (quizScores.reduce((a, b) => a + b) / quizScores.length).round();
    final quizBestScore = quizScores.isEmpty ? 0 : quizScores.reduce(math.max);
    final quizSolidCount = quizScores.where((s) => s >= 80).length;

    final watchGoal = GoalProgress(
      id: 'weekly_watch',
      title: 'Archive 10 films dans ta collection',
      current: movies.clamp(0, 10),
      target: 10,
      periodLabel: 'Collection',
      done: movies >= 10,
    );
    final reviewGoal = GoalProgress(
      id: 'monthly_reviews',
      title: 'Rédige 8 critiques personnelles',
      current: reviewedCount.clamp(0, 8),
      target: 8,
      periodLabel: 'Éditorial',
      done: reviewedCount >= 8,
    );
    final diversityGoal = GoalProgress(
      id: 'diversity',
      title: 'Explore 6 genres différents',
      current: genreCount.length.clamp(0, 6),
      target: 6,
      periodLabel: 'Découverte',
      done: genreCount.length >= 6,
    );
    final quizGoal = GoalProgress(
      id: 'quiz_expert',
      title: 'Réussis 3 quiz avec 80% ou plus',
      current: quizSolidCount.clamp(0, 3),
      target: 3,
      periodLabel: 'Quiz Studio',
      done: quizHistoryConfirmed && quizSolidCount >= 3,
      isVerified: quizHistoryConfirmed,
    );

    final goals = [watchGoal, reviewGoal, diversityGoal, quizGoal];
    final activeGoals = goals.where((g) => !g.done).toList(growable: false);
    final completedGoals = goals.where((g) => g.done).toList(growable: false);

    final distinctTypes = categoryCount.values.where((v) => v > 0).length;
    final currentStreak = gamificationState.currentStreak;
    final longestStreak =
        math.max(gamificationState.longestStreak, currentStreak);

    final volumePillar = math.min(25, totalItems * 2).toInt();
    final diversityPillar = math
        .min(25, distinctTypes * 3 + math.min(10, genreCount.length))
        .toInt();
    final regularityPillar =
        math.min(25, currentStreak * 2 + math.min(11, activeDays)).toInt();
    final masteryPillar = math
        .min(
          25,
          reviewedCount * 2 +
              memoryTaggedCount +
              math.min(8, quizSolidCount * 2 + unlockedBadges.length ~/ 2),
        )
        .toInt();
    final score =
        (volumePillar + diversityPillar + regularityPillar + masteryPillar)
            .clamp(0, 100)
            .toInt();

    final scorePillars = <ScorePillar>[
      ScorePillar(
        label: 'Volume',
        score: volumePillar,
        maxScore: 25,
        detail: '$totalItems œuvres archivées',
      ),
      ScorePillar(
        label: 'Diversité',
        score: diversityPillar,
        maxScore: 25,
        detail: '$distinctTypes formats • ${genreCount.length} genres',
      ),
      ScorePillar(
        label: 'Régularité',
        score: regularityPillar,
        maxScore: 25,
        detail: 'Série ${currentStreak}j • $activeDays j actifs',
      ),
      ScorePillar(
        label: 'Maîtrise',
        score: masteryPillar,
        maxScore: 25,
        detail: quizHistoryConfirmed
            ? '$reviewedCount avis • $quizSolidCount quiz ≥80%'
            : '$reviewedCount avis • Quiz non actualisés',
      ),
    ];

    final aiRecommendations = _buildAiRecommendations(
      totalItems: totalItems,
      streak: currentStreak,
      genreCount: genreCount,
      quizHistoryConfirmed: quizHistoryConfirmed,
      quizAttemptsCount: quizAttemptsCount,
      quizAverageScore: quizAverageScore,
      activeGoals: activeGoals,
    );

    final topFormat = categoryCount.entries
        .where((e) => e.value > 0)
        .fold<MapEntry<String, int>?>(null, (best, e) {
      if (best == null || e.value > best.value) return e;
      return best;
    })?.key;
    final topGenre =
        normalizedTopGenres.isEmpty ? null : normalizedTopGenres.first.label;

    final archetype = _buildCinephileArchetype(
      totalItems: totalItems,
      topFormat: topFormat,
      topGenre: topGenre,
      quizAverageScore: quizAverageScore,
      quizAttempts: quizAttemptsCount,
    );

    final recentActivities = _buildRecentActivities(normalizedItems, now);

    return ProgressionInsights(
      username: displayName?.trim().isNotEmpty ?? false
          ? displayName!.trim()
          : 'Cinéphile',
      totalXp: gamificationState.totalXp,
      currentLevel: gamificationState.currentLevel,
      levelProgress: gamificationState.levelProgress,
      xpToNextLevel: gamificationState.xpToNextLevel,
      currentStreak: currentStreak,
      longestStreak: longestStreak,
      totalItems: totalItems,
      movies: movies,
      series: series,
      anime: anime,
      manga: manga,
      comics: comics,
      favorites: favorites,
      totalRuntimeMinutes: totalRuntime,
      knownMovieRuntimeCount: knownMovieRuntimeCount,
      knownDatedMovieRuntimeCount: knownDatedMovieRuntimeCount,
      averageRating: avgRating,
      watchedCount: watchedCount,
      watchlistCount: watchlistCount,
      rewatchTotalCount: rewatchTotalCount,
      reviewedCount: reviewedCount,
      memoryTaggedCount: memoryTaggedCount,
      completionRatePercent: completionRatePercent,
      collectionScore: score,
      collectionScoreSummary: _scoreSummary(score),
      scorePillars: scorePillars,
      monthlyCounts: monthlyCount,
      genrePercents: genrePercents,
      categoryPercents: categoryPercents,
      topGenres: normalizedTopGenres,
      topOrigins: normalizedTopOrigins,
      byYear: byYear
          .take(8)
          .map((e) => YearCount(year: e.key, count: e.value))
          .toList(),
      moodDistribution: moodCount.entries
          .where((e) => e.value > 0)
          .map((e) => RankValue(label: e.key, value: e.value.toDouble()))
          .toList(),
      memoryTagDistribution: memoryTagDistribution,
      decadeCounts: decadeCount.entries
          .where((e) => e.value > 0)
          .map((e) => RankValue(label: e.key, value: e.value.toDouble()))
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
      quizHistoryConfirmed: quizHistoryConfirmed,
      availableQuizCount: availableQuizCount,
      quizAttemptsCount: quizAttemptsCount,
      quizAverageScore: quizAverageScore,
      quizBestScore: quizBestScore,
      quizSolidCount: quizSolidCount,
      cinephileArchetype: archetype.$1,
      cinephileSubtitle: archetype.$2,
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

  static String _capitalize(String value) {
    if (value.isEmpty) return value;
    return value[0].toUpperCase() + value.substring(1);
  }

  static double _readRating(CollectionItemEntity item) {
    final rating = item.content?.rating;
    return rating != null && rating.isFinite && rating > 0 && rating <= 10
        ? rating
        : 0;
  }

  static DateTime? _validDate(DateTime? date, DateTime now) =>
      date == null || date.isAfter(now) ? null : date.toLocal();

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
    final total = source.values.fold<int>(0, (sum, value) => sum + value);
    if (total <= 0) return const [];
    final shown = top.fold<double>(0, (sum, e) => sum + e.value);
    return [
      for (final e in top)
        if (e.value > 0)
          RankValue(label: e.label, value: e.value / total * 100),
      if (shown < total)
        RankValue(label: 'Autres', value: (total - shown) / total * 100),
    ];
  }

  static List<List<int>> _buildHeatmap(
    Map<DateTime, int> dayCount, {
    required DateTime now,
    required int weeks,
  }) {
    final startDay = now.day - (weeks * 7) + 1;

    final grid = List.generate(weeks, (_) => List<int>.filled(7, 0));
    for (var d = 0; d < weeks * 7; d++) {
      final date = DateTime(now.year, now.month, startDay + d);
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

  static String _scoreSummary(int score) {
    if (score >= 85) {
      return 'Collection élite : excellente régularité, diversité et maîtrise.';
    }
    if (score >= 65) {
      return 'Très bon niveau : continue sur ce rythme pour atteindre le rang élite.';
    }
    if (score >= 40) {
      return 'Bon démarrage : diversifie tes genres et complète quelques quiz.';
    }
    return 'Base en construction : ajoute des œuvres, rédige un avis ou lance un quiz.';
  }

  static List<AiRecommendation> _buildAiRecommendations({
    required int totalItems,
    required int streak,
    required Map<String, int> genreCount,
    required bool quizHistoryConfirmed,
    required int quizAttemptsCount,
    required int quizAverageScore,
    required List<GoalProgress> activeGoals,
  }) {
    final recs = <AiRecommendation>[];

    if (totalItems < 10) {
      recs.add(
        AiRecommendation(
          title: 'Consolide ta base',
          description:
              'Ajoute encore ${10 - totalItems} œuvres pour enrichir ton profil analytique.',
          priority: 'Haute',
        ),
      );
    }

    if (streak < 3) {
      recs.add(
        const AiRecommendation(
          title: 'Relance ta série',
          description:
              'Enregistre une œuvre ou termine un quiz aujourd\'hui pour bâtir ton rythme.',
          priority: 'Haute',
        ),
      );
    }

    if (quizHistoryConfirmed && quizAttemptsCount == 0) {
      recs.add(
        const AiRecommendation(
          title: 'Lance ton premier Quiz',
          description:
              'Teste tes connaissances sur tes œuvres préférées et découvre la récompense vérifiée dans le Quiz Studio.',
          priority: 'Haute',
        ),
      );
    } else if (quizHistoryConfirmed && quizAverageScore < 80) {
      recs.add(
        const AiRecommendation(
          title: 'Affûte ton score Quiz',
          description:
              'Vise au moins 80% de précision pour améliorer ton pilier Maîtrise.',
          priority: 'Moyenne',
        ),
      );
    }

    if (genreCount.length < 4) {
      recs.add(
        AiRecommendation(
          title: 'Diversifie tes genres',
          description:
              'Ajoute au moins ${4 - genreCount.length} nouveaux genres pour équilibrer ton radar.',
          priority: 'Moyenne',
        ),
      );
    }

    if (activeGoals.isNotEmpty) {
      recs.add(
        AiRecommendation(
          title: 'Objectif prioritaire',
          description:
              'Concentre-toi sur « ${activeGoals.first.title} » (+${activeGoals.first.rewardXp} XP).',
          priority: 'Haute',
        ),
      );
    }

    return recs.take(4).toList(growable: false);
  }

  static (String, String) _buildCinephileArchetype({
    required int totalItems,
    required String? topFormat,
    required String? topGenre,
    required int quizAverageScore,
    required int quizAttempts,
  }) {
    if (totalItems == 0 && quizAttempts == 0) {
      return (
        'Profil en démarrage',
        'Ajoute tes premières œuvres ou relève un quiz pour révéler ton ADN cinéphile.',
      );
    }

    final String title;
    if (quizAttempts >= 3 && quizAverageScore >= 85) {
      title = 'Érudit ${topGenre ?? "du Grand Écran"}';
    } else if (topFormat == 'Animes' || topFormat == 'Mangas') {
      title = 'Curateur ${topGenre ?? "Otaku"}';
    } else if (topFormat == 'Séries') {
      title = 'Architecte des Séries';
    } else if (topGenre != null) {
      title = 'Explorateur $topGenre';
    } else {
      title = 'Collectionneur Actif';
    }

    final parts = <String>[
      if (topFormat != null) 'Format dominant : $topFormat',
      if (topGenre != null) 'Genre phare : $topGenre',
      if (quizAttempts > 0) 'Précision Quiz : $quizAverageScore%',
    ];
    final subtitle = parts.isEmpty
        ? 'Ajoute des œuvres variées pour affiner ton profil.'
        : parts.join(' • ');

    return (title, subtitle);
  }

  static List<ActivityEvent> _buildRecentActivities(
    List<CollectionItemEntity> items,
    DateTime now,
  ) {
    final events = <ActivityEvent>[];
    for (final item in items) {
      final added = _validDate(item.addedAt, now);
      final updated = _validDate(item.updatedAt, now);
      final watched = item.watchlist ? null : _validDate(item.watchedDate, now);
      final date =
          [added, updated, watched].whereType<DateTime>().fold<DateTime?>(
                null,
                (latest, date) =>
                    latest == null || date.isAfter(latest) ? date : latest,
              );
      if (date == null) continue;
      final isUpdate =
          updated == date && (added == null || updated!.isAfter(added));
      final subtitle = isUpdate
          ? 'Contenu mis à jour'
          : watched == date && added != date
              ? 'Visionnage enregistré'
              : item.watchlist
                  ? 'Ajouté à voir'
                  : 'Ajout à la collection';
      events.add(ActivityEvent(
        title: item.title.isNotEmpty
            ? item.title
            : item.content?.title ?? 'Contenu #${item.contentId}',
        subtitle: subtitle,
        date: date,
        icon: '🎬',
      ),);
    }
    events.sort((a, b) => b.date.compareTo(a.date));
    return events.take(8).toList(growable: false);
  }

  static String _formatMinutes(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return h <= 0 ? '${m}m' : '${h}h ${m}m';
  }
}
