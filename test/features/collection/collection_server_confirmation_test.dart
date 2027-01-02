import 'dart:async';
import 'dart:io';

import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/services/gamification_engine.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:dio/dio.dart';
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

class _Api extends Fake implements BackendApiService {
  bool failMutation = true;
  bool brokenPage = false;
  bool malformed = false;
  bool favorite = false;
  int loads = 0;
  final patches = <Map<String, dynamic>>[];
  Completer<Response<Map<String, dynamic>>>? delayedLoad;
  @override
  Future<Response<Map<String, dynamic>>> getUserCollections({
    int limit = 100,
    String? startAfter,
  }) async {
    loads++;
    if (delayedLoad != null) return delayedLoad!.future;
    if (malformed) return _res({'ok': true});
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
  test('unconfirmed deletion and toggle preserve last verified cache',
      () async {
    await n.loadCollection();
    expect(n.state.items.single.id, 'movie_42');
    await expectLater(n.removeFromCollection('movie_42'), throwsStateError);
    await expectLater(n.toggleFavorite('movie_42'), throwsStateError);
    expect(n.state.items.single.id, 'movie_42');
    expect(n.state.items.single.isFavorite, isFalse);
    expect(box.get('items_v2:a'), hasLength(1));
    expect((box.get('items_v2:a') as List).single['isFavorite'], isFalse);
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
    expect(box.get('items_v2:a'), hasLength(1));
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
    expect((box.get('items_v2:a') as List).single['isFavorite'], isTrue);
  });
  test('confirmed removal writes empty rather than stale local cache',
      () async {
    await n.loadCollection();
    api.failMutation = false;
    await n.removeFromCollection('movie_42');
    expect(n.state.items, isEmpty);
    expect(box.get('items_v2:a'), isEmpty);
  });
  test(
      'cache preserves read-only XP and quiz fields; malformed add is not success',
      () async {
    await n.loadCollection();
    final cached = (box.get('items_v2:a') as List).single;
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
