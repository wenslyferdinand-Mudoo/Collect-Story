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

  test('streak badge progress follows the current streak', () {
    final insights = ProgressionInsights.from(
      items: const [],
      gamificationState: const GamificationState(currentStreak: 3),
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
