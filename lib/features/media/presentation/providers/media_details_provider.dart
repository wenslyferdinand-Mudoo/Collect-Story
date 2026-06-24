import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/datasources/remote/backend_api_service.dart';
import '../../../../domain/entities/content_entity.dart';
import '../../../../features/discovery/presentation/providers/content_details_provider.dart';
import '../models/media_details_model.dart';

/// Production media details provider.
/// It wraps the existing [ContentDetails] data layer and enriches it with the
/// user's local viewing state (history count, in-collection flags, etc.).
class MediaDetailsNotifier extends StateNotifier<AsyncValue<MediaDetailsModel>> {
  MediaDetailsNotifier(this._api, this._contentId, this._contentType)
      : super(const AsyncValue.loading()) {
    load();
  }

  final BackendApiService _api;
  final String _contentId;
  final String _contentType;

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final detailsFuture = _api.getContentDetails(_contentId, _contentType);
      final videosFuture = _isTmdbType
          ? _api.getContentVideos(_contentId, _contentType)
          : _nullFuture<Map<String, dynamic>>();
      final creditsFuture = _isTmdbType
          ? _api.getContentCredits(_contentId, _contentType)
          : _nullFuture<Map<String, dynamic>>();
      final recommendationsFuture = _api.getRecommendations(
        _contentId,
        _contentType,
      );

      final results = await Future.wait([
        detailsFuture,
        videosFuture,
        creditsFuture,
        recommendationsFuture,
      ]);

      final details = _buildContentDetails(
        results[0].data,
        videosData: results[1].data,
        creditsData: results[2].data,
        recommendationsData: results[3].data,
      );

