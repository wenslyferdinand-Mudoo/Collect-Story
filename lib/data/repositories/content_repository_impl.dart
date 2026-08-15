import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';

import '../../core/errors/failures.dart';
import '../../domain/entities/content_entity.dart';
import '../../domain/repositories/content_repository.dart';
import '../datasources/remote/backend_api_service.dart';
import '../datasources/remote/tmdb_direct_service.dart';

/// Implementation of [ContentRepository] backed by the FastAPI backend, with
/// a direct-to-TMDB fallback (via [TmdbDirectService]) so the home/search
/// screens never look broken just because the backend is unreachable.
///
/// This is the *only* place in the app allowed to call [BackendApiService]
/// or [TmdbDirectService] for content discovery. [DiscoveryNotifier] must
/// depend on [ContentRepository], never on those services directly.
class ContentRepositoryImpl implements ContentRepository {
  ContentRepositoryImpl({
    BackendApiService? api,
    TmdbDirectService? tmdb,
    Logger? logger,
  })  : _api = api ?? BackendApiService(),
        _tmdb = tmdb ?? TmdbDirectService(),
        _logger = logger ?? Logger();

  final BackendApiService _api;
  final TmdbDirectService _tmdb;
  final Logger _logger;

  // ---------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------

  @override
  Future<Either<Failure, List<ContentEntity>>> getTrending() async {
    try {
      final raw = await _fetchTrendingRaw();
      return Right(_parseList(raw));
    } catch (e) {
      _logger.e('ContentRepository.getTrending failed: $e');
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getPopular() async {
    try {
      final raw = await _fetchPopularRaw();
      return Right(_parseList(raw));
    } catch (e) {
      _logger.e('ContentRepository.getPopular failed: $e');
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getTopRated() async {
    try {
      final raw = await _fetchTopRatedRaw();
      return Right(_parseList(raw));
    } catch (e) {
      _logger.e('ContentRepository.getTopRated failed: $e');
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> search(
    String query, {
    String type = 'movie',
  }) async {
    try {
      var raw = const <Map<String, dynamic>>[];
      try {
        final res = await _api.searchContent(query, type, 1);
        raw = ((res.data?['results'] as List<dynamic>?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .toList();
      } catch (e) {
        _logDioError('backend search', e);
      }
      if (raw.isEmpty && _tmdb.isAvailable) {
        raw = await _tmdb.search(query);
      }
      return Right(_parseList(raw));
    } catch (e) {
      _logger.e('ContentRepository.search failed: $e');
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> unifiedSearch(
    String query, {
    String type = 'all',
    String? genre,
    int? year,
    double? minRating,
    int page = 1,
  }) async {
    try {
      var raw = const <Map<String, dynamic>>[];
      try {
        final res = await _api.searchAll(
          query,
          type: type == 'all' ? null : type,
          genre: genre,
          year: year,
          minRating: minRating,
          page: page,
        );
        raw = ((res.data?['results'] as List<dynamic>?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .toList();
      } catch (e) {
        _logDioError('unified search', e);
      }
      // Fallback to TMDb direct if the backend returned nothing (anime/manga
      // aren't served by TMDB, so skip the fallback for those types).
      if (raw.isEmpty &&
          _tmdb.isAvailable &&
          type != 'anime' &&
          type != 'manga') {
        try {
          raw = await _tmdb.search(query);
        } catch (e) {
          _logDioError('tmdb fallback', e);
        }
      }
      return Right(_parseList(raw));
    } catch (e) {
      _logger.e('ContentRepository.unifiedSearch failed: $e');
      return Left(ServerFailure(message: e.toString()));
    }
  }

  // ---------------------------------------------------------------------
  // Backend → TMDB direct fallback (raw JSON)
  // ---------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> _fetchTrendingRaw() async {
    try {
      final res =
          await _api.getTrendingContent().timeout(const Duration(seconds: 8));
      final results = (res.data?['results'] as List<dynamic>?) ?? const [];
      if (results.isNotEmpty) {
        return results.whereType<Map<String, dynamic>>().toList();
      }
    } catch (e) {
      _logDioError('backend trending', e);
    }
    if (_tmdb.isAvailable) {
      try {
        return await _tmdb.getTrending(window: 'week');
      } catch (e) {
        _logDioError('tmdb trending', e);
      }
    }
    return const [];
  }

  Future<List<Map<String, dynamic>>> _fetchPopularRaw() async {
    try {
      final res =
          await _api.getPopularContent().timeout(const Duration(seconds: 8));
      final results = (res.data?['results'] as List<dynamic>?) ?? const [];
      if (results.isNotEmpty) {
        return results.whereType<Map<String, dynamic>>().toList();
      }
    } catch (e) {
      _logDioError('backend popular', e);
    }
    if (_tmdb.isAvailable) {
      try {
        return await _tmdb.getPopularMovies();
      } catch (e) {
        _logDioError('tmdb popular', e);
      }
    }
    return const [];
  }

  Future<List<Map<String, dynamic>>> _fetchTopRatedRaw() async {
    try {
      final res =
          await _api.getTopRatedContent().timeout(const Duration(seconds: 8));
      final results = (res.data?['results'] as List<dynamic>?) ?? const [];
      if (results.isNotEmpty) {
        return results.whereType<Map<String, dynamic>>().toList();
      }
    } catch (e) {
      _logDioError('backend top-rated', e);
    }
    if (_tmdb.isAvailable) {
      try {
        return await _tmdb.getTopRatedMovies();
      } catch (e) {
        _logDioError('tmdb top-rated', e);
      }
    }
    return const [];
  }

  // ---------------------------------------------------------------------
  // Parsing
  // ---------------------------------------------------------------------

  List<ContentEntity> _parseList(List<Map<String, dynamic>> raw) => raw
      .where((m) {
        final mediaType =
            (m['media_type'] as String?) ?? (m['type'] as String?) ?? 'movie';
        if (mediaType == 'person') return false;
        final id = m['id'];
        return id != null && id.toString().isNotEmpty;
      })
      .map(_parseOne)
      .toList(growable: false);

  ContentEntity _parseOne(Map<String, dynamic> map) {
    final mediaType =
        (map['media_type'] as String?) ?? (map['type'] as String?) ?? 'movie';
    final type = mediaType == 'tv' ? 'series' : mediaType;
    final dateStr =
        (map['release_date'] as String?) ?? (map['first_air_date'] as String?);
    int? year;
    if (dateStr != null && dateStr.length >= 4) {
      year = int.tryParse(dateStr.substring(0, 4));
    }
    return ContentEntity(
      id: map['id']?.toString() ?? '',
      title: (map['title'] as String?) ??
          (map['name'] as String?) ??
          (map['original_title'] as String?) ??
          (map['original_name'] as String?) ??
          '',
      originalTitle: (map['original_title'] as String?) ??
          (map['original_name'] as String?),
      overview: map['overview'] as String?,
      posterPath: map['poster_path'] as String?,
      backdropPath: map['backdrop_path'] as String?,
      type: type,
      rating: (map['vote_average'] as num?)?.toDouble(),
      releaseYear: year,
      releaseDate: dateStr,
      popularity: (map['popularity'] as num?)?.toDouble() ?? 0.0,
      voteCount: map['vote_count'] as int?,
    );
  }

  void _logDioError(String scope, Object error) {
    if (!kDebugMode) return;
    if (error is DioException) {
      final status = error.response?.statusCode;
      final body = error.response?.data;
      debugPrint(
        '[ContentRepository] $scope DioError status=$status message=${error.message}',
      );
      debugPrint('[ContentRepository] $scope response=$body');
      return;
    }
    debugPrint('[ContentRepository] $scope failed: $error');
  }
}
