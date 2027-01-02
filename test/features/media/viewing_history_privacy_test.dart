import 'dart:async';

import 'package:collect_story/core/network/dio_client.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:collect_story/features/media/presentation/models/media_details_model.dart';
import 'package:collect_story/features/media/presentation/providers/viewing_history_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _entry(String id, {String uid = 'a'}) => {
      'id': id,
      'userId': uid,
      'contentId': '42',
      'contentType': 'movie',
      'title': 'Example',
      'viewingDate': '2027-01-01',
    };

Response<List<dynamic>> _page(List<dynamic> rows,
        {String? cursor, bool? hasMore,}) =>
    Response(
      requestOptions: RequestOptions(path: '/history'),
      statusCode: 200,
      data: rows,
      headers: Headers.fromMap({
        if (hasMore != null) 'x-history-has-more': [hasMore ? 'true' : 'false'],
        if (cursor != null) 'x-history-next-cursor': [cursor],
      }),
    );

class _Repo extends Fake implements AuthRepositoryImpl {
  @override
  Stream<UserEntity?> get authStateChanges => const Stream.empty();
}

class _Auth extends AuthNotifier {
  _Auth() : super(_Repo()) {
    select('a');
  }
  void select(String uid) {
    state = AuthState.authenticated(
      UserEntity(
        id: uid,
        email: 'synthetic@example.invalid',
        createdAt: DateTime.utc(2027),
      ),
    );
  }
}

Response<Map<String, dynamic>> _mutation(Map<String, dynamic> body) => Response(
      requestOptions: RequestOptions(path: '/history'),
      statusCode: 200,
      data: body,
    );

class _Api extends Fake implements BackendApiService {
  Map<String, dynamic> next = _entry('created');
  int writes = 0;
  Map<String, dynamic>? lastPatch;
  final requestKeys = <Object?>[];
  Completer<Response<Map<String, dynamic>>>? pending;
  @override
  Future<Response<Map<String, dynamic>>> addViewingHistory(
    Map<String, dynamic> body,
  ) async {
    writes++;
    requestKeys.add(body['clientRequestId']);
    return pending == null ? _mutation(next) : await pending!.future;
  }

  @override
  Future<Response<Map<String, dynamic>>> updateViewingHistory(
    String id,
    Map<String, dynamic> body,
  ) async {
    writes++;
    lastPatch = body;
    return _mutation(next);
  }

  @override
  Future<Response<Map<String, dynamic>>> deleteViewingHistory(String id) async {
    writes++;
    return _mutation(next);
  }

  final reads = <Completer<Response<List<dynamic>>>>[];
  final cursors = <String?>[];
  @override
  Future<Response<List<dynamic>>> getViewingHistory({
    String? contentId,
    String? contentType,
    int limit = 100,
    String? startAfter,
  }) {
    cursors.add(startAfter);
    final request = Completer<Response<List<dynamic>>>();
    reads.add(request);
    return request.future;
  }
}

