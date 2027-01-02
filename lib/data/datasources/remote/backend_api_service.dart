import 'package:dio/dio.dart';
import '../../../core/network/dio_client.dart';

/// Backend API Service - Direct Dio implementation.
///
/// This class mirrors the FastAPI endpoints under `/api/v1`. All paths and
/// query parameters are kept in sync with the backend routers so the Flutter
/// client never has to guess the contract.
class BackendApiService {
  BackendApiService({Dio? dio, String? expectedFirebaseUid})
      : _dio = dio ?? _sharedDio,
        _expectedFirebaseUid = expectedFirebaseUid;

  // One interceptor/refresh coordinator for all default backend repositories.
  static final Dio _sharedDio = DioClient().dio;
  final Dio _dio;
  final String? _expectedFirebaseUid;
  Options? get _ownerOptions => _expectedFirebaseUid == null
      ? null
      : Options(
          extra: {DioClient.expectedFirebaseUidKey: _expectedFirebaseUid},
        );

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

  Future<Response<void>> logout(
    String refreshToken, {
    required String expectedAccessToken,
  }) async {
    return _dio.post<void>(
      '/api/v1/auth/logout',
      options: Options(
        extra: {DioClient.expectedAccessTokenKey: expectedAccessToken},
      ),
      data: {'refresh_token': refreshToken},
    );
  }

  Future<Response<Map<String, dynamic>>> getCurrentUser() async {
    return _dio.get<Map<String, dynamic>>('/api/v1/auth/me');
  }

  // ====================
  // Users
  // ====================

  Future<Response<Map<String, dynamic>>> getMyProfile() async {
    return _dio.get<Map<String, dynamic>>('/api/v1/users/me');
  }

  Future<Response<Map<String, dynamic>>> deleteMyAccount({
    required String expectedFirebaseUid,
  }) async {
    if (expectedFirebaseUid.isEmpty) {
      throw StateError('Expected account is required.');
    }
    return _dio.delete<Map<String, dynamic>>(
      '/api/v1/users/me',
      options: Options(
        extra: {DioClient.expectedFirebaseUidKey: expectedFirebaseUid},
      ),
    );
  }

  Future<Response<Map<String, dynamic>>> updateMyProfile({
    String? displayName,
    Map<String, dynamic>? preferences,
  }) async {
    return _dio.patch<Map<String, dynamic>>(
      '/api/v1/users/me',
      queryParameters: {
        if (displayName != null) 'display_name': displayName,
        if (preferences != null) 'preferences': preferences,
      },
    );
  }

