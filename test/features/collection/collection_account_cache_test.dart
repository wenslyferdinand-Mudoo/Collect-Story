import 'dart:async';
import 'dart:io';

import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/data/services/gamification_engine.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

class _Offline extends Fake implements BackendApiService {
  int calls = 0;
  @override
  Future<Response<Map<String, dynamic>>> getUserCollections({
    int limit = 100,
    String? startAfter,
  }) async {
    calls++;
    throw StateError('offline');
  }
}

class _Delayed extends Fake implements BackendApiService {
  final pending = Completer<Response<Map<String, dynamic>>>();
  @override
  Future<Response<Map<String, dynamic>>> getUserCollections({
    int limit = 100,
    String? startAfter,
  }) =>
      pending.future;
}

class _Stats extends Fake implements GamificationEngine {
  @override
  Future<Map<String, dynamic>> getAuthoritativeStats() async => {'total_xp': 0};
}

Map<String, dynamic> _item(String owner, String id) => {
      'id': id,
      'userId': owner,
      'contentType': 'movie',
      'contentId': '42',
      'content': {'id': '42', 'title': 'Example', 'type': 'movie'},
    };
Response<Map<String, dynamic>> _response(List<Map<String, dynamic>> items) =>
    Response(
      requestOptions: RequestOptions(path: '/api/v1/collections/'),
      statusCode: 200,
      data: {'collections': items, 'has_more': false, 'next_cursor': null},
    );

class _AuthRepo extends Fake implements AuthRepositoryImpl {
  @override
  Stream<UserEntity?> get authStateChanges => const Stream.empty();
}

class _Auth extends AuthNotifier {
  _Auth() : super(_AuthRepo());
  void use(String? uid) {
    state = uid == null
        ? AuthState.unauthenticated()
        : AuthState.authenticated(
            UserEntity(
              id: uid,
              email: 'qa@example.invalid',
              createdAt: DateTime.utc(2027),
            ),
          );
  }
}

