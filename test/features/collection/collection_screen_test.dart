import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/datasources/remote/firestore_user_service.dart';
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
      'CollectionNotifier computes stats correctly via single-pass refreshStats',
      () async {
    final items = [
      const CollectionItemEntity(
        id: 'c1',
        userId: 'u1',
        contentId: '101',
        contentType: 'movie',
        isFavorite: true,
        xpEarned: 50,
      ),
      const CollectionItemEntity(
        id: 'c2',
        userId: 'u1',
        contentId: '202',
        contentType: 'tv',
        review: 'Great show',
        xpEarned: 20,
      ),
      const CollectionItemEntity(
        id: 'c3',
        userId: 'u1',
        contentId: '303',
        contentType: 'anime',
        memoryTag: 'cult',
        isFavorite: true,
        xpEarned: 30,
      ),
    ];

    final notifier = CollectionNotifier(
      FakeBackendApiService(),
      gamification: GamificationEngine(firestore: FakeFirestoreUserService()),
    )
      // Seed items
      // ignore: invalid_use_of_protected_member
      ..state = CollectionState(items: items);
    await notifier.refreshStats();

    final stats = notifier.state.stats;
    expect(stats['total'], 3);
    expect(stats['movies'], 1);
    expect(stats['series'], 1);
    expect(stats['anime'], 1);
    expect(stats['withReview'], 1);
    expect(stats['withMemoryTag'], 1);
    expect(stats['favorites'], 2);
    expect(stats['totalXp'], 100);
  });
}

class FakeBackendApiService extends Fake implements BackendApiService {}

class FakeFirestoreUserService extends Fake implements FirestoreUserService {}
