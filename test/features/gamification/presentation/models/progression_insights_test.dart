import 'package:collect_story/data/models/collection_item_model.dart';
import 'package:collect_story/domain/entities/badge_entity.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/domain/entities/content_entity.dart';
import 'package:collect_story/features/gamification/presentation/models/progression_insights.dart';
import 'package:collect_story/presentation/providers/gamification_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CollectionItemEntity makeItem({
    required String id,
    required String type,
    required String genre,
    required bool favorite,
    DateTime? addedAt,
  }) {
    return CollectionItemEntity(
      id: id,
      userId: 'u1',
      contentId: 'c$id',
      contentType: type,
      isFavorite: favorite,
      addedAt: addedAt,
      content: ContentEntity(
        id: 'c$id',
        title: 'Item $id',
        type: type,
        genres: [genre],
        runtime: type == 'movie' ? 120 : 45,
        rating: 8,
        originalLanguage: 'en',
      ),
    );
  }

  test('local goals do not invent an XP payment', () {
    final insights = ProgressionInsights.from(
      items: const [],
      gamificationState: const GamificationState(),
      allBadges: const [],
      unlockedBadges: const [],
    );
    expect(insights.activeGoals.every((goal) => goal.rewardXp == null), isTrue);
    expect(
      insights.aiRecommendations
          .every((item) => !item.description.contains('+60 XP')),
      isTrue,
    );
  });
  test('legacy collection quiz fields are not authoritative attempts', () {
    final insights = ProgressionInsights.from(
      items: [
        const CollectionItemEntity(
          id: 'legacy',
          userId: 'u1',
          contentId: '42',
          contentType: 'movie',
          quizCompleted: true,
          quizScore: 90,
        ),
      ],
      gamificationState: const GamificationState(),
      allBadges: const [],
      unlockedBadges: const [],
    );
    expect(insights.quizAttemptsCount, 0);
  });
  test('confirmed quiz history is used without legacy duplication', () {
    final insights = ProgressionInsights.from(
      items: [
        const CollectionItemEntity(
          id: 'legacy',
          userId: 'u1',
          contentId: '42',
          contentType: 'movie',
          quizCompleted: true,
          quizScore: 100,
        ),
      ],
      confirmedQuizAttempts: [
        {'quiz_id': 'a', 'score': 80},
        {'quiz_id': 'b', 'score': 60},
      ],
      availableQuizCount: 4,
      gamificationState: const GamificationState(),
      allBadges: const [],
      unlockedBadges: const [],
    );
    expect(insights.quizHistoryConfirmed, isTrue);
    expect(insights.quizAttemptsCount, 2);
    expect(insights.quizAverageScore, 70);
    expect(insights.quizBestScore, 80);
    expect(insights.availableQuizCount, 4);
    expect(
      insights.activeGoals.firstWhere((g) => g.id == 'quiz_expert').current,
      1,
    );
  });
  test('malformed or duplicate quiz history is not presented as verified zero',
      () {
    final insights = ProgressionInsights.from(
      items: const [],
      confirmedQuizAttempts: [
        {'quiz_id': 'a', 'score': 90},
        {'quiz_id': 'a', 'score': 90},
      ],
      gamificationState: const GamificationState(),
      allBadges: const [],
      unlockedBadges: const [],
    );
    expect(insights.quizHistoryConfirmed, isFalse);
    expect(
      insights.activeGoals.firstWhere((g) => g.id == 'quiz_expert').isVerified,
      isFalse,
    );
  });
  test('unknown watch state supplies no viewed count or viewing duration', () {
    final item = CollectionItemModel.fromJson({
      'id': 'movie_42',
      'userId': 'u1',
      'contentId': '42',
      'contentType': 'movie',
      'title': 'Synthetic',
      'watchedDate': DateTime(2026, 12, 31).toIso8601String(),
      'content': {
        'id': '42',
        'title': 'Synthetic',
        'type': 'movie',
        'runtime': 95,
      },
    });
    final insights = ProgressionInsights.from(
      items: [item],
      gamificationState: const GamificationState(),
      allBadges: const [],
      unlockedBadges: const [],
    );
    expect(insights.watchedCount, 0);
    expect(insights.watchlistCount, 0);
    expect(insights.totalRuntimeMinutes, 0);
  });

  test('unknown metadata and watchlist never invent viewing time or activity',
      () {
    const missing = CollectionItemEntity(
      id: 'a',
      userId: 'u1',
      contentId: 'a',
      contentType: 'movie',
      rating: 'adoré',
    );
    const queued = CollectionItemEntity(
      id: 'b',
      userId: 'u1',
      contentId: 'b',
      contentType: 'movie',
      watchlist: true,
      content: ContentEntity(
        id: 'b',
        title: 'Queued',
        type: 'movie',
        runtime: 120,
        originalLanguage: 'en',
      ),
    );
    final insights = ProgressionInsights.from(
      items: [missing, queued],
      gamificationState: const GamificationState(),
      allBadges: const [],
      unlockedBadges: const [],
    );
    expect(insights.totalRuntimeMinutes, 0);
    expect(insights.totalTimeText, '—');
    expect(insights.averageRating, 0);
    expect(insights.recentActivities, isEmpty);
    expect(insights.activeDays, 0);
    expect(insights.topOrigins, isEmpty);
  });
  test('known durations count only watched films, not series episode length',
      () {
    final now = DateTime.now();
    final film = CollectionItemEntity(
      id: 'a',
      userId: 'u1',
      contentId: 'a',
      contentType: 'movie',
      watchedDate: DateTime(now.year, now.month, now.day),
      content: const ContentEntity(
        id: 'a',
        title: 'Known film',
        type: 'movie',
        runtime: 90,
        rating: 7.5,
        productionCountries: ['FR'],
      ),
    );
    const series = CollectionItemEntity(
      id: 's',
      userId: 'u1',
      contentId: 's',
      contentType: 'tv',
      content: ContentEntity(id: 's', title: 'Series', type: 'tv', runtime: 40),
    );
    final insights = ProgressionInsights.from(
      items: [film, series],
      gamificationState: const GamificationState(),
      allBadges: const [],
      unlockedBadges: const [],
    );
    expect(insights.totalRuntimeMinutes, 90);
    expect(insights.todayRuntimeMinutes, 90);
    expect(insights.averageRating, 7.5);
    expect(insights.topOrigins.map((r) => r.label), ['FR']);
  });
  test('future dates and missing watched dates do not create period durations',
      () {
    final future = DateTime.now().add(const Duration(days: 3));
    final item = CollectionItemEntity(
      id: 'future',
      userId: 'u1',
      contentId: 'future',
      contentType: 'movie',
      addedAt: future,
      watchedDate: future,
      updatedAt: future,
      content: const ContentEntity(
        id: 'future',
        title: 'Film',
        type: 'movie',
        runtime: 100,
      ),
    );
    final insights = ProgressionInsights.from(
      items: [item],
      gamificationState: const GamificationState(),
      allBadges: const [],
      unlockedBadges: const [],
    );
    expect(insights.totalRuntimeMinutes, 100);
    expect(insights.todayRuntimeMinutes, 0);
    expect(insights.todayTimeText, '—');
    expect(insights.recentActivities, isEmpty);
    expect(insights.activeDays, 0);
  });

  test('genre shares include the omitted genres in the denominator', () {
    final insights = ProgressionInsights.from(
      items: List.generate(
        8,
        (i) => makeItem(
          id: '$i',
          type: 'movie',
          genre: 'Genre $i',
          favorite: false,
        ),
      ),
      gamificationState: const GamificationState(),
      allBadges: const [],
      unlockedBadges: const [],
    );
    expect(insights.genrePercents.length, 6);
    expect(insights.genrePercents.first.value, 12.5);
    expect(insights.genrePercents.last.label, 'Autres');
    expect(insights.genrePercents.last.value, 37.5);
    expect(
      insights.genrePercents.fold<double>(0, (sum, entry) => sum + entry.value),
      100,
    );
  });

  test('recent update does not falsely claim a review or favorite event', () {
    final now = DateTime.now();
    final item = CollectionItemEntity(
      id: 'review',
      userId: 'u1',
      contentId: 'review',
      contentType: 'movie',
      isFavorite: true,
      addedAt: now.subtract(const Duration(days: 2)),
      updatedAt: now.subtract(const Duration(days: 1)),
    );
    final insights = ProgressionInsights.from(
      items: [item],
      gamificationState: const GamificationState(),
      allBadges: const [],
      unlockedBadges: const [],
    );
    expect(insights.recentActivities.single.subtitle, 'Contenu mis à jour');
  });
  test('computes score in valid range', () {
    final insights = ProgressionInsights.from(
      items: [
        makeItem(id: '1', type: 'movie', genre: 'Action', favorite: true),
        makeItem(id: '2', type: 'tv', genre: 'Drama', favorite: false),
      ],
      gamificationState: const GamificationState(totalXp: 420, currentLevel: 3),
      allBadges: BadgeEntity.predefinedBadges,
      unlockedBadges: const [],
      displayName: 'Test User',
    );

    expect(insights.collectionScore, greaterThanOrEqualTo(0));
    expect(insights.collectionScore, lessThanOrEqualTo(100));
  });

  test('builds five weekday bars and 12 weeks heatmap', () {
    final insights = ProgressionInsights.from(
      items: [
        makeItem(
          id: '1',
          type: 'movie',
          genre: 'Action',
          favorite: false,
          addedAt: DateTime.now().subtract(const Duration(days: 1)),
        ),
      ],
      gamificationState: const GamificationState(),
      allBadges: BadgeEntity.predefinedBadges,
      unlockedBadges: const [],
    );

    expect(insights.weekdayActivity.length, 7);
    expect(insights.activityHeatmap.length, 12);
    expect(insights.activityHeatmap.first.length, 7);
  });

  test('creates recommendations when streak is low', () {
    final insights = ProgressionInsights.from(
      items: [
        makeItem(id: '1', type: 'movie', genre: 'Action', favorite: false),
      ],
      gamificationState: const GamificationState(),
      allBadges: BadgeEntity.predefinedBadges,
      unlockedBadges: const [],
    );

    expect(
      insights.aiRecommendations
          .any((r) => r.title.contains('Relance ta série')),
      isTrue,
    );
  });

  test('goal split includes active and completed states', () {
    final insights = ProgressionInsights.from(
      items: List.generate(
        12,
        (i) => makeItem(
          id: '$i',
          type: 'movie',
          genre: i.isEven ? 'Action' : 'Drama',
          favorite: i % 3 == 0,
        ),
      ),
      gamificationState: const GamificationState(currentStreak: 5),
      allBadges: BadgeEntity.predefinedBadges,
      unlockedBadges: const [],
    );

    expect(insights.activeGoals.isNotEmpty, isTrue);
    expect(insights.completedGoals.length + insights.activeGoals.length, 4);
  });

  test('local collection and one perfect quiz do not imply confirmed badges',
      () {
    const queued = CollectionItemEntity(
      id: 'q',
      userId: 'u1',
      contentId: 'q',
      contentType: 'movie',
      watchlist: true,
    );
    final insights = ProgressionInsights.from(
      items: [queued],
      gamificationState: const GamificationState(),
      allBadges: BadgeEntity.predefinedBadges,
      unlockedBadges: const [],
      confirmedQuizAttempts: [
        {'quiz_id': 'q', 'score': 100},
      ],
    );
    for (final id in ['first_watch', 'quiz_wizard', 'genre_diversifier']) {
      expect(insights.progressForBadge(BadgeEntity.getById(id)!), isNull);
    }
  });

  test('streak badge progress follows the current streak', () {
    final insights = ProgressionInsights.from(
      items: const [],
      gamificationState: const GamificationState(
        currentStreak: 3,
        badgeProgress: {
          'streak_7': BadgeQualification(current: 3, target: 7, maxBonus: 75),
        },
      ),
      allBadges: BadgeEntity.predefinedBadges,
      unlockedBadges: const [],
    );
    final streak =
        BadgeEntity.predefinedBadges.firstWhere((b) => b.id == 'streak_7');

    expect(insights.progressForBadge(streak), closeTo(3 / 7, 0.001));
  });

  test('activity events keep the stored item title when the catalog misses it',
      () {
    final noCatalog = CollectionItemEntity(
      id: 's1',
      userId: 'u1',
      contentId: 'c-legacy',
      contentType: 'movie',
      title: 'Mon film sauvegardé',
      addedAt: DateTime(2026, 12, 20),
    );
    final insights = ProgressionInsights.from(
      items: [noCatalog],
      gamificationState: const GamificationState(),
      allBadges: BadgeEntity.predefinedBadges,
      unlockedBadges: const [],
    );

    expect(insights.recentActivities.first.title, 'Mon film sauvegardé');
  });

  test('collection score is the sum of its four pillars', () {
    final insights = ProgressionInsights.from(
      items: [
        makeItem(id: '1', type: 'movie', genre: 'Action', favorite: false),
        makeItem(id: '2', type: 'anime', genre: 'Drama', favorite: false),
      ],
      gamificationState: const GamificationState(currentStreak: 2),
      allBadges: BadgeEntity.predefinedBadges,
      unlockedBadges: const [],
    );

    expect(insights.scorePillars.length, 4);
    expect(
      insights.collectionScore,
      insights.scorePillars.fold<int>(0, (sum, p) => sum + p.score),
    );
  });
}