void main() {
  late Directory dir;
  late Box<dynamic> box;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('collect_cache_qa_');
    Hive.init(dir.path);
    box = await Hive.openBox<dynamic>('collection_cache');
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('provider disposes account state on switch and logout', () async {
    final auth = _Auth()..use('account-a');
    final container = ProviderContainer(
      overrides: [authProvider.overrideWith((ref) => auth)],
    );
    addTearDown(container.dispose);
    final sub = container.listen(collectionProvider, (_, __) {});
    addTearDown(sub.close);
    final a = container.read(collectionProvider.notifier);
    auth.use('account-b');
    await container.pump();
    final b = container.read(collectionProvider.notifier);
    expect(identical(a, b), isFalse);
    expect(a.mounted, isFalse);
    auth.use(null);
    await container.pump();
    expect(b.mounted, isFalse);
    expect(container.read(collectionProvider).items, isEmpty);
  });
  test(
      'unscoped legacy cache never hydrates another account and remains intact',
      () async {
    await box.put('items_v1', [_item('account-a', 'private-a')]);
    final notifier = CollectionNotifier(
      _Offline(),
      ownerId: 'account-b',
      gamification: _Stats(),
    );
    addTearDown(notifier.dispose);
    await notifier.initialize();
    expect(notifier.state.items, isEmpty);
    expect(box.get('items_v1'), isNotEmpty);
  });
  test(
      'owner-specific offline cache filters foreign rows and restores nested metadata',
      () async {
    await box.put(
      'items_v2:account-a',
      [_item('account-a', 'a'), _item('account-b', 'foreign')],
    );
    await box.put('items_v2:account-b', [_item('account-b', 'b')]);
    final a = CollectionNotifier(
      _Offline(),
      ownerId: 'account-a',
      gamification: _Stats(),
    );
    final b = CollectionNotifier(
      _Offline(),
      ownerId: 'account-b',
      gamification: _Stats(),
    );
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    await a.initialize();
    await b.initialize();
    expect(a.state.items.map((item) => item.id), ['a']);
    expect(a.state.items.first.content?.title, 'Example');
    expect(b.state.items.map((item) => item.id), ['b']);
  });
  test('attested v3 cache supports complete empty snapshot while offline',
      () async {
    await box.put('items_v3:account-a', {
      'schema': 3,
      'ownerId': 'account-a',
      'complete': true,
      'items': [],
    });
    await box.put('items_v2:account-a', [_item('account-a', 'legacy')]);
    final n = CollectionNotifier(_Offline(),
        ownerId: 'account-a', gamification: _Stats(),);
    addTearDown(n.dispose);
    await n.initialize();
    expect(n.state.items, isEmpty);
    expect(n.state.hasCompleteSnapshot, isTrue);
    expect(n.state.isStale, isTrue);
    expect(box.get('items_v2:account-a'), isNotEmpty);
  });

  test(
      'corrupt or foreign v3 envelope cannot claim completeness or expose another account',
      () async {
    await box.put('items_v3:account-a', {
      'schema': 3,
      'ownerId': 'account-b',
      'complete': true,
      'items': [_item('account-b', 'foreign')],
    });
    await box.put('items_v2:account-a', [_item('account-a', 'legacy')]);
    final n = CollectionNotifier(_Offline(),
        ownerId: 'account-a', gamification: _Stats(),);
    addTearDown(n.dispose);
    await n.initialize();
    expect(n.state.items.single.id, 'legacy');
    expect(n.state.hasCompleteSnapshot, isFalse);
    expect(n.state.isStale, isTrue);
    expect(box.get('items_v3:account-a')['ownerId'], 'account-b');
  });

  test('corrupt row inside owned v3 preserves safe rows but not completeness',
      () async {
    await box.put('items_v3:account-a', {
      'schema': 3,
      'ownerId': 'account-a',
      'complete': true,
      'items': [_item('account-a', 'owned'), _item('account-b', 'foreign')],
    });
    final n = CollectionNotifier(_Offline(),
        ownerId: 'account-a', gamification: _Stats(),);
    addTearDown(n.dispose);
    await n.initialize();
    expect(n.state.items.single.id, 'owned');
    expect(n.state.hasCompleteSnapshot, isFalse);
    expect(n.state.isStale, isTrue);
    expect((box.get('items_v3:account-a')['items'] as List), hasLength(2));
  });

  test('no authenticated owner means no cache, request or collection mutation',
      () async {
    final api = _Offline();
    final n = CollectionNotifier(api, ownerId: null, gamification: _Stats());
    addTearDown(n.dispose);
    await n.initialize();
    expect(api.calls, 0);
    expect(n.state.items, isEmpty);
    await expectLater(
      n.addToCollection(
        const CollectionItemEntity(
          id: '',
          userId: 'account-a',
          contentId: '42',
          contentType: 'movie',
        ),
      ),
      throwsStateError,
    );
  });
  test('late account A response after switch does not cache or mutate state',
      () async {
    final api = _Delayed();
    var current = true;
    final n = CollectionNotifier(
      api,
      ownerId: 'account-a',
      isCurrentOwner: () => current,
      gamification: _Stats(),
    );
    addTearDown(n.dispose);
    final future = n.loadCollection();
    current = false;
    api.pending.complete(_response([_item('account-a', 'late')]));
    await future;
    expect(n.state.items, isEmpty);
    expect(box.get('items_v2:account-a'), isNull);
    expect(box.get('items_v3:account-a'), isNull);
  });
  test('unexpected owner from API is rejected, without persisting partial data',
      () async {
    final api = _Delayed();
    final n =
        CollectionNotifier(api, ownerId: 'account-b', gamification: _Stats());
    addTearDown(n.dispose);
    final future = n.loadCollection();
    api.pending.complete(
      _response([_item('account-b', 'b'), _item('account-a', 'unexpected')]),
    );
    await future;
    expect(n.state.items, isEmpty);
    expect(n.state.error, isNotNull);
    expect(box.get('items_v2:account-b'), isNull);
    expect(box.get('items_v3:account-b'), isNull);
  });
}
