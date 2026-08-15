import 'package:collect_story/core/errors/failures.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/repositories/collection_repository_impl.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';

Response<Map<String, dynamic>> _res(Map<String, dynamic>? data) => Response(
      requestOptions: RequestOptions(path: '/'),
      data: data,
      statusCode: 200,
    );

Map<String, dynamic> _itemJson(String id, {String title = 'Title'}) => {
      'id': id,
      'userId': 'u1',
      'contentId': 'c$id',
      'contentType': 'movie',
      'title': title,
    };

/// Hand-rolled programmable fake — avoids build_runner codegen and never
/// touches the network ([Dio] instance is inert, no request is ever made).
class _FakeBackendApi extends BackendApiService {
  _FakeBackendApi() : super(dio: Dio());

  /// One handler per call to `getUserCollections` (FIFO). Throwing handlers
  /// simulate transport failures.
  final List<Map<String, dynamic> Function()> pageHandlers = [];
  int pageCalls = 0;

  Map<String, dynamic>? itemData;
  Object? itemError;

  Map<String, dynamic>? addResult;
  Object? addError;

  Map<String, dynamic>? updateResult;
  Object? updateError;

  Object? removeError;
  final List<String> removedIds = [];

  @override
  Future<Response<Map<String, dynamic>>> getUserCollections({
    int limit = 100,
    String? cursor,
  }) async {
    pageCalls++;
    if (pageHandlers.isEmpty) return _res(const {'collections': []});
    final handler = pageHandlers.removeAt(0);
    return _res(handler());
  }

  @override
  Future<Response<Map<String, dynamic>>> getCollectionItem(
    String itemId,
  ) async {
    if (itemError != null) throw itemError!;
    return _res(itemData);
  }

  @override
  Future<Response<Map<String, dynamic>>> addToCollection(
    Map<String, dynamic> body,
  ) async {
    if (addError != null) throw addError!;
    return _res(addResult ?? body);
  }

  @override
  Future<Response<Map<String, dynamic>>> updateCollection(
    String itemId,
    Map<String, dynamic> body,
  ) async {
    if (updateError != null) throw updateError!;
    return _res(updateResult);
  }

  @override
  Future<Response<void>> removeFromCollection(String itemId) async {
    if (removeError != null) throw removeError!;
    removedIds.add(itemId);
    return Response<void>(
      requestOptions: RequestOptions(path: '/'),
      statusCode: 204,
    );
  }
}

