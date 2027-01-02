import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import '../../core/errors/failures.dart';
import '../../domain/entities/content_entity.dart';
import '../../domain/repositories/content_repository.dart';
import '../datasources/remote/backend_api_service.dart';

class ContentRepositoryImpl implements ContentRepository {
  ContentRepositoryImpl(this._api);

  final BackendApiService _api;

  @override
  Future<Either<Failure, List<ContentEntity>>> searchContent({
    required String query,
    String? type,
    int page = 1,
  }) async {
    try {
      final response =
          await _api.searchContent(query, _canonical(type ?? 'movie'), page);
      return Right(_mapList(response, _canonical(type ?? 'movie')));
    } catch (e) {
      return Left(_failure(e));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getTrending({
    String? type,
    String timeWindow = 'week',
  }) async {
    try {
      final response = await _api.getTrendingContent();
      return Right(_mapList(response, 'movie', allowMixed: true));
    } catch (e) {
      return Left(_failure(e));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getPopular({
    String? type,
    int page = 1,
  }) async {
    try {
      final response = await _api.getPopularContent(
          mediaType: _canonical(type ?? 'movie'), page: page,);
      return Right(_mapList(response, _canonical(type ?? 'movie')));
    } catch (e) {
      return Left(_failure(e));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getTopRated({
    String? type,
    int page = 1,
  }) async {
    try {
      final response = await _api.getTopRatedContent(
          mediaType: _canonical(type ?? 'movie'), page: page,);
      return Right(_mapList(response, _canonical(type ?? 'movie')));
    } catch (e) {
      return Left(_failure(e));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getNewReleases({
    String? type,
    int page = 1,
  }) async {
    return getPopular(type: type, page: page);
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getByGenre({
    required String genre,
    String? type,
    int page = 1,
  }) async {
    try {
      final response = await _api.discoverContent(
        mediaType: _canonical(type ?? 'movie'),
        genre: genre,
        page: page,
      );
      return Right(_mapList(response, _canonical(type ?? 'movie')));
    } catch (e) {
      return Left(_failure(e));
    }
  }

  @override
  Future<Either<Failure, ContentEntity>> getContentDetails({
    required String id,
    required String type,
  }) async {
    try {
      final response = await _api.getContentDetails(id, _canonical(type));
      if (response.statusCode != 200 || response.data == null) {
        return const Left(
            ServerFailure(message: 'Réponse catalogue non valide'),);
      }
      final entry = _mapToEntity(response.data!, _canonical(type));
      if (entry.id != id || entry.type != _canonical(type)) {
        return const Left(
            ServerFailure(message: 'Identité catalogue non confirmée'),);
      }
      return Right(entry);
    } catch (e) {
      return Left(_failure(e));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getSimilar({
    required String id,
    required String type,
  }) async {
    try {
      final response = await _api.getSimilarContent(id, _canonical(type));
      return Right(_mapList(response, _canonical(type), allowMixed: true));
    } catch (e) {
      return Left(_failure(e));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getRecommendations({
    required String id,
    required String type,
  }) async {
    try {
      final response = await _api.getRecommendations(id, _canonical(type));
      return Right(_mapList(response, _canonical(type), allowMixed: true));
    } catch (e) {
      return Left(_failure(e));
    }
  }

  @override
  Future<Either<Failure, Map<String, String>>> getGenres(String type) async {
    try {
      final response = type == 'movie'
          ? await _api.getMovieGenres(
              'placeholder_key',
              'fr-FR',
            ) // API Key is handled by BackendApiService/Dio Interceptor
          : await _api.getSeriesGenres('placeholder_key', 'fr-FR');

      final genres = response.data?['genres'] as List? ?? [];
      final map = {
        for (var g in genres)
          (g as Map<String, dynamic>)['id'].toString(): g['name'].toString(),
      };
      return Right(map);
    } catch (e) {
      return Left(_failure(e));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> discover({
    String? type,
    String? genre,
    int? year,
    String? sortBy,
    int page = 1,
  }) async {
    try {
      final response = await _api.discoverContent(
        mediaType: _canonical(type ?? 'movie'),
        genre: genre,
        year: year,
        page: page,
      );
      return Right(_mapList(response, _canonical(type ?? 'movie')));
    } catch (e) {
      return Left(_failure(e));
    }
  }

  static const _types = {'movie', 'tv', 'anime', 'manga', 'comic'};
  String _canonical(String type) =>
      type.toLowerCase() == 'series' ? 'tv' : type.toLowerCase();

  Failure _failure(Object error) {
    if (error is DioException) {
      final status = error.response?.statusCode;
      if (status == 401 || status == 403) {
        return const UnauthorizedFailure(message: 'Accès refusé');
      }
      if (status == 404) {
        return const NotFoundFailure(message: 'Titre introuvable');
      }
      if (status == 429) {
        return const RateLimitFailure(message: 'Trop de requêtes');
      }
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        return const NetworkFailure(message: 'Connexion indisponible');
      }
    }
    return const ServerFailure(
        message: 'Catalogue indisponible ou réponse non valide',);
  }

  List<ContentEntity> _mapList(
    Response<Map<String, dynamic>> response,
    String fallback, {
    bool allowMixed = false,
  }) {
    final rows = response.data?['results'];
    if (response.statusCode != 200 || rows is! List) {
      throw const FormatException('Invalid catalogue response');
    }
    final result = <String, ContentEntity>{};
    var partial = response.data?['partial'] == true;
    for (final row in rows) {
      if (row is! Map<String, dynamic>) {
        partial = true;
        continue;
      }
      // Known exclusions are not malformed catalogue rows.
      if (row['media_type'] == 'person' || row['adult'] == true) {
        continue;
      }
      try {
        final item = _mapToEntity(row, fallback);
        if (!allowMixed && item.type != fallback) {
          partial = true;
          continue;
        }
        result.putIfAbsent('${item.type}:${item.id}', () => item);
      } catch (_) {
        // Keep valid items, but don't claim a complete page.
        partial = true;
      }
    }
    if (partial && result.isEmpty) {
      throw const FormatException('No verified catalogue items');
    }
    return List.unmodifiable(
      result.values.map(
        (item) => item.copyWith(
          isCatalogFallback: response.data?['fallback'] == true,
          isCatalogPartial: partial,
        ),
      ),
    );
  }

  String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  int? _positiveInt(Object? value) => value is num &&
          value.isFinite &&
          value > 0 &&
          value == value.roundToDouble()
      ? value.toInt()
      : null;

  double? _score(Object? value, {double max = 10}) =>
      value is num && value.isFinite && value >= 0 && value <= max
          ? value.toDouble() / (max / 10)
          : null;

  List<String> _genres(Object? value) {
    if (value is! List) return const [];
    return List.unmodifiable(value
        .map((row) {
          return _text(row is Map ? row['name'] : row);
        })
        .whereType<String>()
        .toSet(),);
  }

  String? _aniDescription(Object? value) {
    final text = _text(value);
    if (text == null) return null;
    return text
        .replaceAll(RegExp(r'<br\s*/?>|</p>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&nbsp;', ' ')
        .trim();
  }

  ({int? year, String? date}) _release(Map<String, dynamic> json) {
    final raw = json['release_date'] ?? json['first_air_date'];
    int? year;
    int? month;
    int? day;
    if (json['start_date'] is Map) {
      // The AniList date components are authoritative. Some old cached
      // compatibility payloads fabricated January 1 from a year alone.
      final start = json['start_date'] as Map;
      year = _positiveInt(start['year']);
      month = _positiveInt(start['month']);
      day = _positiveInt(start['day']);
    } else if (raw is String) {
      final match = RegExp(r'^(\d{4})(?:-(\d{2})-(\d{2}))?$').firstMatch(raw);
      if (match != null) {
        year = int.tryParse(match.group(1)!);
        month = int.tryParse(match.group(2) ?? '');
        day = int.tryParse(match.group(3) ?? '');
      }
    }
    if (year == null || year < 1 || year > 9999) {
      return (year: null, date: null);
    }
    if (month == null ||
        day == null ||
        month < 1 ||
        month > 12 ||
        day < 1 ||
        day > 31) {
      return (year: year, date: null);
    }
    final date = DateTime.utc(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      return (year: year, date: null);
    }
    return (
      year: year,
      date:
          '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}'
    );
  }

  ContentEntity _mapToEntity(Map<String, dynamic> json, String fallback) {
    final id = json['id']?.toString() ?? '';
    final title = _text(json['title']) ?? _text(json['name']);
    final type = _canonical(
        _text(json['media_type']) ?? _text(json['type']) ?? fallback,);
    if (id.isEmpty ||
        title == null ||
        !_types.contains(type) ||
        (type != 'comic' && !RegExp(r'^[1-9][0-9]{0,20}$').hasMatch(id))) {
      throw const FormatException('Invalid catalogue identity');
    }
    final release = _release(json);
    final ani =
        json['source'] == 'anilist' || type == 'anime' || type == 'manga';
    final runtimes = json['episode_run_time'];
    final runtime = _positiveInt(json['runtime']) ??
        (runtimes is List
            ? runtimes.map(_positiveInt).whereType<int>().firstOrNull
            : null);
    return ContentEntity(
      id: id,
      title: title,
      originalTitle:
          _text(json['original_title']) ?? _text(json['original_name']),
      overview: ani
          ? _aniDescription(json['description'] ?? json['overview'])
          : _text(json['overview']),
      posterPath: _text(json['poster_path']),
      backdropPath: _text(json['backdrop_path']) ??
          (ani ? _text(json['banner_image']) : null),
      type: type,
      genres: _genres(json['genres']),
      rating: _score(json['vote_average']) ??
          (ani ? _score(json['average_score'], max: 100) : null),
      releaseYear: release.year,
      releaseDate: release.date,
      runtime: runtime,
      status: _text(json['status']),
      originalLanguage: _text(json['original_language']),
      episodeCount: _positiveInt(json['number_of_episodes']) ??
          (ani ? _positiveInt(json['episodes']) : null),
      seasonCount: _positiveInt(json['number_of_seasons']),
      isAdult: json['adult'] == true,
      popularity: json['popularity'] is num
          ? (json['popularity'] as num).toDouble()
          : 0.0,
      voteCount: _positiveInt(json['vote_count']),
    );
  }
}
