import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/env_config.dart';

/// Lightweight, direct TMDB client used as a development fallback when the
/// FastAPI backend is unreachable.
///
/// In production we still prefer the backend (which adds caching, AniList
/// fusion, MyAnimeList integration, etc.). But during development the
/// app must never look broken just because the backend isn't running.
class TmdbDirectService {
  TmdbDirectService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: AppConstants.tmdbBaseUrl,
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 12),
              ),
            ) {
    if (kDebugMode) {
      _dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            debugPrint('[TMDB] -> ${options.method} ${options.path}');
            debugPrint('[TMDB] query=${options.queryParameters}');
            handler.next(options);
          },
          onResponse: (response, handler) {
            final data = response.data;
            final count =
                (data is Map<String, dynamic> && data['results'] is List)
                    ? (data['results'] as List).length
                    : null;
            debugPrint(
              '[TMDB] <- ${response.statusCode} ${response.requestOptions.path} '
              'results=${count ?? 'n/a'}',
            );
            handler.next(response);
          },
          onError: (error, handler) {
            final status = error.response?.statusCode;
            final body = error.response?.data;
            debugPrint(
              '[TMDB] xx status=$status path=${error.requestOptions.path}',
            );
            debugPrint('[TMDB] xx body=$body');
            handler.next(error);
          },
        ),
      );
    }
  }

  final Dio _dio;

  bool get isAvailable => EnvConfig.isTmdbConfigured;

  Map<String, dynamic> _baseQuery({int page = 1, String language = 'fr-FR'}) =>
      {
        'api_key': EnvConfig.tmdbApiKey,
        'language': language,
        'page': page,
      };

  Future<List<Map<String, dynamic>>> getTrending({
    String window = 'day',
  }) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/trending/all/$window',
      queryParameters: _baseQuery(),
    );
    return _extractResults(res.data);
  }

  Future<List<Map<String, dynamic>>> getPopularMovies({int page = 1}) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/movie/popular',
      queryParameters: _baseQuery(page: page),
    );
    return _extractResults(res.data, defaultType: 'movie');
  }

  Future<List<Map<String, dynamic>>> getTopRatedMovies({int page = 1}) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/movie/top_rated',
      queryParameters: _baseQuery(page: page),
    );
    return _extractResults(res.data, defaultType: 'movie');
  }

  Future<List<Map<String, dynamic>>> search(
    String query, {
    int page = 1,
  }) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/search/multi',
      queryParameters: {
        ..._baseQuery(page: page),
        'query': query,
        'include_adult': false,
      },
    );
    return _extractResults(res.data);
  }

  List<Map<String, dynamic>> _extractResults(
    Map<String, dynamic>? data, {
    String? defaultType,
  }) {
    final results = (data?['results'] as List<dynamic>?) ?? const [];
    return results
        .whereType<Map<String, dynamic>>()
        .map(
          (e) => {
            ...e,
            if (defaultType != null && e['media_type'] == null)
              'media_type': defaultType,
          },
        )
        .toList();
  }
}
