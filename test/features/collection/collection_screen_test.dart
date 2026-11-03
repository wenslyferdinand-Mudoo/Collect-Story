import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/services/gamification_engine.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/domain/entities/content_entity.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CollectionState filters by type and search query', () {
    final now = DateTime.now();
    final items = [
      CollectionItemEntity(
        id: 'c1',
        userId: 'u1',
        contentId: '101',
        contentType: 'movie',
        addedAt: now,
        content: const ContentEntity(
          id: '101',
          title: 'Interstellar',
          type: 'movie',
        ),
      ),
      CollectionItemEntity(
        id: 'c2',
        userId: 'u1',
        contentId: '202',
        contentType: 'tv',
        addedAt: now.subtract(const Duration(days: 1)),
        content: const ContentEntity(
          id: '202',
          title: 'Dark',
          type: 'series',
        ),
      ),
    ];

    final byType = CollectionState(items: items, selectedType: 'movie');
    expect(byType.filteredItems.length, 1);
    expect(byType.filteredItems.first.content?.title, 'Interstellar');

    final bySearch = CollectionState(items: items, searchQuery: 'dark');
    expect(bySearch.filteredItems.length, 1);
    expect(bySearch.filteredItems.first.content?.title, 'Dark');
  });

  test('CollectionState filters by memory tag', () {
    final items = [
      const CollectionItemEntity(
        id: 'c1',
        userId: 'u1',
        contentId: '101',
        contentType: 'movie',
        memoryTag: 'enfance',
      ),
      const CollectionItemEntity(
        id: 'c2',
        userId: 'u1',
        contentId: '202',
        contentType: 'movie',
        memoryTag: 'adulte',
      ),
    ];

    final state = CollectionState(items: items, selectedMemoryTag: 'enfance');
    expect(state.filteredItems.length, 1);
    expect(state.filteredItems.first.id, 'c1');
  });

  test(
      'CollectionNotifier refreshStats calculates all counts and XP accurately in single pass',
      () async {
    final notifier = CollectionNotifier(
      FakeBackendApiService(),
      gamification: FakeGamificationEngine(),
    );

    // Initially empty
    await notifier.refreshStats();
    expect(notifier.state.stats, {
      'total': 0,
      'movies': 0,
      'series': 0,
      'anime': 0,
      'withReview': 0,
      'withMemoryTag': 0,
      'favorites': 0,
      'totalXp': 0,
    });

    final testItems = [
      const CollectionItemEntity(
        id: '1',
        userId: 'u1',
        contentId: '101',
        contentType: 'movie',
        isFavorite: true,
        review: 'Super film!',
        memoryTag: 'cinema_paris',
        xpEarned: 50,
      ),
      const CollectionItemEntity(
        id: '2',
        userId: 'u1',
        contentId: '102',
        contentType: 'tv',
        xpEarned: 30,
      ),
      const CollectionItemEntity(
        id: '3',
        userId: 'u1',
        contentId: '103',
        contentType: 'anime',
        isFavorite: true,
        review: 'Chef d oeuvre',
        xpEarned: 40,
      ),
      const CollectionItemEntity(
        id: '4',
        userId: 'u1',
        contentId: '104',
        contentType: 'manga',
        memoryTag: 'lu_au_japon',
        xpEarned: 20,
      ),
    ];

    notifier.state = notifier.state.copyWith(items: testItems);
    await notifier.refreshStats();

    expect(notifier.state.stats['total'], 4);
    expect(notifier.state.stats['movies'], 1);
    expect(notifier.state.stats['series'], 1);
    expect(notifier.state.stats['anime'], 1);
    expect(notifier.state.stats['withReview'], 2);
    expect(notifier.state.stats['withMemoryTag'], 2);
    expect(notifier.state.stats['favorites'], 2);
    expect(notifier.state.stats['totalXp'], 140);
  });
}

class FakeBackendApiService extends Fake implements BackendApiService {}

class FakeGamificationEngine extends Fake implements GamificationEngine {}
