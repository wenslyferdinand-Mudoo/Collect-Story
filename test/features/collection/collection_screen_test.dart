import 'dart:async';

import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/services/gamification_engine.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/domain/entities/content_entity.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:dio/dio.dart';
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

  test('CollectionNotifier loads every cursor page beyond 50 items', () async {
    final api = PaginatedFakeBackendApiService();
    final notifier = CollectionNotifier(
      api,
      ownerId: 'u1',
      gamification: FakeGamificationEngine(),
      cacheEnabled: false,
    );

    await notifier.loadCollection();

    expect(api.calls, 2);
    expect(notifier.currentState.items.length, 120);
    expect(notifier.currentState.totalCount, 120);
    expect(notifier.currentState.items.first.id, 'movie_000');
    expect(notifier.currentState.items.last.id, 'movie_119');
  });

  test('Collection progression never accepts malformed or another owner XP',
      () async {
    final engine = FakeGamificationEngine();
    final notifier = CollectionNotifier(
      FakeBackendApiService(),
      ownerId: 'u1',
      gamification: engine,
      cacheEnabled: false,
    );
    addTearDown(notifier.dispose);
    await notifier.refreshStats();
    expect(notifier.currentState.stats['totalXp'], 42);
    expect(notifier.currentState.hasConfirmedXp, isTrue);
    engine.response = {'userId': 'u1', 'ok': true};
    await notifier.refreshStats();
    expect(notifier.currentState.stats['totalXp'], 42);
    expect(notifier.currentState.hasConfirmedXp, isFalse);
    engine.response = {'userId': 'u2', 'total_xp': 900};
    await notifier.refreshStats();
    expect(notifier.currentState.stats['totalXp'], 42);
  });

  test('Collection load and local metrics do not wait on progression network',
      () async {
    final engine = FakeGamificationEngine();
    final pending = Completer<Map<String, dynamic>>();
    engine.pending = pending;
    final notifier = CollectionNotifier(PaginatedFakeBackendApiService(),
        ownerId: 'u1', gamification: engine, cacheEnabled: false,);
    addTearDown(notifier.dispose);
    await notifier.loadCollection().timeout(const Duration(seconds: 1));
    expect(notifier.currentState.items.length, 120);
    expect(notifier.currentState.stats['total'], 120);
    expect(notifier.currentState.stats['totalXp'], isNull);
    expect(notifier.currentState.hasConfirmedXp, isFalse);
    engine.pending = null;
    engine.response = {'userId': 'u1', 'total_xp': 88};
    await notifier.refreshStats();
    pending.complete({'userId': 'u1', 'total_xp': 10});
    await Future<void>.delayed(Duration.zero);
    expect(notifier.currentState.stats['totalXp'], 88);
    expect(notifier.currentState.hasConfirmedXp, isTrue);
  });

  test(
      'CollectionNotifier refreshStats calculates correct metrics for empty and populated items',
      () async {
    final notifier = CollectionNotifier(
      FakeBackendApiService(),
      ownerId: 'u1',
      gamification: FakeGamificationEngine(),
    );

    // Initially empty
    await notifier.refreshStats();
    expect(notifier.currentState.stats, {
      'total': 0,
      'movies': 0,
      'series': 0,
      'anime': 0,
      'withReview': 0,
      'withMemoryTag': 0,
      'favorites': 0,
      'totalXp': 42,
    });

    final testItems = [
      const CollectionItemEntity(
        id: '1',
        userId: 'u1',
        contentId: '101',
        contentType: 'movie',
        isFavorite: true,
        review: 'Super film',
        memoryTag: 'nostalgie',
        xpEarned: 25,
      ),
      const CollectionItemEntity(
        id: '2',
        userId: 'u1',
        contentId: '202',
        contentType: 'tv',
        xpEarned: 15,
      ),
      const CollectionItemEntity(
        id: '3',
        userId: 'u1',
        contentId: '303',
        contentType: 'anime',
        isFavorite: true,
        review: 'Incroyable',
        xpEarned: 30,
      ),
    ];

    notifier.setItemsForTesting(testItems);
    await notifier.refreshStats();

    expect(notifier.currentState.stats, {
      'total': 3,
      'movies': 1,
      'series': 1,
      'anime': 1,
      'withReview': 2,
      'withMemoryTag': 1,
      'favorites': 2,
      'totalXp': 42,
    });
  });
}

class FakeBackendApiService extends Fake implements BackendApiService {}

class FakeGamificationEngine extends Fake implements GamificationEngine {
  Map<String, dynamic> response = {'userId': 'u1', 'total_xp': 42};
  Completer<Map<String, dynamic>>? pending;
  @override
  Future<Map<String, dynamic>> getAuthoritativeStats() async {
    final request = pending;
    if (request != null) return request.future;
    return response;
  }
}

extension CollectionNotifierTestExt on CollectionNotifier {
  CollectionState get currentState => state;
  void setItemsForTesting(List<CollectionItemEntity> items) {
    state = state.copyWith(items: items, totalCount: items.length);
  }
}

class PaginatedFakeBackendApiService extends Fake implements BackendApiService {
  int calls = 0;

  @override
  Future<Response<Map<String, dynamic>>> getUserCollections({
    int limit = 100,
    String? startAfter,
  }) async {
    calls++;
    final start = startAfter == null
        ? 0
        : int.parse(startAfter.substring('movie_'.length)) + 1;
    final end = (start + limit).clamp(0, 120).toInt();
    final items = List.generate(end - start, (offset) {
      final index = start + offset;
      return <String, dynamic>{
        'id': 'movie_${index.toString().padLeft(3, '0')}',
        'userId': 'u1',
        'contentId': '${index + 1}',
        'contentType': 'movie',
        'title': 'Item $index',
        'addedAt': DateTime.utc(2026, 1, 1)
            .add(Duration(seconds: 120 - index))
            .toIso8601String(),
      };
    });
    final hasMore = end < 120;
    return Response<Map<String, dynamic>>(
      requestOptions: RequestOptions(path: '/api/v1/collections/'),
      statusCode: 200,
      data: {
        'collections': items,
        'has_more': hasMore,
        'next_cursor': hasMore ? items.last['id'] : null,
      },
    );
  }
}
