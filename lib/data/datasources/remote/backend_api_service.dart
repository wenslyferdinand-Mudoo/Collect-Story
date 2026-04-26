import 'package:dio/dio.dart';
import '../../../core/network/dio_client.dart';

/// Backend API Service - Direct Dio implementation
class BackendApiService {
  BackendApiService({Dio? dio}) : _dio = dio ?? DioClient().dio;
  final Dio _dio;

  // ====================
  // Health & Status
  // ====================

  Future<Response<Map<String, dynamic>>> healthCheck() async {
    return _dio.get<Map<String, dynamic>>('/health');
  }

  Future<Response<Map<String, dynamic>>> getApiInfo() async {
    return _dio.get<Map<String, dynamic>>('/');
  }

  // ====================
  // Authentication
  // ====================

  Future<Response<Map<String, dynamic>>> loginWithFirebase(
    String firebaseToken,
  ) async {
    return _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/firebase',
      data: {'firebase_token': firebaseToken},
    );
  }

  Future<Response<Map<String, dynamic>>> refreshToken(
    String refreshToken,
  ) async {
    return _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/refresh',
      data: {'refresh_token': refreshToken},
    );
  }

  Future<Response<void>> logout() async {
    return _dio.post<void>('/api/v1/auth/logout');
  }

  Future<Response<Map<String, dynamic>>> getCurrentUser() async {
    return _dio.get<Map<String, dynamic>>('/api/v1/auth/me');
  }

  // ====================
  // Content (TMDb + AniList)
  // ====================

  Future<Response<Map<String, dynamic>>> getTrendingContent() async {
    return _dio.get<Map<String, dynamic>>('/api/v1/content/trending');
  }

  Future<Response<Map<String, dynamic>>> searchContent(
    String query,
    String type,
    int page,
  ) async {
    return _dio.get<Map<String, dynamic>>(
      '/api/v1/content/search',
      queryParameters: {
        'query': query,
        'type': type,
        'page': page,
      },
    );
  }

  Future<Response<Map<String, dynamic>>> getMovieDetails(
    String movieId,
  ) async {
    return _dio.get<Map<String, dynamic>>('/api/v1/content/movie/$movieId');
  }

  Future<Response<Map<String, dynamic>>> getSeriesDetails(
    String seriesId,
  ) async {
    return _dio.get<Map<String, dynamic>>('/api/v1/content/tv/$seriesId');
  }

  Future<Response<Map<String, dynamic>>> getAnimeDetails(int animeId) async {
    return _dio.get<Map<String, dynamic>>('/api/v1/content/anime/$animeId');
  }

  Future<Response<Map<String, dynamic>>> getMangaDetails(int mangaId) async {
    return _dio.get<Map<String, dynamic>>('/api/v1/content/manga/$mangaId');
  }

  Future<Response<Map<String, dynamic>>> getTrendingAnime() async {
    return _dio.get<Map<String, dynamic>>('/api/v1/content/anime/trending');
  }

  Future<Response<Map<String, dynamic>>> getPopularAnime() async {
    return _dio.get<Map<String, dynamic>>('/api/v1/content/anime/popular');
  }

  Future<Response<Map<String, dynamic>>> getPopularContent({
    String mediaType = 'movie',
    int page = 1,
  }) async {
    return _dio.get<Map<String, dynamic>>(
      '/api/v1/content/popular',
      queryParameters: {'media_type': mediaType, 'page': page},
    );
  }

  Future<Response<Map<String, dynamic>>> getTopRatedContent({
    String mediaType = 'movie',
    int page = 1,
  }) async {
    return _dio.get<Map<String, dynamic>>(
      '/api/v1/content/top-rated',
      queryParameters: {'media_type': mediaType, 'page': page},
    );
  }

  Future<Response<Map<String, dynamic>>> getContentVideos(
    String contentId,
    String contentType,
  ) async {
    final path = contentType == 'tv'
        ? '/api/v1/content/tv/$contentId/videos'
        : '/api/v1/content/movie/$contentId/videos';
    return _dio.get<Map<String, dynamic>>(path);
  }

  Future<Response<Map<String, dynamic>>> getContentCredits(
    String contentId,
    String contentType,
  ) async {
    final path = contentType == 'tv'
        ? '/api/v1/content/tv/$contentId/credits'
        : '/api/v1/content/movie/$contentId/credits';
    return _dio.get<Map<String, dynamic>>(path);
  }

  Future<Response<Map<String, dynamic>>> getSimilarContent(
    String contentId,
    String contentType,
  ) async {
    final path = contentType == 'tv'
        ? '/api/v1/content/tv/$contentId/similar'
        : '/api/v1/content/movie/$contentId/similar';
    return _dio.get<Map<String, dynamic>>(path);
  }

  Future<Response<Map<String, dynamic>>> getContentDetails(
    String contentId,
    String contentType,
  ) async {
    switch (contentType) {
      case 'tv':
        return getSeriesDetails(contentId);
      case 'anime':
        return getAnimeDetails(int.tryParse(contentId) ?? 0);
      case 'manga':
        return getMangaDetails(int.tryParse(contentId) ?? 0);
      default:
        return getMovieDetails(contentId);
    }
  }

  // ====================
  // YouTube (trailers/search via backend — API key never exposed to Flutter)
  // ====================

  /// Search YouTube for trailers by content title.
  /// Returns: videoId, title, thumbnails, channelTitle, publishedAt,
  ///          youtubeUrl, embedUrl, duration, viewCount, likeCount.
  Future<Response<Map<String, dynamic>>> getYouTubeTrailer(
    String title, {
    String language = 'fr',
    int maxResults = 5,
  }) async {
    return _dio.get<Map<String, dynamic>>(
      '/api/v1/youtube/trailer',
      queryParameters: {
        'title': title,
        'language': language,
        'max_results': maxResults,
      },
    );
  }

  /// Generic YouTube search (trailers, interviews, behind-the-scenes).
  Future<Response<Map<String, dynamic>>> searchYouTube(
    String query, {
    int maxResults = 10,
  }) async {
    return _dio.get<Map<String, dynamic>>(
      '/api/v1/youtube/search',
      queryParameters: {
        'q': query,
        'max_results': maxResults,
      },
    );
  }

  /// Search YouTube videos by content title and category.
  /// category: trailer | interview | making-of | fan
  Future<Response<Map<String, dynamic>>> getYouTubeByCategory(
    String title,
    String category, {
    String language = 'fr',
    int maxResults = 5,
  }) async {
    return _dio.get<Map<String, dynamic>>(
      '/api/v1/youtube/content',
      queryParameters: {
        'title': title,
        'category': category,
        'language': language,
        'max_results': maxResults,
      },
    );
  }

  /// Get full details for a specific YouTube video ID.
  Future<Response<Map<String, dynamic>>> getYouTubeVideoDetails(
    String videoId,
  ) async {
    return _dio.get<Map<String, dynamic>>('/api/v1/youtube/video/$videoId');
  }

  // ====================
  // Collections
  // ====================

  Future<Response<List<dynamic>>> getUserCollections() async {
    return _dio.get<List<dynamic>>('/api/v1/collections');
  }

  Future<Response<Map<String, dynamic>>> addToCollection(
    Map<String, dynamic> body,
  ) async {
    return _dio.post<Map<String, dynamic>>(
      '/api/v1/collections',
      data: body,
    );
  }

  Future<Response<void>> removeFromCollection(String itemId) async {
    return _dio.delete<void>('/api/v1/collections/$itemId');
  }

  // ====================
  // Gamification
  // ====================

  Future<Response<Map<String, dynamic>>> getGamificationStats() async {
    return _dio.get<Map<String, dynamic>>('/api/v1/gamification/stats');
  }

  Future<Response<Map<String, dynamic>>> getStreakInfo() async {
    return _dio.get<Map<String, dynamic>>('/api/v1/gamification/streak');
  }

  Future<Response<List<dynamic>>> getUserBadges() async {
    return _dio.get<List<dynamic>>('/api/v1/gamification/badges');
  }

  Future<Response<Map<String, dynamic>>> completeQuiz(
    Map<String, dynamic> body,
  ) async {
    return _dio.post<Map<String, dynamic>>(
      '/api/v1/gamification/quiz-complete',
      data: body,
    );
  }

  Future<Response<Map<String, dynamic>>> addMemoryTag(
    Map<String, dynamic> body,
  ) async {
    return _dio.post<Map<String, dynamic>>(
      '/api/v1/gamification/memory-tag',
      data: body,
    );
  }

  Future<Response<List<dynamic>>> getLeaderboard() async {
    return _dio.get<List<dynamic>>('/api/v1/gamification/leaderboard');
  }
}
