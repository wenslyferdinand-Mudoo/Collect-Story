import 'dart:async';
import 'dart:io';

import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/models/collection_item_model.dart';
import 'package:collect_story/data/services/gamification_engine.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

class _Stats extends Fake implements GamificationEngine {
  @override
  Future<Map<String, dynamic>> getAuthoritativeStats() async => {'total_xp': 0};
}

Map<String, dynamic> _item({bool favorite = false}) => {
      'id': 'movie_42',
      'userId': 'a',
      'contentId': '42',
      'contentType': 'movie',
      'title': 'Example',
      'isFavorite': favorite,
      'xpEarned': 10,
      'quizCompleted': true,
      'quizScore': 8,
    };
Response<Map<String, dynamic>> _res(Map<String, dynamic> body) => Response(
      requestOptions: RequestOptions(path: '/api/v1/collections/'),
      statusCode: 200,
      data: body,
    );
Response<Map<String, dynamic>> _page(
  List<Map<String, dynamic>> items, {
  bool more = false,
  String? cursor,
}) =>
    _res({'collections': items, 'has_more': more, 'next_cursor': cursor});

List<dynamic> _cachedRows(Box<dynamic> box, {String uid = 'a'}) {
  final envelope = box.get('items_v3:$uid') as Map;
  expect(envelope['ownerId'], uid);
  expect(envelope['schema'], 3);
  expect(envelope['complete'], isTrue);
  return envelope['items'] as List;
}

class _Api extends Fake implements BackendApiService {
  bool failMutation = true;
  bool brokenPage = false;
  bool malformed = false;
  bool favorite = false;
  bool endless = false;
  int loads = 0;
  List<Response<Map<String, dynamic>>>? scriptedPages;
  Response<Map<String, dynamic>>? mutationResponse;
  final patches = <Map<String, dynamic>>[];
  Completer<Response<Map<String, dynamic>>>? delayedLoad;
  @override
  Future<Response<Map<String, dynamic>>> getUserCollections({
    int limit = 100,
    String? startAfter,
  }) async {
    loads++;
    final scripted = scriptedPages;
    if (scripted != null) {
      if (scripted.isEmpty) throw StateError('Unexpected collection page');
      return scripted.removeAt(0);
    }
    if (delayedLoad != null) return delayedLoad!.future;
    if (malformed) return _res({'ok': true});
    if (endless) {
      return _page(
        [
          {
            ..._item(),
            'id': 'movie_$loads',
            'contentId': '$loads',
          }
        ],
        more: true,
        cursor: 'movie_$loads',
      );
    }
    return _page([_item(favorite: favorite)], more: brokenPage);
  }

  @override
  Future<Response<Map<String, dynamic>>> removeFromCollection(String id) async {
    if (failMutation) throw StateError('offline');
    return _res({'item_id': id});
  }

  @override
  Future<Response<Map<String, dynamic>>> updateCollection(
    String id,
    Map<String, dynamic> patch,
  ) async {
    patches.add(patch);
    if (failMutation) throw StateError('offline');
    if (mutationResponse != null) return mutationResponse!;
    if (patch['isFavorite'] is bool) favorite = patch['isFavorite'] as bool;
    return _res(_item(favorite: favorite));
  }

  @override
  Future<Response<Map<String, dynamic>>> addToCollection(
    Map<String, dynamic> body,
  ) async {
    if (failMutation) throw StateError('offline');
    return _res(malformed ? {'ok': true} : _item());
  }
}