      state = AsyncValue.data(
        MediaDetailsModel(
          content: details,
          viewingHistoryCount: 0, // Hydrated by viewingHistoryProvider.
        ),
      );
    } catch (e, st) {
      if (kDebugMode) print('[MediaDetails] load failed: $e');
      state = AsyncValue.error(e, st);
    }
  }

  bool get _isTmdbType => _contentType == 'movie' || _contentType == 'tv';

  Future<Response<T>> _nullFuture<T>() async =>
      Response<T>(requestOptions: RequestOptions(path: ''), data: null as T?);

  ContentDetails _buildContentDetails(
    Map<String, dynamic>? raw, {
    Map<String, dynamic>? videosData,
    Map<String, dynamic>? creditsData,
    Map<String, dynamic>? recommendationsData,
  }) {
    final base = ContentDetails(
      id: _contentId,
      title: _extractTitle(raw),
      type: _contentType,
      originalTitle: raw?['original_title'] as String? ??
          raw?['original_name'] as String? ??
          raw?['title']?['native'] as String?,
      overview: _cleanHtml(raw?['overview'] as String? ??
          raw?['description'] as String?),
      posterPath: _extractPosterPath(raw),
      backdropPath: _extractBackdropPath(raw),
      rating: _extractRating(raw),
      releaseDate: _extractReleaseDate(raw),
      releaseYear: _extractYear(_extractReleaseDate(raw)),
      runtime: raw?['runtime'] as int? ?? raw?['duration'] as int?,
      genres: _extractGenres(raw),
      status: raw?['status'] as String?,
      originalLanguage: raw?['original_language'] as String? ??
          raw?['countryOfOrigin'] as String?,
      cast: _parseCast(creditsData?['cast']),
      videos: _parseVideos(videosData?['results']),
      videosByCategory: _categorizeVideos(videosData?['results']),
      similar: _parseRecommendations(recommendationsData?['results']),
    );
    return base;
  }

  String _extractTitle(Map<String, dynamic>? raw) {
    if (raw == null) return '';
    final titleField = raw['title'];
    if (titleField is String) return titleField;
    if (titleField is Map<String, dynamic>) {
      return titleField['english'] as String? ??
          titleField['romaji'] as String? ??
          titleField['native'] as String? ??
          '';
    }
    return (raw['name'] as String?) ?? '';
  }

  String? _extractPosterPath(Map<String, dynamic>? raw) {
    if (raw == null) return null;
    return (raw['poster_path'] as String?) ??
        (raw['coverImage'] as Map<String, dynamic>?)?['large'] as String? ??
        (raw['poster_path'] as String?);
  }

  String? _extractBackdropPath(Map<String, dynamic>? raw) {
    if (raw == null) return null;
    return (raw['backdrop_path'] as String?) ??
        raw['banner_image'] as String?;
  }

  double? _extractRating(Map<String, dynamic>? raw) {
    if (raw == null) return null;
    final value = (raw['vote_average'] as num?) ??
        (raw['averageScore'] as num?) ??
        (raw['average_score'] as num?);
    return value?.toDouble();
  }

  String? _extractReleaseDate(Map<String, dynamic>? raw) {
    if (raw == null) return null;
    final dateStr = (raw['release_date'] as String?) ??
        (raw['first_air_date'] as String?);
    if (dateStr != null) return dateStr;

    final startDate = raw['startDate'] as Map<String, dynamic>?;
    if (startDate != null) {
      final year = startDate['year'];
      final month = startDate['month'];
      final day = startDate['day'];
      if (year != null && month != null && day != null) {
        return '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      }
      if (year != null) return year.toString();
    }
    return null;
  }

  int? _extractYear(String? dateStr) {
    if (dateStr == null || dateStr.length < 4) return null;
    return int.tryParse(dateStr.substring(0, 4));
  }

  List<String> _extractGenres(Map<String, dynamic>? raw) {
    final list = raw?['genres'] as List<dynamic>?;
    if (list == null) return [];
    return list.whereType<String>().toList();
  }

  List<CastMember> _parseCast(dynamic data) {
    try {
      final list = data as List<dynamic>? ?? [];
      return list.map((c) {
        final m = c as Map<String, dynamic>;
        return CastMember(
          id: m['id'] as int? ?? 0,
          name: m['name'] as String? ?? '',
          character: m['character'] as String?,
          profilePath: m['profile_path'] as String?,
          order: m['order'] as int?,
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  List<VideoItem> _parseVideos(dynamic data) {
    try {
      final list = (data as List<dynamic>?) ?? [];
      return list
          .map((v) {
            final m = v as Map<String, dynamic>;
            final key = (m['key'] as String?) ??
                (m['videoId'] as String?) ??
                (m['trailer'] as Map<String, dynamic>?)?['id'] as String? ??
                '';
            return VideoItem(
              key: key,
              name: (m['name'] as String?) ?? (m['title'] as String?) ?? '',
              type: (m['type'] as String?) ?? 'Trailer',
              category: _videoCategory(m),
              site: m['site'] as String? ?? 'YouTube',
            );
          })
          .where((v) => v.key.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  String _videoCategory(Map<String, dynamic> video) {
    final type = (video['type'] as String? ?? '').toLowerCase();
    if (type.contains('teaser')) return 'teaser';
    if (type.contains('behind') || type.contains('bloop')) return 'behind-the-scenes';
    if (type.contains('clip')) return 'clip';
    return 'trailer';
  }

  Map<String, List<VideoItem>> _categorizeVideos(dynamic data) {
    final videos = _parseVideos(data);
    final map = <String, List<VideoItem>>{};
    for (final video in videos) {
      map.putIfAbsent(video.category, () => []).add(video);
    }
    return map;
  }

  List<ContentEntity> _parseRecommendations(dynamic data) {
    try {
      final list = data as List<dynamic>? ?? [];
      return list.map((item) {
        final m = item as Map<String, dynamic>;
        return ContentEntity(
          id: m['id']?.toString() ?? '',
          title: (m['title'] as String?) ?? (m['name'] as String?) ?? '',
          type: (m['media_type'] as String?) ??
              (m['type'] as String?) ??
              _contentTypeForRecommendation(m),
          posterPath: m['poster_path'] as String? ??
              (m['coverImage'] as Map<String, dynamic>?)?['large'] as String?,
          rating: (m['vote_average'] as num? ?? m['averageScore'] as num?)
              ?.toDouble(),
          popularity: (m['popularity'] as num?)?.toDouble() ?? 0.0,
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  String _contentTypeForRecommendation(Map<String, dynamic> m) {
    if (_contentType == 'anime') return 'anime';
    if (_contentType == 'manga') return 'manga';
    return 'movie';
  }

  String _cleanHtml(String? html) {
    if (html == null) return '';
    return html.replaceAll(RegExp(r'<[^>]*>'), ' ').trim();
  }
}

final mediaDetailsProvider = StateNotifierProvider.family<
    MediaDetailsNotifier, AsyncValue<MediaDetailsModel>, String>(
  (ref, compositeKey) {
    final parts = compositeKey.split(':');
    final contentId = parts[0];
    final contentType = parts.length > 1 ? parts[1] : 'movie';
    return MediaDetailsNotifier(
      BackendApiService(),
      contentId,
      contentType,
    );
  },
);