void main() {
  late _FakeBackendApi api;
  late CollectionRepositoryImpl repo;

  setUp(() {
    api = _FakeBackendApi();
    repo = CollectionRepositoryImpl(api: api, logger: Logger(level: Level.off));
  });

  group('getPage', () {
    test('parses items, next_cursor and has_more', () async {
      api.pageHandlers.add(() => {
            'collections': [_itemJson('1'), _itemJson('2')],
            'next_cursor': 'abc',
            'has_more': true,
          },);

      final result = await repo.getPage();

      final page = result.getOrElse(() => fail('expected Right'));
      expect(page.items.length, 2);
      expect(page.items.first.id, '1');
      expect(page.nextCursor, 'abc');
      expect(page.hasMore, isTrue);
    });

    test('returns empty page on empty/missing payload', () async {
      api.pageHandlers.add(() => const {});

      final result = await repo.getPage();

      final page = result.getOrElse(() => fail('expected Right'));
      expect(page.items, isEmpty);
      expect(page.hasMore, isFalse);
      expect(page.nextCursor, isNull);
    });

    test('maps transport error to ServerFailure', () async {
      api.pageHandlers.add(() => throw Exception('boom'));

      final result = await repo.getPage();

      expect(result.isLeft(), isTrue);
      result.fold(
        (failure) => expect(failure, isA<ServerFailure>()),
        (_) => fail('expected Left'),
      );
    });
  });

  group('getCollection', () {
    test('walks all pages until has_more is false', () async {
      api.pageHandlers.add(() => {
            'collections': [_itemJson('1')],
            'next_cursor': 'p2',
            'has_more': true,
          },);
      api.pageHandlers.add(() => {
            'collections': [_itemJson('2')],
            'has_more': false,
          },);

      final result = await repo.getCollection();

      final items = result.getOrElse(() => fail('expected Right'));
      expect(items.map((e) => e.id), ['1', '2']);
      expect(api.pageCalls, 2);
    });

    test('keeps already fetched items when a later page fails', () async {
      api.pageHandlers.add(() => {
            'collections': [_itemJson('1')],
            'next_cursor': 'p2',
            'has_more': true,
          },);
      api.pageHandlers.add(() => throw Exception('mid-pagination failure'));

      final result = await repo.getCollection();

      final items = result.getOrElse(() => fail('expected Right'));
      expect(items.map((e) => e.id), ['1']);
    });

    test('fails when the very first page fails', () async {
      api.pageHandlers.add(() => throw Exception('down'));

      final result = await repo.getCollection();

      expect(result.isLeft(), isTrue);
    });

    test('respects hardCap', () async {
      api.pageHandlers.add(() => {
            'collections': List.generate(5, (i) => _itemJson('$i')),
            'next_cursor': 'more',
            'has_more': true,
          },);

      final result = await repo.getCollection(hardCap: 3);

      final items = result.getOrElse(() => fail('expected Right'));
      expect(items.length, 3);
      // hardCap reached after the first page — no second fetch.
      expect(api.pageCalls, 1);
    });
  });

  group('getCollectionItem', () {
    test('returns entity on success', () async {
      api.itemData = _itemJson('42', title: 'Inception');

      final result = await repo.getCollectionItem('42');

      final item = result.getOrElse(() => fail('expected Right'));
      expect(item.id, '42');
      expect(item.title, 'Inception');
    });

    test('returns NotFoundFailure on null payload', () async {
      api.itemData = null;

      final result = await repo.getCollectionItem('missing');

      result.fold(
        (failure) => expect(failure, isA<NotFoundFailure>()),
        (_) => fail('expected Left'),
      );
    });

    test('returns ServerFailure on transport error', () async {
      api.itemError = Exception('boom');

      final result = await repo.getCollectionItem('42');

      result.fold(
        (failure) => expect(failure, isA<ServerFailure>()),
        (_) => fail('expected Left'),
      );
    });
  });

  group('addToCollection', () {
    const entity = CollectionItemEntity(
      id: 'local-1',
      userId: 'u1',
      contentId: 'c9',
      contentType: 'movie',
      title: 'Dune',
    );

    test('returns created item from server payload', () async {
      api.addResult = _itemJson('server-1', title: 'Dune');

      final result = await repo.addToCollection(entity);

      final created = result.getOrElse(() => fail('expected Right'));
      expect(created.id, 'server-1');
    });

    test('returns ServerFailure on transport error', () async {
      api.addError = Exception('409');

      final result = await repo.addToCollection(entity);

      result.fold(
        (failure) => expect(failure, isA<ServerFailure>()),
        (_) => fail('expected Left'),
      );
    });
  });

  group('updateItem', () {
    const entity = CollectionItemEntity(
      id: 'i1',
      userId: 'u1',
      contentId: 'c1',
      contentType: 'movie',
      title: 'Dune',
    );

    test('returns updated entity', () async {
      api.updateResult = _itemJson('i1', title: 'Dune (edited)');

      final result = await repo.updateItem(entity);

      final updated = result.getOrElse(() => fail('expected Right'));
      expect(updated.title, 'Dune (edited)');
    });

    test('returns ServerFailure on empty response', () async {
      api.updateResult = null;

      final result = await repo.updateItem(entity);

      result.fold(
        (failure) => expect(failure, isA<ServerFailure>()),
        (_) => fail('expected Left'),
      );
    });
  });

  group('removeFromCollection', () {
    test('succeeds and calls the API with the right id', () async {
      final result = await repo.removeFromCollection('i1');

      expect(result.isRight(), isTrue);
      expect(api.removedIds, ['i1']);
    });

    test('returns ServerFailure on transport error', () async {
      api.removeError = Exception('500');

      final result = await repo.removeFromCollection('i1');

      result.fold(
        (failure) => expect(failure, isA<ServerFailure>()),
        (_) => fail('expected Left'),
      );
    });
  });
}