void main() {
  late Directory dir;
  late Box<dynamic> box;
  late _Api api;
  late CollectionNotifier n;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('collect-confirmed-');
    Hive.init(dir.path);
    box = await Hive.openBox<dynamic>('collection_cache');
    api = _Api();
    n = CollectionNotifier(api, ownerId: 'a', gamification: _Stats());
  });
  tearDown(() async {
    n.dispose();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('confirmed saved item keeps pending progression and retries the same rewatch', () async {
    await n.loadCollection();
    api
      ..failMutation = false
      ..mutationResponse = _res({
      ..._item(),
      'watchlist': false,
      'rewatchCount': 1,
      'rewatchPendingIndex': 1,
      'progression_status': 'reconciliation_required',
    });
    await n.markWatched('movie_42', null);
    expect(n.state.items.single.rewatchCount, 1);
    expect(n.state.error, contains('Progression en attente'));
    expect(_cachedRows(box).single['rewatchPendingIndex'], 1);
    api.mutationResponse = _res({
      ..._item(),
      'watchlist': false,
      'rewatchCount': 1,
      'progression_status': 'confirmed',
    });
    await n.logRewatch('movie_42');
    expect(api.patches.last['rewatchCount'], 1);
    expect(n.state.items.single.rewatchCount, 1);
    expect(_cachedRows(box).single['rewatchPendingIndex'], isNull);
    expect(n.state.error, isNull);
  });

  test('manual and silent collection loads share their in-flight page',
      () async {
    final pending = Completer<Response<Map<String, dynamic>>>();
    api.delayedLoad = pending;
    final first = n.loadCollection();
    final concurrent = n.loadCollection(silent: true);
    await Future<void>.delayed(Duration.zero);
    expect(api.loads, 1);
    pending.complete(_page([_item()]));
    await Future.wait([first, concurrent]);
    expect(n.state.items.single.id, 'movie_42');
  });

  test('filter changes do not clear a failed refresh or its confirmed snapshot',
      () async {
    await n.loadCollection();
    api.brokenPage = true;
    await n.loadCollection();
    expect(n.state.error, isNotNull);
    n.setTypeFilter('movie');
    n.search('Example');
    expect(n.state.error, isNotNull);
    expect(n.state.items.single.id, 'movie_42');
    expect(_cachedRows(box), hasLength(1));
    api.brokenPage = false;
    await n.loadCollection();
    expect(n.state.error, isNull);
  });

  test(
      'bounded pagination never commits a partial snapshot or automatically retries it',
      () async {
    final data = _Api();
    final limited = CollectionNotifier(
      data,
      ownerId: 'a',
      gamification: _Stats(),
      maxLoadPages: 2,
    );
    addTearDown(limited.dispose);
    await limited.loadCollection();
    expect(limited.state.items.single.id, 'movie_42');
    data.endless = true;
    await limited.loadCollection();
    expect(data.loads, 3);
    expect(limited.state.isStale, isTrue);
    expect(limited.state.error, contains('Collection volumineuse'));
    expect(limited.state.items.single.id, 'movie_42');
    expect(_cachedRows(box).single['id'], 'movie_42');
    await limited.loadCollection(silent: true);
    expect(data.loads, 3);
    data.endless = false;
    await limited.refresh();
    expect(limited.state.isStale, isFalse);
    expect(limited.state.error, isNull);
    expect(data.loads, 4);
  });

  testWidgets(
      'poll waits for completion, backs off after failure, stops while paused and refreshes on resume',
      (tester) async {
    final data = _Api();
    final lifecycle = CollectionNotifier(
      data,
      ownerId: 'a',
      gamification: _Stats(),
      cacheEnabled: false,
      syncInterval: const Duration(seconds: 1),
    );
    addTearDown(lifecycle.dispose);
    await tester.pumpWidget(const SizedBox());
    await lifecycle.initialize();
    expect(data.loads, 1);
    final pending = Completer<Response<Map<String, dynamic>>>();
    data.delayedLoad = pending;
    await tester.pump(const Duration(seconds: 1));
    expect(data.loads, 2);
    await tester.pump(const Duration(seconds: 5));
    expect(data.loads, 2);
    lifecycle.setForeground(false);
    pending.complete(_page([_item(favorite: true)]));
    await tester.pump();
    expect(lifecycle.state.items.single.isFavorite, isFalse);
    await tester.pump(const Duration(seconds: 10));
    expect(data.loads, 2);
    lifecycle.setForeground(true);
    data.delayedLoad = null;
    data.brokenPage = true;
    await tester.pump(const Duration(milliseconds: 1));
    expect(data.loads, 3);
    expect(lifecycle.state.isStale, isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(data.loads, 3);
    data.brokenPage = false;
    await tester.pump(const Duration(seconds: 1));
    expect(data.loads, 4);
    expect(lifecycle.state.isStale, isFalse);
    lifecycle.setForeground(false);
    await tester.pump(const Duration(seconds: 10));
    expect(data.loads, 4);
  });

  final newItem = <String, dynamic>{
    ..._item(),
    'id': 'movie_43',
    'contentId': '43',
    'title': 'Other synthetic title',
  };
  final pages = <String, List<Response<Map<String, dynamic>>>>{
    'wrong anchor': [
      _page([newItem], more: true, cursor: 'not-the-last-document'),
      _page([_item()]),
    ],
    'duplicate across pages': [
      _page([newItem], more: true, cursor: 'movie_43'),
      _page([newItem]),
    ],
    'terminal cursor not null': [
      _page([newItem], cursor: 'movie_43'),
    ],
    'missing content ID': [
      _page([
        {...newItem}..remove('contentId'),
      ]),
    ],
    'missing content type': [
      _page([
        {...newItem}..remove('contentType'),
      ]),
    ],
    'oversized page': [
      _page(
        List.generate(
          101,
          (i) => {
            ...newItem,
            'id': 'movie_${i + 100}',
            'contentId': '${i + 100}',
          },
        ),
      ),
    ],
  };
  for (final entry in pages.entries) {
    test('collection rejects ${entry.key} and keeps confirmed cache', () async {
      await n.loadCollection();
      expect(n.state.items.single.id, 'movie_42');
      api.scriptedPages = List.of(entry.value);
      await n.loadCollection();
      expect(n.state.isStale, isTrue);
      expect(n.state.error, isNotNull);
      expect(n.state.items.single.id, 'movie_42');
      expect(_cachedRows(box).single['id'], 'movie_42');
    });
  }

  test('title search includes saved collection metadata without full catalogue',
      () async {
    await n.loadCollection();
    n.search('example');
    expect(n.state.filteredItems.single.id, 'movie_42');
  });

  test('mutation cannot confirm a response with missing canonical type',
      () async {
    await n.loadCollection();
    api.failMutation = false;
    api.mutationResponse = _res(_item(favorite: true)..remove('contentType'));
    await expectLater(n.toggleFavorite('movie_42'), throwsStateError);
    expect(n.state.items.single.isFavorite, isFalse);
    expect(_cachedRows(box).single['isFavorite'], isFalse);
  });

  test(
      'editing missing watch state preserves unknown rather than silently marking watched',
      () async {
    final legacy = _item()..remove('watchlist');
    await n.loadCollection();
    api.failMutation = false;
    api.mutationResponse = _res(legacy);
    await n.updateItem(
      CollectionItemModel.fromJson(legacy).copyWith(rating: 'aimé'),
    );
    expect(api.patches.single.containsKey('watchlist'), isFalse);
    expect(
      _cachedRows(box).single.containsKey('watchlist'),
      isFalse,
    );
  });

  test('explicit watch state with no date does not erase an existing date',
      () async {
    final historical = {
      ..._item(),
      'watchlist': true,
      'watchedDate': '2025-03-02',
    };
    api.scriptedPages = [
      _page([historical]),
    ];
    await n.loadCollection();
    api.failMutation = false;
    api.mutationResponse = _res({...historical, 'watchlist': false});
    await n.markWatched('movie_42', null);
    expect(api.patches.single, {'watchlist': false});
    expect(n.state.items.single.watchedDate, DateTime(2025, 3, 2));
  });

  test('server must confirm explicitly requested watch state', () async {
    await n.loadCollection();
    api.failMutation = false;
    api.mutationResponse = _res(_item());
    await expectLater(n.markForLater('movie_42'), throwsStateError);
    expect(n.state.items.single.watchStateKnown, isFalse);
    expect(
      _cachedRows(box).single.containsKey('watchlist'),
      isFalse,
    );
  });

  test('unchanged favorite response cannot confirm a requested toggle',
      () async {
    await n.loadCollection();
    api.failMutation = false;
    api.mutationResponse = _res(_item(favorite: false));
    await expectLater(n.toggleFavorite('movie_42'), throwsStateError);
    expect(n.state.items.single.isFavorite, isFalse);
  });

  test(
      'legacy cache remains readable without claiming complete or replacing it on edit',
      () async {
    final legacy = [_item()];
    await box.put('items_v2:a', legacy);
    api.malformed = true;
    await n.initialize();
    expect(n.state.items.single.id, 'movie_42');
    expect(n.state.hasCompleteSnapshot, isFalse);
    api.failMutation = false;
    api.malformed = false;
    await n.toggleFavorite('movie_42');
    expect(n.state.items.single.isFavorite, isTrue);
    expect(box.get('items_v2:a'), legacy);
    expect(box.get('items_v3:a'), isNull);
  });

  test(
      'confirmed add before first full read must not overwrite an existing cache',
      () async {
    final before = [
      {..._item(), 'id': 'movie_1', 'contentId': '1'},
      {..._item(), 'id': 'movie_2', 'contentId': '2'},
    ];
    await box.put('items_v2:a', before);
    api.failMutation = false;
    await n.addToCollection(const CollectionItemEntity(
      id: '',
      userId: 'a',
      contentId: '42',
      contentType: 'movie',
      title: 'New',
    ),);
    expect(n.state.items.single.id, 'movie_42');
    expect(box.get('items_v2:a'), before);
    expect(box.get('items_v3:a'), isNull);
    expect(n.state.hasCompleteSnapshot, isFalse);
    expect(n.state.isStale, isTrue);
    await n.refresh();
    expect(n.state.hasCompleteSnapshot, isTrue);
    expect(_cachedRows(box).single['id'], 'movie_42');
    expect(box.get('items_v2:a'), before);
  });

  test('unconfirmed deletion and toggle preserve last verified cache',
      () async {
    await n.loadCollection();
    expect(n.state.items.single.id, 'movie_42');
    await expectLater(n.removeFromCollection('movie_42'), throwsStateError);
    await expectLater(n.toggleFavorite('movie_42'), throwsStateError);
    expect(n.state.items.single.id, 'movie_42');
    expect(n.state.items.single.isFavorite, isFalse);
    expect(_cachedRows(box), hasLength(1));
    expect(_cachedRows(box).single['isFavorite'], isFalse);
  });
  test(
      'incomplete pagination and malformed response do not wipe prior snapshot',
      () async {
    await n.loadCollection();
    api.brokenPage = true;
    await n.loadCollection();
    expect(n.state.items.single.id, 'movie_42');
    expect(n.state.error, isNotNull);
    api.brokenPage = false;
    api.malformed = true;
    await n.loadCollection();
    expect(n.state.items.single.id, 'movie_42');
    expect(_cachedRows(box), hasLength(1));
  });
  test('two concurrent toggles serialize and patch only favorite', () async {
    await n.loadCollection();
    api.failMutation = false;
    await Future.wait(
      [n.toggleFavorite('movie_42'), n.toggleFavorite('movie_42')],
    );
    expect(api.patches, [
      {'isFavorite': true},
      {'isFavorite': false},
    ]);
    expect(n.state.items.single.isFavorite, isFalse);
  });
  test('late read cannot overwrite confirmed mutation', () async {
    await n.loadCollection();
    api.failMutation = false;
    api.delayedLoad = Completer();
    final pending = n.loadCollection();
    await n.toggleFavorite('movie_42');
    api.delayedLoad!.complete(_page([_item()]));
    await pending;
    expect(n.state.items.single.isFavorite, isTrue);
    expect(_cachedRows(box).single['isFavorite'], isTrue);
  });
  test('confirmed removal writes empty rather than stale local cache',
      () async {
    await n.loadCollection();
    api.failMutation = false;
    await n.removeFromCollection('movie_42');
    expect(n.state.items, isEmpty);
    expect(_cachedRows(box), isEmpty);
  });
  test(
      'cache preserves read-only XP and quiz fields; malformed add is not success',
      () async {
    await n.loadCollection();
    final cached = _cachedRows(box).single;
    expect(cached['xpEarned'], 10);
    expect(cached['quizScore'], 8);
    expect(cached['quizCompleted'], isTrue);
    api.failMutation = false;
    api.malformed = true;
    await expectLater(
      n.addToCollection(
        const CollectionItemEntity(
          id: '',
          userId: 'a',
          contentId: '99',
          contentType: 'movie',
        ),
      ),
      throwsStateError,
    );
    expect(n.state.items.single.id, 'movie_42');
  });
}
