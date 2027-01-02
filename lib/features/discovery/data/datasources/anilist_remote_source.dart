/*
 * Collect Story - AniList Remote Data Source
 * Handles all AniList API calls through FastAPI backend
 * Never calls AniList directly - respects SECURITY.md
 */

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/constants/env_config.dart';
import '../../../../core/errors/exceptions.dart';
import '../models/anime_model.dart';
import '../models/manga_model.dart';

abstract class AniListRemoteSource {
  /// Search anime across AniList database
  Future<List<AnimeModel>> searchAnime(String query, {int page = 1});

  /// Search manga across AniList database
  Future<List<MangaModel>> searchManga(String query, {int page = 1});

  /// Get detailed anime information
  Future<AnimeModel> getAnimeDetails(int animeId);

  /// Get detailed manga information
  Future<MangaModel> getMangaDetails(int mangaId);

  /// Get trending anime
  Future<List<AnimeModel>> getTrendingAnime({int page = 1, int perPage = 20});

  /// Get popular anime
  Future<List<AnimeModel>> getPopularAnime({int page = 1, int perPage = 20});

  /// Unified search for both anime and manga
  Future<Map<String, List<dynamic>>> searchAll(String query, {int page = 1});
}

@LazySingleton(as: AniListRemoteSource)
class AniListRemoteSourceImpl implements AniListRemoteSource {
  AniListRemoteSourceImpl(this._dio);
  final Dio _dio;

  String get _baseUrl => EnvConfig.fastApiBaseUrl;

  Future<Options> _firebaseOptions() async {
    if (EnvConfig.backendOrigin == null) {
      throw const ServerException('Backend origin is not configured.');
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const AuthenticationException(
        'A Firebase session is required to access AniList content.',
      );
    }
    final token = await user.getIdToken();
    if (token == null ||
        token.isEmpty ||
        FirebaseAuth.instance.currentUser?.uid != user.uid) {
      throw const AuthenticationException(
          'Unable to obtain Firebase ID token.',);
    }
    return Options(
      followRedirects: false,
      maxRedirects: 0,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );
  }

  @override
  Future<List<AnimeModel>> searchAnime(String query, {int page = 1}) async {
    try {
      final response = await _dio.get(
        '$_baseUrl/api/v1/content/search',
        queryParameters: {
          'query': query,
          'media_type': 'anime',
          'page': page,
        },
        options: await _firebaseOptions(),
      );

      final results = response.data['results'] as List<dynamic>;
      return results
          .where(
            (item) => item['type'] == 'ANIME' || item['media_type'] == 'anime',
          )
          .map((json) => AnimeModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw _handleDioError(e, 'Failed to search anime');
    }
  }

  @override
  Future<List<MangaModel>> searchManga(String query, {int page = 1}) async {
    try {
      final response = await _dio.get(
        '$_baseUrl/api/v1/content/search',
        queryParameters: {
          'query': query,
          'media_type': 'manga',
          'page': page,
        },
        options: await _firebaseOptions(),
      );

      final results = response.data['results'] as List<dynamic>;
      return results
          .where(
            (item) => item['type'] == 'MANGA' || item['media_type'] == 'manga',
          )
          .map((json) => MangaModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw _handleDioError(e, 'Failed to search manga');
    }
  }

  @override
  Future<AnimeModel> getAnimeDetails(int animeId) async {
    try {
      final response = await _dio.get(
        '$_baseUrl/api/v1/content/anime/$animeId',
        options: await _firebaseOptions(),
      );

      return AnimeModel.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _handleDioError(e, 'Failed to get anime details');
    }
  }

  @override
  Future<MangaModel> getMangaDetails(int mangaId) async {
    try {
      final response = await _dio.get(
        '$_baseUrl/api/v1/content/manga/$mangaId',
        options: await _firebaseOptions(),
      );

      return MangaModel.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _handleDioError(e, 'Failed to get manga details');
    }
  }

  @override
  Future<List<AnimeModel>> getTrendingAnime({
    int page = 1,
    int perPage = 20,
  }) async {
    try {
      final response = await _dio.get(
        '$_baseUrl/api/v1/content/anime/trending',
        queryParameters: {
          'page': page,
          'per_page': perPage,
        },
        options: await _firebaseOptions(),
      );

      final results = response.data['results'] as List<dynamic>;
      return results
          .map((json) => AnimeModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw _handleDioError(e, 'Failed to get trending anime');
    }
  }

  @override
  Future<List<AnimeModel>> getPopularAnime({
    int page = 1,
    int perPage = 20,
  }) async {
    try {
      final response = await _dio.get(
        '$_baseUrl/api/v1/content/anime/popular',
        queryParameters: {
          'page': page,
          'per_page': perPage,
        },
        options: await _firebaseOptions(),
      );

      final results = response.data['results'] as List<dynamic>;
      return results
          .map((json) => AnimeModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw _handleDioError(e, 'Failed to get popular anime');
    }
  }

  @override
  Future<Map<String, List<dynamic>>> searchAll(
    String query, {
    int page = 1,
  }) async {
    try {
      final response = await _dio.get(
        '$_baseUrl/api/v1/content/search',
        queryParameters: {
          'query': query,
          'page': page,
        },
        options: await _firebaseOptions(),
      );

      final results = response.data['results'] as List<dynamic>;

      final animeList = <AnimeModel>[];
      final mangaList = <MangaModel>[];

      for (final item in results) {
        final type = item['type'] ?? item['media_type'];
        if (type == 'ANIME' || type == 'anime') {
          animeList.add(AnimeModel.fromJson(item as Map<String, dynamic>));
        } else if (type == 'MANGA' || type == 'manga') {
          mangaList.add(MangaModel.fromJson(item as Map<String, dynamic>));
        }
      }

      return {
        'anime': animeList,
        'manga': mangaList,
      };
    } on DioException catch (e) {
      throw _handleDioError(e, 'Failed to search content');
    }
  }

  Exception _handleDioError(DioException e, String message) {
    switch (e.response?.statusCode) {
      case 401:
        return const AuthenticationException('Invalid API key or unauthorized');
      case 404:
        return const NotFoundException('Content not found');
      case 429:
        return const RateLimitException(
          'Rate limit exceeded. Please try again later',
        );
      case 503:
        return const ServerException('AniList service unavailable');
      default:
        return ServerException('$message: ${e.message}');
    }
  }
}