  Future<Response<Map<String, dynamic>>> getUserProfile(
    String userId,
  ) async {
    return _dio.get<Map<String, dynamic>>('/api/v1/users/$userId');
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
        'media_type': type,
        'page': page,
      },
    );
  }

  Future<Response<Map<String, dynamic>>> discoverContent({
    required String mediaType,
    String? genre,
    int? year,
    double? minRating,
    int page = 1,
  }) async {
    return _dio.get<Map<String, dynamic>>(
      '/api/v1/content/discover',
      queryParameters: {
        'media_type': mediaType,
        if (genre != null) 'genre': genre,
        if (year != null) 'year': year,
        if (minRating != null) 'min_rating': minRating,
        'page': page,
      },
    );
  }

  Future<Response<Map<String, dynamic>>> getMovieDetails(
    String movieId,
  ) async {
    return _dio.get<Map<String, dynamic>>('/api/v1/content/movie/$movieId');
  }

  Future<Response<Map<String, dynamic>>> getMovieGenres(
    String apiKey,
    String language,
  ) async {
    return _dio.get<Map<String, dynamic>>('/api/v1/content/movie/genres');
  }

  Future<Response<Map<String, dynamic>>> getSeriesGenres(
    String apiKey,
    String language,
  ) async {
    return _dio.get<Map<String, dynamic>>('/api/v1/content/tv/genres');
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

  Future<Response<Map<String, dynamic>>> getRecommendations(
    String contentId,
    String contentType,
  ) async {
    String path;
    switch (contentType) {
      case 'tv':
        path = '/api/v1/content/tv/$contentId/recommendations';
      case 'anime':
        path = '/api/v1/content/anime/$contentId/recommendations';
      case 'manga':
        path = '/api/v1/content/manga/$contentId/recommendations';
      default:
        path = '/api/v1/content/movie/$contentId/recommendations';
    }
    return _dio.get<Map<String, dynamic>>(path);
  }

  Future<Response<Map<String, dynamic>>> getWatchProviders(
    String contentId,
    String contentType,
  ) async {
    final path = contentType == 'tv'
        ? '/api/v1/content/tv/$contentId/watch-providers'
        : '/api/v1/content/movie/$contentId/watch-providers';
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
  // Search (advanced cross-source search)
  // ====================

  Future<Response<Map<String, dynamic>>> searchAll(
    String query, {
    String? type,
    String? genre,
    int? year,
    double? minRating,
    int page = 1,
  }) async {
    return _dio.get<Map<String, dynamic>>(
      '/api/v1/search/',
      queryParameters: {
        'q': query,
        if (type != null) 'type': type,
        if (genre != null) 'genre': genre,
        if (year != null) 'year': year,
        if (minRating != null) 'min_rating': minRating,
        'page': page,
      },
    );
  }

  Future<Response<Map<String, dynamic>>> getSearchSuggestions(
    String query, {
    int limit = 10,
    String? mediaType,
  }) async {
    return _dio.get<Map<String, dynamic>>(
      '/api/v1/search/suggestions',
      queryParameters: {
        'q': query,
        'limit': limit,
        if (mediaType != null) 'type': mediaType,
      },
    );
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

  Future<Response<Map<String, dynamic>>> getUserCollections({
    int limit = 100,
    String? startAfter,
  }) async {
    return _dio.get<Map<String, dynamic>>(
      '/api/v1/collections/',
      options: _ownerOptions,
      queryParameters: {
        'limit': limit,
        if (startAfter != null) 'start_after': startAfter,
      },
    );
  }

  Future<Response<Map<String, dynamic>>> addToCollection(
    Map<String, dynamic> body,
  ) async {
    final content = body['content'] as Map<String, dynamic>?;
    final backendBody = <String, dynamic>{
      'content_id': body['contentId'] ?? body['content_id'] ?? '',
      'content_type': (body['contentType'] ?? body['content_type']) == 'series'
          ? 'tv'
          : (body['contentType'] ?? body['content_type'] ?? 'movie'),
      'title': content?['title'] ?? body['title'] ?? '',
      'poster_url':
          content?['posterPath'] ?? body['posterPath'] ?? body['poster_url'],
      'rating': body['rating']?.toString(),
      'memory_tags': (body['memoryTag'] as String?) != null
          ? [body['memoryTag']]
          : const <String>[],
      'notes': body['review'] ?? body['notes'],
      'isFavorite': body['isFavorite'] ?? false,
      'watchlist': body['watchlist'] ?? false,
      'isRewatched': body['isRewatched'] ?? false,
      'rewatchCount': body['rewatchCount'] ?? 0,
      'watchedDate': body['watchedDate'],
      'recommendations': body['recommendations'] ?? const <String>[],
    };
    return _dio.post<Map<String, dynamic>>(
      '/api/v1/collections/items',
      options: _ownerOptions,
      data: backendBody,
    );
  }

  Future<Response<Map<String, dynamic>>> removeFromCollection(
    String itemId,
  ) async {
    return _dio.delete<Map<String, dynamic>>(
      '/api/v1/collections/items/$itemId',
      options: _ownerOptions,
    );
  }

  Future<Response<Map<String, dynamic>>> updateCollection(
    String itemId,
    Map<String, dynamic> body,
  ) async {
    // The API rejects an empty title, which legacy items still have.
    return _dio.put<Map<String, dynamic>>(
      '/api/v1/collections/items/$itemId',
      options: _ownerOptions,
      data: body['title'] == '' ? ({...body}..remove('title')) : body,
    );
  }

  Future<Response<Map<String, dynamic>>> getCollectionItem(
    String itemId,
  ) async {
    return _dio.get<Map<String, dynamic>>(
      '/api/v1/collections/items/$itemId',
      options: _ownerOptions,
    );
  }

  Future<Response<Map<String, dynamic>>> getCollectionStats() async {
    return _dio.get<Map<String, dynamic>>(
      '/api/v1/collections/stats',
      options: _ownerOptions,
    );
  }

  // ====================
  // Viewing History
  // ====================

  Future<Response<List<dynamic>>> getViewingHistory({
    String? contentId,
    String? contentType,
    int limit = 100,
    String? startAfter,
  }) async {
    return _dio.get<List<dynamic>>(
      '/api/v1/viewing-history/',
      queryParameters: {
        if (contentId != null) 'content_id': contentId,
        if (contentType != null) 'content_type': contentType,
        'limit': limit,
        if (startAfter != null) 'start_after': startAfter,
      },
      options: _ownerOptions,
    );
  }

  Future<Response<Map<String, dynamic>>> addViewingHistory(
    Map<String, dynamic> body,
  ) async {
    return _dio.post<Map<String, dynamic>>(
      '/api/v1/viewing-history/',
      data: body,
      options: _ownerOptions,
    );
  }

  Future<Response<Map<String, dynamic>>> updateViewingHistory(
    String entryId,
    Map<String, dynamic> body,
  ) async {
    return _dio.put<Map<String, dynamic>>(
      '/api/v1/viewing-history/$entryId',
      data: body,
      options: _ownerOptions,
    );
  }

  Future<Response<Map<String, dynamic>>> deleteViewingHistory(
      String entryId,) async {
    return _dio.delete<Map<String, dynamic>>(
      '/api/v1/viewing-history/$entryId',
      options: _ownerOptions,
    );
  }

  // ====================
  // Gamification
  // ====================

  Future<Response<Map<String, dynamic>>> getGamificationStats() async {
    return _dio.get<Map<String, dynamic>>(
      '/api/v1/gamification/stats',
      options: _ownerOptions,
    );
  }

  Future<Response<Map<String, dynamic>>> getStreakInfo() async {
    return _dio.get<Map<String, dynamic>>('/api/v1/gamification/streak',
        options: _ownerOptions,);
  }

  Future<Response<Map<String, dynamic>>> getXpHistory({int limit = 50}) async {
    return _dio.get<Map<String, dynamic>>(
      '/api/v1/gamification/xp-history',
      queryParameters: {'limit': limit},
      options: _ownerOptions,
    );
  }

  Future<Response<Map<String, dynamic>>> recordActivity() async {
    return _dio.post<Map<String, dynamic>>(
      '/api/v1/gamification/record-activity',
      options: _ownerOptions,
    );
  }

  Future<Response<Map<String, dynamic>>> getAvailableBadges() async {
    return _dio.get<Map<String, dynamic>>('/api/v1/gamification/badges',
        options: _ownerOptions,);
  }

  Future<Response<Map<String, dynamic>>> getUserBadges() async {
    return _dio.get<Map<String, dynamic>>('/api/v1/gamification/badges/my',
        options: _ownerOptions,);
  }

  Future<Response<Map<String, dynamic>>> completeQuiz({
    required String quizId,
    required List<int> answers,
  }) async {
    return _dio.post<Map<String, dynamic>>(
      '/api/v1/gamification/quiz/complete',
      queryParameters: {'quiz_id': quizId},
      data: {'answers': answers},
      options: _ownerOptions,
    );
  }

  Future<Response<Map<String, dynamic>>> getLeaderboard() async {
    return _dio.get<Map<String, dynamic>>('/api/v1/gamification/leaderboard',
        options: _ownerOptions,);
  }

  // ====================
  // Quiz
  // ====================

  Future<Response<Map<String, dynamic>>> getAvailableQuizzes(
      {int limit = 50, String? cursor,}) async {
    return _dio.get<Map<String, dynamic>>(
      '/api/v1/quiz/available',
      queryParameters: {'limit': limit, if (cursor != null) 'cursor': cursor},
      options: _ownerOptions,
    );
  }

  Future<Response<Map<String, dynamic>>> getQuizHistory(
      {int limit = 50, String? cursor,}) async {
    return _dio.get<Map<String, dynamic>>(
      '/api/v1/quiz/history',
      queryParameters: {'limit': limit, if (cursor != null) 'cursor': cursor},
      options: _ownerOptions,
    );
  }

  Future<Response<Map<String, dynamic>>> getQuizDetails(String quizId) async {
    return _dio.get<Map<String, dynamic>>('/api/v1/quiz/$quizId',
        options: _ownerOptions,);
  }

  Future<Response<Map<String, dynamic>>> generateQuiz({
    required String contentId,
    required String contentType,
    int numQuestions = 10,
  }) async {
    return _dio.post<Map<String, dynamic>>(
      '/api/v1/quiz/generate',
      queryParameters: {
        'content_id': contentId,
        'content_type': contentType,
        'num_questions': numQuestions,
      },
      options: _ownerOptions,
    );
  }

  Future<Response<Map<String, dynamic>>> submitQuiz({
    required String quizId,
    required List<int> answers,
    required int timeTaken,
  }) async {
    return _dio.post<Map<String, dynamic>>(
      '/api/v1/quiz/$quizId/submit',
      data: {
        'answers': answers,
        'time_taken': timeTaken,
      },
      options: _ownerOptions,
    );
  }
}
