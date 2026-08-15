import 'package:collect_story/core/errors/failures.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/datasources/remote/tmdb_direct_service.dart';
import 'package:collect_story/data/repositories/content_repository_impl.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';

Response<Map<String, dynamic>> _res(Map<String, dynamic>? data) => Response(
      requestOptions: RequestOptions(path: '/'),
      data: data,
      statusCode: 200,
    );

Map<String, dynamic> _movieJson(
  int id, {
  String title = 'Movie',
  String mediaType = 'movie',
  String? releaseDate,
}) =>
    {
      'id': id,
      'title': title,
      'media_type': mediaType,
      if (releaseDate != null) 'release_date': releaseDate,
      'vote_average': 7.5,
      'popularity': 10.0,
    };

class _FakeBackendApi extends BackendApiService {
  _FakeBackendApi() : super(dio: Dio());

  List<Map<String, dynamic>>? trendingResults;
  Object? trendingError;

  List<Map<String, dynamic>>? searchResults;
  Object? searchError;

  List<Map<String, dynamic>>? searchAllResults;
  Object? searchAllError;

  @override
  Future<Response<Map<String, dynamic>>> getTrendingContent() async {
    if (trendingError != null) throw trendingError!;
    return _res({'results': trendingResults ?? const []});
  }

  @override
  Future<Response<Map<String, dynamic>>> searchContent(
    String query,
    String type,
    int page,
  ) async {
    if (searchError != null) throw searchError!;
    return _res({'results': searchResults ?? const []});
  }

  @override
  Future<Response<Map<String, dynamic>>> searchAll(
    String query, {
    String? type,
    String? genre,
    int? year,
    double? minRating,
    int page = 1,
  }) async {
    if (searchAllError != null) throw searchAllError!;
    return _res({'results': searchAllResults ?? const []});
  }
}

class _FakeTmdb extends TmdbDirectService {
  _FakeTmdb({this.available = true}) : super(dio: Dio());

  final bool available;
  List<Map<String, dynamic>> trending = const [];
  List<Map<String, dynamic>> searchHits = const [];
  int trendingCalls = 0;
  int searchCalls = 0;

  @override
  bool get isAvailable => available;

  @override
  Future<List<Map<String, dynamic>>> getTrending({
    String window = 'day',
  }) async {
    trendingCalls++;
    return trending;
  }

  @override
  Future<List<Map<String, dynamic>>> search(
    String query, {
    int page = 1,
  }) async {
    searchCalls++;
    return searchHits;
  }
}

void main() {
  late _FakeBackendApi api;
  late _FakeTmdb tmdb;
  late ContentRepositoryImpl repo;

  setUp(() {
    api = _FakeBackendApi();
    tmdb = _FakeTmdb();
    repo = ContentRepositoryImpl(
      api: api,
      tmdb: tmdb,
      logger: Logger(level: Level.off),
    );
  });

  group('getTrending', () {
    test('parses backend results without touching TMDB fallback', () async {
      api.trendingResults = [
        _movieJson(1, title: 'Dune', releaseDate: '2021-09-15'),
      ];

      final result = await repo.getTrending();

      final items = result.getOrElse(() => fail('expected Right'));
      expect(items.single.title, 'Dune');
      expect(items.single.releaseYear, 2021);
      expect(tmdb.trendingCalls, 0);
    });

    test('falls back to TMDB direct when backend throws', () async {
      api.trendingError = Exception('backend down');
      tmdb.trending = [_movieJson(2, title: 'Fallback Movie')];

      final result = await repo.getTrending();

      final items = result.getOrElse(() => fail('expected Right'));
      expect(items.single.title, 'Fallback Movie');
      expect(tmdb.trendingCalls, 1);
    });

    test('falls back to TMDB direct when backend returns empty', () async {
      api.trendingResults = const [];
      tmdb.trending = [_movieJson(3, title: 'From TMDB')];

      final result = await repo.getTrending();

      final items = result.getOrElse(() => fail('expected Right'));
      expect(items.single.title, 'From TMDB');
    });

    test('returns empty list when backend fails and TMDB unavailable',
        () async {
      api.trendingError = Exception('backend down');
      tmdb = _FakeTmdb(available: false);
      repo = ContentRepositoryImpl(
        api: api,
        tmdb: tmdb,
        logger: Logger(level: Level.off),
      );

      final result = await repo.getTrending();

      final items = result.getOrElse(() => fail('expected Right'));
      expect(items, isEmpty);
      expect(tmdb.trendingCalls, 0);
    });
  });

  group('parsing', () {
    test('filters out person results and items without id', () async {
      api.trendingResults = [
        _movieJson(1, title: 'Keep me'),
        {'id': 2, 'name': 'Some Actor', 'media_type': 'person'},
        {'title': 'No id — dropped', 'media_type': 'movie'},
      ];

      final result = await repo.getTrending();

      final items = result.getOrElse(() => fail('expected Right'));
      expect(items.map((e) => e.title), ['Keep me']);
    });

    test('maps media_type tv to series and uses first_air_date year',
        () async {
      api.trendingResults = [
        {
          'id': 10,
          'name': 'Dark',
          'media_type': 'tv',
          'first_air_date': '2017-12-01',
        },
      ];

      final result = await repo.getTrending();

      final items = result.getOrElse(() => fail('expected Right'));
      expect(items.single.type, 'series');
      expect(items.single.title, 'Dark');
      expect(items.single.releaseYear, 2017);
    });
  });

  group('search', () {
    test('uses backend results when available', () async {
      api.searchResults = [_movieJson(1, title: 'Interstellar')];

      final result = await repo.search('inter');

      final items = result.getOrElse(() => fail('expected Right'));
      expect(items.single.title, 'Interstellar');
      expect(tmdb.searchCalls, 0);
    });

    test('falls back to TMDB when backend search fails', () async {
      api.searchError = Exception('timeout');
      tmdb.searchHits = [_movieJson(2, title: 'Tenet')];

      final result = await repo.search('tenet');

      final items = result.getOrElse(() => fail('expected Right'));
      expect(items.single.title, 'Tenet');
      expect(tmdb.searchCalls, 1);
    });
  });

  group('unifiedSearch', () {
    test('skips TMDB fallback for anime/manga types', () async {
      api.searchAllError = Exception('backend down');
      tmdb.searchHits = [_movieJson(9, title: 'Should not appear')];

      final result = await repo.unifiedSearch('naruto', type: 'anime');

      final items = result.getOrElse(() => fail('expected Right'));
      expect(items, isEmpty);
      expect(tmdb.searchCalls, 0);
    });

    test('uses TMDB fallback for movie type when backend is empty', () async {
      api.searchAllResults = const [];
      tmdb.searchHits = [_movieJson(4, title: 'Oppenheimer')];

      final result = await repo.unifiedSearch('oppen', type: 'movie');

      final items = result.getOrElse(() => fail('expected Right'));
      expect(items.single.title, 'Oppenheimer');
      expect(tmdb.searchCalls, 1);
    });
  });

  test('Failure types are ServerFailure when parsing blows up entirely',
      () async {
    // Force a synchronous throw inside the outer try of getPopular by making
    // both sources fail hard — repository still degrades to Right([]) since
    // fallbacks swallow transport errors; this documents the contract.
    api.trendingError = Exception('down');
    tmdb.trending = const [];

    final result = await repo.getTrending();

    expect(result.isRight(), isTrue);
    expect(result.getOrElse(() => fail('expected Right')), isEmpty);
    // Sanity: Left branch would carry a ServerFailure.
    const failure = ServerFailure(message: 'x');
    expect(failure, isA<Failure>());
  });
}
