import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/services/gamification_engine.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/domain/entities/content_entity.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeBackendApiService extends Fake implements BackendApiService {}

class _FakeGamificationEngine extends Fake implements GamificationEngine {}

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
      'CollectionState filters by type, tag, and search query simultaneously (fast single-pass)',
      () {
    final items = [
      const CollectionItemEntity(
        id: 'c1',
        userId: 'u1',
        contentId: '101',
        contentType: 'tv',
        memoryTag: 'teen',
        content:
            ContentEntity(id: '101', title: 'Dark Season 1', type: 'series'),
      ),
      const CollectionItemEntity(
        id: 'c2',
        userId: 'u1',
        contentId: '102',
        contentType: 'series',
        memoryTag: 'teen',
        content:
            ContentEntity(id: '102', title: 'Stranger Things', type: 'series'),
      ),
      const CollectionItemEntity(
        id: 'c3',
        userId: 'u1',
        contentId: '103',
        contentType: 'movie',
        memoryTag: 'teen',
        content: ContentEntity(id: '103', title: 'Dark City', type: 'movie'),
      ),
    ];

    // No filters applied should return the identical list (fast path)
    final noFilterState = CollectionState(items: items);
    expect(identical(noFilterState.filteredItems, items), isTrue);

    // Filter matching type ('series' matches 'tv'/'series') + memory tag + query
    final combinedState = CollectionState(
      items: items,
      selectedType: 'series',
      selectedMemoryTag: 'teen',
      searchQuery: 'dark',
    );
    expect(combinedState.filteredItems.length, 1);
    expect(combinedState.filteredItems.first.id, 'c1');
  });

  test('CollectionNotifier computes single-pass aggregated stats correctly',
      () async {
    final items = [
      const CollectionItemEntity(
        id: 'm1',
        userId: 'u1',
        contentId: '1',
        contentType: 'movie',
        isFavorite: true,
        xpEarned: 25,
        review: 'Super film',
      ),
      const CollectionItemEntity(
        id: 's1',
        userId: 'u1',
        contentId: '2',
        contentType: 'tv',
        memoryTag: 'vacances',
        xpEarned: 15,
      ),
      const CollectionItemEntity(
        id: 'a1',
        userId: 'u1',
        contentId: '3',
        contentType: 'anime',
        isFavorite: true,
        xpEarned: 20,
      ),
    ];

    final notifier = CollectionNotifier(
      _FakeBackendApiService(),
      gamification: _FakeGamificationEngine(),
    )..state = CollectionState(items: items);

    await notifier.refreshStats();

    expect(notifier.state.stats['total'], 3);
    expect(notifier.state.stats['movies'], 1);
    expect(notifier.state.stats['series'], 1);
    expect(notifier.state.stats['anime'], 1);
    expect(notifier.state.stats['withReview'], 1);
    expect(notifier.state.stats['withMemoryTag'], 1);
    expect(notifier.state.stats['favorites'], 2);
    expect(notifier.state.stats['totalXp'], 60);
  });
}