void main() {
  test(
      'history loads next owner-bound page on demand without replacing existing rows',
      () async {
    final api = _Api();
    final n = ViewingHistoryNotifier(api, '42', 'movie', ownerId: 'a');
    addTearDown(n.dispose);
    api.reads[0].complete(_page(List.generate(100, (i) => _entry('entry-$i')),
        hasMore: true, cursor: 'entry-99',),);
    await Future<void>.delayed(Duration.zero);
    expect(n.state.entries.length, 100);
    expect(n.state.truncated, isTrue);
    final more = n.loadMore();
    expect(api.cursors.last, 'entry-99');
    api.reads[1].complete(_page([_entry('older')], hasMore: false));
    await more;
    expect(n.state.entries.length, 101);
    expect(n.state.truncated, isFalse);
    expect(n.state.nextCursor, isNull);
  });

  test('malformed next page never clears current owner data', () async {
    final api = _Api();
    final n = ViewingHistoryNotifier(api, '42', 'movie', ownerId: 'a');
    addTearDown(n.dispose);
    api.reads[0].complete(_page(List.generate(100, (i) => _entry('entry-$i')),
        hasMore: true, cursor: 'entry-99',),);
    await Future<void>.delayed(Duration.zero);
    final more = n.loadMore();
    api.reads[1]
        .complete(_page([_entry('private-other', uid: 'b')], hasMore: false));
    await more;
    expect(n.state.entries.length, 100);
    expect(n.state.entries.any((e) => e.id == 'private-other'), isFalse);
    expect(n.state.error, isNotNull);
    expect(n.state.nextCursor, 'entry-99');
  });

  test('changing accounts while loading another page never reveals old history',
      () async {
    final a = _Api(), b = _Api();
    final auth = _Auth();
    final container = ProviderContainer(overrides: [
      authProvider.overrideWith((ref) => auth),
      viewingHistoryApiProvider('a').overrideWith((ref) => a),
      viewingHistoryApiProvider('b').overrideWith((ref) => b),
    ],);
    addTearDown(container.dispose);
    final provider = viewingHistoryProvider('42:movie');
    final old = container.read(provider.notifier);
    a.reads[0].complete(_page(List.generate(100, (i) => _entry('entry-$i')),
        hasMore: true, cursor: 'entry-99',),);
    await Future<void>.delayed(Duration.zero);
    final more = old.loadMore();
    auth.select('b');
    expect(container.read(provider).entries, isEmpty);
    b.reads[0].complete(_page([_entry('private-b', uid: 'b')], hasMore: false));
    a.reads[1].complete(_page([_entry('late-private-a')], hasMore: false));
    await more;
    await Future<void>.delayed(Duration.zero);
    expect(container.read(provider).entries.single.id, 'private-b');
  });

  test('legacy full page is explicitly incomplete', () async {
    final api = _Api();
    final n = ViewingHistoryNotifier(api, '42', 'movie', ownerId: 'a');
    addTearDown(n.dispose);
    api.reads[0].complete(_page(List.generate(100, (i) => _entry('entry-$i'))));
    await Future<void>.delayed(Duration.zero);
    expect(n.state.truncated, isTrue);
    expect(n.state.canLoadMore, isFalse);
  });

  test('history GET and all writes carry the expected account UID', () async {
    final dio = Dio();
    final resolved = <RequestOptions>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          resolved.add(options);
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: options.method == 'GET' ? <dynamic>[] : <String, dynamic>{},
            ),
          );
        },
      ),
    );
    final api = BackendApiService(dio: dio, expectedFirebaseUid: 'a');
    await api.getViewingHistory();
    await api.addViewingHistory({});
    await api.updateViewingHistory('entry', {});
    await api.deleteViewingHistory('entry');
    expect(resolved, hasLength(4));
    expect(
      resolved.map((r) => r.extra[DioClient.expectedFirebaseUidKey]),
      everyElement('a'),
    );
  });
  test('late viewing history response cannot replace the newest result',
      () async {
    final api = _Api();
    final provider = viewingHistoryProvider('42:movie');
    final container = ProviderContainer(
      overrides: [
        provider.overrideWith(
          (ref) => ViewingHistoryNotifier(api, '42', 'movie', ownerId: 'a'),
        ),
      ],
    );
    addTearDown(container.dispose);
    final n = container.read(provider.notifier);
    final second = n.load();
    api.reads[1].complete(_page([_entry('new')]));
    await second;
    api.reads[0].complete(_page([_entry('stale')]));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(provider).entries.single.id, 'new');
  });

  test('account switch discards old history and its delayed response',
      () async {
    final a = _Api();
    final b = _Api();
    final auth = _Auth();
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith((ref) => auth),
        viewingHistoryApiProvider('a').overrideWith((ref) => a),
        viewingHistoryApiProvider('b').overrideWith((ref) => b),
      ],
    );
    addTearDown(container.dispose);
    final provider = viewingHistoryProvider('42:movie');
    final old = container.read(provider.notifier);
    final initial = old.load();
    a.reads[1].complete(_page([_entry('private-a')]));
    await initial;
    expect(container.read(provider).entries.single.id, 'private-a');
    auth.select('b');
    expect(container.read(provider).entries, isEmpty);
    a.reads[0].complete(_page([_entry('late-a')]));
    b.reads[0].complete(_page([_entry('private-b', uid: 'b')]));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(provider).entries.single.id, 'private-b');
  });

  test('wrong owner response is rejected without replacing confirmed data',
      () async {
    final api = _Api();
    final provider = viewingHistoryProvider('42:movie');
    final container = ProviderContainer(
      overrides: [
        provider.overrideWith(
          (ref) => ViewingHistoryNotifier(api, '42', 'movie', ownerId: 'a'),
        ),
      ],
    );
    addTearDown(container.dispose);
    final n = container.read(provider.notifier);
    api.reads[0].complete(_page([_entry('valid')]));
    await Future<void>.delayed(Duration.zero);
    final read = n.load();
    api.reads[1].complete(_page([_entry('other', uid: 'b')]));
    await read;
    expect(container.read(provider).entries.single.id, 'valid');
    expect(container.read(provider).error, isNotNull);
  });

  test(
      'confirmed mutations preserve identity; false success does not remove entries',
      () async {
    final api = _Api();
    final provider = viewingHistoryProvider('42:movie');
    final container = ProviderContainer(
      overrides: [
        provider.overrideWith(
          (ref) => ViewingHistoryNotifier(api, '42', 'movie', ownerId: 'a'),
        ),
      ],
    );
    addTearDown(container.dispose);
    final n = container.read(provider.notifier);
    api.reads[0].complete(_page([_entry('old')]));
    await Future<void>.delayed(Duration.zero);
    final entry = ViewingHistoryEntryModel.fromJson(_entry('old'));
    api.next = _entry('wrong');
    await expectLater(n.updateEntry(entry), throwsStateError);
    expect(container.read(provider).entries.single.id, 'old');
    expect(api.lastPatch!.containsKey('contentId'), isFalse);
    expect(api.lastPatch!.containsKey('personalNote'), isTrue);
    api.next = {'message': 'unexpected'};
    await expectLater(n.deleteEntry('old'), throwsStateError);
    expect(container.read(provider).entries.single.id, 'old');
    api.next = {'message': 'Entry deleted', 'entry_id': 'wrong'};
    await expectLater(n.deleteEntry('old'), throwsStateError);
    expect(container.read(provider).entries.single.id, 'old');
    api.next = {'message': 'Entry deleted', 'entry_id': 'old'};
    await n.deleteEntry('old');
    expect(container.read(provider).entries, isEmpty);
    final before = api.writes;
    await expectLater(n.deleteEntry('other'), throwsStateError);
    expect(api.writes, before);
  });

  test('confirmed mutation cannot be overwritten by a previously started read',
      () async {
    final api = _Api();
    final provider = viewingHistoryProvider('42:movie');
    final container = ProviderContainer(
      overrides: [
        provider.overrideWith(
          (ref) => ViewingHistoryNotifier(api, '42', 'movie', ownerId: 'a'),
        ),
      ],
    );
    addTearDown(container.dispose);
    final n = container.read(provider.notifier);
    api.reads[0].complete(_page([_entry('old')]));
    await Future<void>.delayed(Duration.zero);
    final late = n.load();
    api.next = _entry('created');
    await n.addEntry(ViewingHistoryEntryModel.fromJson(_entry('')));
    api.reads[1].complete(_page([_entry('old')]));
    await late;
    expect(
      container.read(provider).entries.map((e) => e.id),
      containsAll(['old', 'created']),
    );
  });

  test(
      'uncertain creation reuses the same request key, confirmed new viewing uses a new key',
      () async {
    final api = _Api();
    final provider = viewingHistoryProvider('42:movie');
    final container = ProviderContainer(
      overrides: [
        provider.overrideWith(
          (ref) => ViewingHistoryNotifier(api, '42', 'movie', ownerId: 'a'),
        ),
      ],
    );
    addTearDown(container.dispose);
    final n = container.read(provider.notifier);
    api.reads[0].complete(_page([]));
    await Future<void>.delayed(Duration.zero);
    final entry = ViewingHistoryEntryModel.fromJson(_entry(''));
    api.next = {'message': 'unconfirmed'};
    await expectLater(n.addEntry(entry), throwsStateError);
    api.next = _entry('1');
    await n.addEntry(entry);
    api.next = _entry('2');
    await n.addEntry(entry);
    expect(api.requestKeys, hasLength(3));
    expect(api.requestKeys.first, isA<String>());
    expect(api.requestKeys[0], api.requestKeys[1]);
    expect(api.requestKeys[1], isNot(api.requestKeys[2]));
    expect(container.read(provider).entries, hasLength(2));
  });
}
