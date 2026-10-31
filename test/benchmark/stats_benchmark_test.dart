import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/services/gamification_engine.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Benchmark collection stats computation and verify accuracy', () {
    final items = List<CollectionItemEntity>.generate(
      5000,
      (i) => CollectionItemEntity(
        id: 'item_$i',
        userId: 'user_1',
        contentId: '$i',
        contentType: switch (i % 5) {
          0 => 'movie',
          1 => 'tv',
          2 => 'anime',
          3 => 'manga',
          _ => 'comic',
        },
        review: i % 3 == 0 ? 'Great movie!' : null,
        memoryTag: i % 4 == 0 ? 'Cinema' : null,
        isFavorite: i % 7 == 0,
        xpEarned: (i % 50) + 10,
        addedAt: DateTime.now(),
      ),
    );

    final notifier = CollectionNotifier(
      FakeBackendApiService(),
      gamification: FakeGamificationEngine(),
    );

    // Legacy multi-pass benchmark
    final stopwatchMulti = Stopwatch()..start();
    for (var run = 0; run < 100; run++) {
      // ignore: unused_local_variable
      final stats = <String, dynamic>{
        'total': items.length,
        'movies': items.where((i) => i.contentType == 'movie').length,
        'series': items.where((i) => i.contentType == 'tv').length,
        'anime': items.where((i) => i.contentType == 'anime').length,
        'withReview': items.where((i) => i.hasReview).length,
        'withMemoryTag': items.where((i) => i.hasMemoryTag).length,
        'favorites': items.where((i) => i.isFavorite).length,
        'totalXp': items.fold<int>(0, (sum, i) => sum + i.xpEarned),
      };
    }
    stopwatchMulti.stop();

    // Single-pass benchmark
    final stopwatchSingle = Stopwatch()..start();
    for (var run = 0; run < 100; run++) {
      notifier.computeStatsForTesting(items);
    }
    stopwatchSingle.stop();

    // ignore: avoid_print
    print(
      'Multi-pass (legacy) duration for 100 runs: ${stopwatchMulti.elapsedMilliseconds} ms',
    );
    // ignore: avoid_print
    print(
      '⚡ Optimized single-pass duration for 100 runs: ${stopwatchSingle.elapsedMilliseconds} ms',
    );

    final stats = notifier.computeStatsForTesting(items);
    expect(stats['total'], 5000);
    expect(stats['movies'], 1000);
    expect(stats['series'], 1000);
    expect(stats['anime'], 1000);
    expect(stats['withReview'], 1667);
    expect(stats['withMemoryTag'], 1250);
    expect(stats['favorites'], 715);
  });
}

class FakeBackendApiService extends Fake implements BackendApiService {}

class FakeGamificationEngine extends Fake implements GamificationEngine {}
