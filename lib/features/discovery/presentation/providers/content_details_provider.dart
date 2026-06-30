import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/datasources/remote/backend_api_service.dart';
import '../../../../domain/entities/content_entity.dart';
import '../../../../domain/repositories/content_repository.dart';
import '../../../../presentation/providers/discovery_provider.dart';

class ContentDetails {
  const ContentDetails({
    required this.id,
    required this.title,
    required this.type,
    this.originalTitle,
    this.overview,
    this.posterPath,
    this.backdropPath,
    this.rating,
    this.releaseDate,
    this.releaseYear,
    this.runtime,
    this.genres = const [],
    this.status,
    this.originalLanguage,
    this.tagline,
    this.cast = const [],
    this.videos = const [],
    this.videosByCategory = const {},
    this.similar = const [],
    this.watchProviders = const {},
    this.watchProviderLink,
  });

  final String id;
  final String title;
  final String type;
  final String? originalTitle;
  final String? overview;
  final String? posterPath;
  final String? backdropPath;
  final double? rating;
  final String? releaseDate;
  final int? releaseYear;
  final int? runtime;
  final List<String> genres;
  final String? status;
  final String? originalLanguage;
  final String? tagline;
  final List<CastMember> cast;
  final List<VideoItem> videos;
  final Map<String, List<VideoItem>> videosByCategory;
  final List<ContentEntity> similar;
  final Map<String, List<WatchProvider>> watchProviders;
  final String? watchProviderLink;

  String get posterUrl =>
      posterPath != null ? 'https://image.tmdb.org/t/p/w500$posterPath' : '';

  String get backdropUrl => backdropPath != null
      ? 'https://image.tmdb.org/t/p/w780$backdropPath'
      : '';

  VideoItem? get trailer {
    final fromCategory = videosByCategory['trailer'] ?? [];
    if (fromCategory.isNotEmpty) return fromCategory.first;
    final trailers = videos.where((v) => v.type == 'Trailer').toList();
    return trailers.isNotEmpty
        ? trailers.first
        : videos.isNotEmpty
            ? videos.first
            : null;
  }

  bool get hasVideos =>
      videosByCategory.values.any((list) => list.isNotEmpty) ||
      videos.isNotEmpty;

  ContentEntity toContentEntity() => ContentEntity(
        id: id,
        title: title,
        type: type,
        originalTitle: originalTitle,
        overview: overview,
        posterPath: posterPath,
        backdropPath: backdropPath,
        rating: rating,
        releaseDate: releaseDate,
        releaseYear: releaseYear,
        runtime: runtime,
        genres: genres,
        status: status,
        originalLanguage: originalLanguage,
      );
}

class CastMember {
  const CastMember({
    required this.id,
    required this.name,
    this.character,
    this.profilePath,
    this.order,
  });

  final int id;
  final String name;
  final String? character;
  final String? profilePath;
  final int? order;

  String get profileUrl =>
      profilePath != null ? 'https://image.tmdb.org/t/p/w185$profilePath' : '';
}

class WatchProvider {
  const WatchProvider({
    required this.id,
    required this.name,
    this.logoPath,
    this.displayPriority,
  });

  final int id;
  final String name;
  final String? logoPath;
  final int? displayPriority;

  String get logoUrl =>
      logoPath != null ? 'https://image.tmdb.org/t/p/original$logoPath' : '';
}

class VideoItem {
  const VideoItem({
    required this.key,
    required this.name,
    required this.type,
    this.site = 'YouTube',
    this.category = 'trailer',
    this.channelTitle,
    this.publishedAt,
    this.duration,
    this.viewCount,
    this.thumbnailHighUrl,
  });

  final String key;
  final String name;
  final String type;
  final String site;
  final String category;
  final String? channelTitle;
  final String? publishedAt;
  final String? duration;
  final String? viewCount;
  final String? thumbnailHighUrl;

  String get youtubeUrl => 'https://www.youtube.com/watch?v=$key';

  /// Returns best available thumbnail: maxres/high from YouTube API v3,
  /// falling back to standard YouTube thumbnail URL.
  String get thumbnailUrl => thumbnailHighUrl?.isNotEmpty ?? false
      ? thumbnailHighUrl!
      : 'https://img.youtube.com/vi/$key/hqdefault.jpg';
}

class ContentDetailsState {
  const ContentDetailsState({
    this.details,
    this.isLoading = false,
    this.error,
  });

  final ContentDetails? details;
  final bool isLoading;
  final String? error;

