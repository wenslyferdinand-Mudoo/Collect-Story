import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/services/gamification_engine.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

class MockBackendApiService extends Mock implements BackendApiService {}

class MockGamificationEngine extends Mock implements GamificationEngine {}

void main() {
  group('CollectionNotifier.refreshStats', () {
    test('computes all statistics accurately in a single pass', () async {
      final mockApi = MockBackendApiService();
      final mockGamification = MockGamificationEngine();
      final notifier = CollectionNotifier(
        mockApi,
        gamification: mockGamification,
      );

      final items = [
        const CollectionItemEntity(
          id: '1',
          userId: 'u1',
          contentId: '101',
          contentType: 'movie',
          review: 'Great movie',
          isFavorite: true,
          xpEarned: 20,
        ),
        const CollectionItemEntity(
          id: '2',
          userId: 'u1',
          contentId: '102',
          contentType: 'tv',
          memoryTag: 'Childhood',
          xpEarned: 30,
        ),
        const CollectionItemEntity(
          id: '3',
          userId: 'u1',
          contentId: '103',
          contentType: 'anime',
          review: 'Amazing anime',
          memoryTag: 'Vacation',
          isFavorite: true,
          xpEarned: 50,
        ),
        const CollectionItemEntity(
          id: '4',
          userId: 'u1',
          contentId: '104',
          contentType: 'manga',
          xpEarned: 15,
        ),
      ];

      notifier.state = CollectionState(items: items);

      await notifier.refreshStats();

      final stats = notifier.state.stats;
      expect(stats['total'], 4);
      expect(stats['movies'], 1);
      expect(stats['series'], 1);
      expect(stats['anime'], 1);
      expect(stats['withReview'], 2);
      expect(stats['withMemoryTag'], 2);
      expect(stats['favorites'], 2);
      expect(stats['totalXp'], 115);

      notifier.dispose();
    });

    test('handles empty collection gracefully', () async {
      final mockApi = MockBackendApiService();
      final mockGamification = MockGamificationEngine();
      final notifier = CollectionNotifier(
        mockApi,
        gamification: mockGamification,
      )..state = const CollectionState();

      await notifier.refreshStats();

      final stats = notifier.state.stats;
      expect(stats['total'], 0);
      expect(stats['movies'], 0);
      expect(stats['series'], 0);
      expect(stats['anime'], 0);
      expect(stats['withReview'], 0);
      expect(stats['withMemoryTag'], 0);
      expect(stats['favorites'], 0);
      expect(stats['totalXp'], 0);

      notifier.dispose();
    });
  });
}
