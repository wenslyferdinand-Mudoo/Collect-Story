import 'package:collect_story/core/utils/tmdb_image.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/repositories/content_repository_impl.dart';
import 'package:collect_story/features/discovery/presentation/providers/content_details_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends Fake implements BackendApiService {
  Map<String, dynamic> body = {};
  String? requestedType;
  Response<Map<String, dynamic>> _response() => Response(
        requestOptions: RequestOptions(path: '/catalog'),
        statusCode: 200,
        data: body,
      );

  @override
  Future<Response<Map<String, dynamic>>> getContentDetails(
      String contentId, String contentType,) async {
    requestedType = contentType;
    return _response();
  }

  @override
  Future<Response<Map<String, dynamic>>> getTrendingContent() async =>
      _response();

  @override
  Future<Response<Map<String, dynamic>>> searchContent(
      String query, String type, int page,) async {
    requestedType = type;
    return _response();
  }
}

void main() {
  late _Api api;
  late ContentRepositoryImpl repository;
  setUp(() {
    api = _Api();
    repository = ContentRepositoryImpl(api);
  });
  test(
      'AniList normalized payload preserves real synopsis, score, banner, episodes and year',
      () async {
    api.body = {
      'id': 42,
      'title': 'Synthetic anime',
      'type': 'anime',
      'source': 'anilist',
      'description': 'A <b>story</b><br>Second line',
      'poster_path':
          'https://s4.anilist.co/file/anilistcdn/media/anime/cover/example.jpg',
      'banner_image':
          'https://s4.anilist.co/file/anilistcdn/media/anime/banner/example.jpg',
      'average_score': 82,
      'genres': ['Action', 'Drama'],
      'episodes': 12,
      'start_date': {'year': 2027, 'month': null, 'day': null},
      'release_date': '2027-01-01', // legacy fallback incorrectly filled the date
      'overview': 'A <b>story</b><br>Second line',
    };
    final result = (await repository.getContentDetails(id: '42', type: 'anime'))
        .getOrElse(() => throw StateError('unexpected failure'));
    expect(result.overview, 'A story\nSecond line');
    expect(result.rating, 8.2);
    expect(result.backdropPath, api.body['banner_image']);
    expect(result.genres, ['Action', 'Drama']);
    expect(result.episodeCount, 12);
    expect(result.releaseYear, 2027);
    expect(result.releaseDate, isNull);
  });
  test('TMDb TV canonical type and genres are preserved', () async {
    api.body = {
      'id': 42,
      'name': 'Synthetic series',
      'genres': [
        {'id': 18, 'name': 'Drama'},
      ],
      'vote_average': 7.5,
      'number_of_episodes': 16,
      'number_of_seasons': 2,
      'first_air_date': '2025-12-31',
      'episode_run_time': [42],
    };
    final result =
        (await repository.getContentDetails(id: '42', type: 'series'))
            .getOrElse(() => throw StateError('unexpected failure'));
    expect(api.requestedType, 'tv');
    expect(result.type, 'tv');
    expect(result.genres, ['Drama']);
    expect(result.episodeCount, 16);
    expect(result.seasonCount, 2);
    expect(result.runtime, 42);
  });
  test(
      'mixed trending skips malformed or unsupported rows and preserves true types',
      () async {
    api.body = {
      'results': [
        {'id': 1, 'name': 'Person', 'media_type': 'person'},
        {'id': 42, 'name': 'Series', 'media_type': 'tv'},
        'bad',
        {'id': 42, 'title': 'Movie', 'media_type': 'movie'},
      ],
    };
    final result = (await repository.getTrending())
        .getOrElse(() => throw StateError('unexpected failure'));
    expect(result.map((e) => e.type), ['tv', 'movie']);
  });
  test(
      'image helper preserves valid absolute AniList URLs and rejects unsafe schemes',
      () {
    const url =
        'https://s4.anilist.co/file/anilistcdn/media/anime/cover/example.jpg';
    expect(TmdbImage.poster(url), url);
    expect(
        const ContentDetails(
                id: '42', title: 'Example', type: 'anime', posterPath: url,)
            .posterUrl,
        url,);
    expect(TmdbImage.poster('/abc.jpg'),
        'https://image.tmdb.org/t/p/w342/abc.jpg',);
    expect(TmdbImage.poster('http://example.invalid/poster.jpg'), isNull);
    expect(TmdbImage.poster('javascript:run'), isNull);
  });

  test('invalid response is failure, genuinely empty response is not',
      () async {
    api.body = {'status': 'bad'};
    expect((await repository.searchContent(query: 'test')).isLeft(), isTrue);
    api.body = {
      'results': [
        {'id': 'wrong/id', 'title': 'bad'},
      ],
    };
    expect((await repository.searchContent(query: 'test')).isLeft(), isTrue);
    api.body = {'results': []};
    expect((await repository.searchContent(query: 'test')).isRight(), isTrue);
  });
  test(
      'detail rejects mismatched content identity and never invents date or rating',
      () async {
    api.body = {'id': 99, 'title': 'Different'};
    expect(
        (await repository.getContentDetails(id: '42', type: 'movie')).isLeft(),
        isTrue,);
    api.body = {
      'id': 42,
      'title': 'Example',
      'release_date': '2027-02-31',
      'vote_average': 99,
    };
    final item = (await repository.getContentDetails(id: '42', type: 'movie'))
        .getOrElse(() => throw StateError('unexpected failure'));
    expect(item.releaseYear, 2027);
    expect(item.releaseDate, isNull);
    expect(item.rating, isNull);
  });

  test('fallback catalogue origin is preserved for presentation only', () async {
    api.body = {'fallback': true, 'results': [{'id': 42, 'title': 'Cached', 'media_type': 'movie'}]};
    final items = (await repository.getTrending()).getOrElse(() => throw StateError('unexpected failure'));
    expect(items.single.isCatalogFallback, isTrue);
    expect(items.single.copyWith(title: 'Copy').isCatalogFallback, isTrue);
  });
  test('partial empty result is not a confirmed empty result', () async {
    api.body = {
      'results': [],
      'partial': true,
      'unavailable_sources': ['tmdb'],
    };
    expect((await repository.searchContent(query: 'test')).isLeft(), isTrue);
  });
  test('verified rows retain partial status across copies', () async {
    api.body = {
      'results': [
        {'id': 42, 'title': 'Valid'},
      ],
      'partial': true,
    };
    final items = (await repository.searchContent(query: 'test'))
        .getOrElse(() => throw StateError('failure'));
    expect(items.single.isCatalogPartial, true);
    expect(items.single.copyWith(title: 'Copy').isCatalogPartial, true);
    api.body = {
      'results': [
        {'id': 42, 'title': 'Valid'},
        'invalid',
      ],
    };
    final mixed = (await repository.searchContent(query: 'test'))
        .getOrElse(() => throw StateError('failure'));
    expect(mixed.single.isCatalogPartial, true);
  });
}