  ContentDetailsState copyWith({
    ContentDetails? details,
    bool? isLoading,
    String? error,
  }) {
    return ContentDetailsState(
      details: details ?? this.details,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

class ContentDetailsNotifier extends StateNotifier<ContentDetailsState> {
  ContentDetailsNotifier(this._repository, this._api)
      : super(const ContentDetailsState(isLoading: true));

  final ContentRepository _repository;
  final BackendApiService _api;

  Future<void> loadDetails(String id, String type) async {
    state = const ContentDetailsState(isLoading: true);
    try {
      final detailsFuture = _repository.getContentDetails(id: id, type: type);
      final creditsFuture = (type == 'movie' || type == 'tv')
          ? _api.getContentCredits(id, type)
          : null;
      final similarFuture = (type == 'movie' || type == 'tv')
          ? _repository.getSimilar(id: id, type: type)
          : null;

      final results = await Future.wait([
        detailsFuture,
        if (creditsFuture != null) creditsFuture,
        if (similarFuture != null) similarFuture,
      ]);

      final detailsResult = results[0] as Either<dynamic, ContentEntity>;
      final creditsRaw = results.length > 1 && creditsFuture != null
          ? (results[1] as Response).data
          : null;
      final similarResult = results.length > 2
          ? results[2] as Either<dynamic, List<ContentEntity>>
          : null;

      final entity = detailsResult.fold(
        (l) => throw Exception(l.toString()),
        (r) => r,
      );
      final similar =
          similarResult?.fold((l) => <ContentEntity>[], (r) => r) ?? [];

      // Fetch all 4 YouTube video categories in parallel (API key stays server-side)
      var videos = <VideoItem>[];
      var videosByCategory = <String, List<VideoItem>>{};
      if (entity.title.isNotEmpty &&
          (type == 'movie' || type == 'tv' || type == 'anime')) {
        try {
          const categories = ['trailer', 'interview', 'making-of', 'fan'];
          final catResults = await Future.wait(
            categories.map((cat) async {
              try {
                final r = await _api.getYouTubeByCategory(entity.title, cat);
                return MapEntry(
                  cat,
                  _parseVideos(
                    (r.data?['results'] as List?)
                        ?.cast<Map<String, dynamic>>()
                        .toList(),
                    category: cat,
                  ),
                );
              } catch (_) {
                return MapEntry(cat, <VideoItem>[]);
              }
            }),
          );
          videosByCategory = Map.fromEntries(catResults);
          videos = videosByCategory['trailer'] ?? [];
        } catch (_) {
          // YouTube fetch failed — non-blocking
        }
      }

      state = ContentDetailsState(
        details: ContentDetails(
          id: id,
          title: entity.title,
          type: type,
          originalTitle: entity.originalTitle,
          overview: entity.overview,
          posterPath: entity.posterPath,
          backdropPath: entity.backdropPath,
          rating: entity.rating,
          releaseDate: entity.releaseDate,
          releaseYear: entity.releaseYear,
          runtime: entity.runtime,
          genres: entity.genres,
          status: entity.status,
          originalLanguage: entity.originalLanguage,
          cast: _parseCast(creditsRaw?['cast']),
          videos: videos,
          videosByCategory: videosByCategory,
          similar: similar,
        ),
      );
    } catch (e) {
      if (kDebugMode) print('ContentDetailsNotifier error: $e');
      state = const ContentDetailsState(
        error: 'Impossible de charger les détails. Vérifiez votre connexion.',
      );
    }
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

  List<VideoItem> _parseVideos(dynamic data, {String category = 'trailer'}) {
    try {
      final list = (data as List<dynamic>?) ?? [];
      return list
          .map((v) {
            final m = v as Map<String, dynamic>;
            // Handle both YouTube API v3 response (videoId field) and TMDb (key field)
            final videoId =
                (m['videoId'] as String?) ?? (m['key'] as String?) ?? '';
            final thumbnails = m['thumbnails'] as Map<String, dynamic>?;
            final highThumb = thumbnails?['high'] as String?;
            final maxresThumb = thumbnails?['maxres'] as String?;
            return VideoItem(
              key: videoId,
              name: (m['title'] as String?) ?? (m['name'] as String?) ?? '',
              type: (m['type'] as String?) ?? 'Trailer',
              category: (m['category'] as String?) ?? category,
              channelTitle: m['channelTitle'] as String?,
              publishedAt: m['publishedAt'] as String?,
              duration: m['duration'] as String?,
              viewCount: m['viewCount'] as String?,
              thumbnailHighUrl: maxresThumb ?? highThumb,
            );
          })
          .where((v) => v.key.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }
}

final contentDetailsProvider = StateNotifierProvider.autoDispose
    .family<ContentDetailsNotifier, ContentDetailsState, String>(
  (ref, compositeKey) {
    final api = ref.watch(backendApiServiceProvider);
    final repository = ref.watch(contentRepositoryProvider);
    return ContentDetailsNotifier(repository, api);
  },
);

extension ContentDetailsProviderX on WidgetRef {
  ContentDetailsNotifier detailsNotifier(String id, String type) {
    return read(contentDetailsProvider('$id:$type').notifier);
  }

  ContentDetailsState watchDetails(String id, String type) {
    return watch(contentDetailsProvider('$id:$type'));
  }
}
