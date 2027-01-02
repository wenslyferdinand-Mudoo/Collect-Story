import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/tmdb_image.dart';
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

  ContentDetails copyWith({
    List<CastMember>? cast,
    List<ContentEntity>? similar,
    List<VideoItem>? videos,
    Map<String, List<VideoItem>>? videosByCategory,
  }) =>
      ContentDetails(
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
        tagline: tagline,
        cast: cast ?? this.cast,
        similar: similar ?? this.similar,
        videos: videos ?? this.videos,
        videosByCategory: videosByCategory ?? this.videosByCategory,
        watchProviders: watchProviders,
        watchProviderLink: watchProviderLink,
      );

  String get posterUrl => TmdbImage.poster(posterPath, size: 'w500') ?? '';

  String get backdropUrl => TmdbImage.backdrop(backdropPath) ?? '';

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

  String get profileUrl => TmdbImage.poster(profilePath, size: 'w185') ?? '';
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

  String get logoUrl => TmdbImage.original(logoPath) ?? '';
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

  String get youtubeUrl =>
      Uri.https('www.youtube.com', '/watch', {'v': key}).toString();

  /// Returns best available thumbnail: maxres/high from YouTube API v3,
  /// falling back to standard YouTube thumbnail URL.
  String get thumbnailUrl {
    final candidate = Uri.tryParse(thumbnailHighUrl ?? '');
    if (candidate != null &&
        candidate.scheme == 'https' &&
        candidate.userInfo.isEmpty &&
        (!candidate.hasPort || candidate.port == 443) &&
        (candidate.host == 'img.youtube.com' ||
            candidate.host.endsWith('.ytimg.com')) &&
        (candidate.path.startsWith('/vi/$key/') ||
            candidate.path.startsWith('/vi_webp/$key/'))) {
      return candidate.toString();
    }
    return 'https://img.youtube.com/vi/$key/hqdefault.jpg';
  }
}

class ContentDetailsState {
  const ContentDetailsState({
    this.details,
    this.isLoading = false,
    this.error,
    this.videoCategories = const {},
  });

  final ContentDetails? details;
  final Map<String, AsyncValue<List<VideoItem>>> videoCategories;
  final bool isLoading;
  final String? error;

  ContentDetailsState copyWith({
    ContentDetails? details,
    bool? isLoading,
    String? error,
    Map<String, AsyncValue<List<VideoItem>>>? videoCategories,
  }) {
    return ContentDetailsState(
      details: details ?? this.details,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      videoCategories: videoCategories ?? this.videoCategories,
    );
  }
}

class ContentDetailsNotifier extends StateNotifier<ContentDetailsState> {
  ContentDetailsNotifier(this._repository, this._api)
      : super(const ContentDetailsState(isLoading: true));

  final ContentRepository _repository;
  final BackendApiService _api;

  int _epoch = 0;
  static const videoCategories = {'trailer', 'interview', 'making-of', 'fan'};
  static String _canonicalType(String type) => type == 'series' ? 'tv' : type;
  bool _current(int epoch) => mounted && _epoch == epoch;

  Future<void> loadDetails(String id, String type) async {
    if (!mounted) return;
    final epoch = ++_epoch;
    final kind = _canonicalType(type);
    state = const ContentDetailsState(isLoading: true);
    try {
      final result = await _repository.getContentDetails(id: id, type: kind);
      if (!_current(epoch)) return;
      final entity = result.fold<ContentEntity?>((_) => null, (value) => value);
      if (entity == null ||
          entity.id != id ||
          _canonicalType(entity.type) != kind ||
          entity.title.trim().isEmpty) {
        throw StateError('Titre non confirmé.');
      }
      final details = ContentDetails(
        id: id,
        title: entity.title,
        type: kind,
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
      );
      state = ContentDetailsState(details: details);
      if (kind == 'movie' || kind == 'tv') {
        unawaited(_loadCredits(epoch, id, kind));
        unawaited(_loadSimilar(epoch, id, kind));
      }
      // Video searches use significant provider quota. Perform them only after
      // an explicit action on a category, never all four on page entry.
    } catch (_) {
      if (!_current(epoch)) return;
      state = const ContentDetailsState(
        error: 'Impossible de charger les détails. Vérifiez votre connexion.',
      );
    }
  }

  Future<void> _loadCredits(int epoch, String id, String type) async {
    try {
      final response = await _api.getContentCredits(id, type);
      if (!_current(epoch) || response.statusCode != 200) return;
      final details = state.details;
      if (details != null) {
        state = state.copyWith(
            details:
                details.copyWith(cast: _parseCast(response.data?['cast'])),);
      }
    } catch (_) {
      // Optional content must not hide a confirmed title.
    }
  }

  Future<void> _loadSimilar(int epoch, String id, String type) async {
    try {
      final response = await _repository.getSimilar(id: id, type: type);
      if (!_current(epoch)) return;
      final details = state.details;
      final items =
          response.fold<List<ContentEntity>>((_) => [], (value) => value);
      if (details != null) {
        state = state.copyWith(details: details.copyWith(similar: items));
      }
    } catch (_) {
      // Optional content must not hide a confirmed title.
    }
  }

  Future<void> loadVideoCategory(String category) async {
    if (!mounted || !videoCategories.contains(category)) return;
    final details = state.details;
    if (details == null || !{'movie', 'tv', 'anime'}.contains(details.type)) {
      return;
    }
    final prior = state.videoCategories[category];
    if (prior?.isLoading == true || prior?.hasValue == true) return;
    final epoch = _epoch;
    state = state.copyWith(videoCategories: {
      ...state.videoCategories,
      category: const AsyncLoading(),
    },);
    try {
      final response = await _api.getYouTubeByCategory(details.title, category);
      if (!_current(epoch)) return;
      if (response.statusCode != 200 || response.data?['results'] is! List) {
        throw StateError('Vidéos non confirmées.');
      }
      final videos =
          _parseVideos(response.data!['results'], category: category);
      final current = state.details!;
      state = state.copyWith(
        details: current.copyWith(
          videos: category == 'trailer' ? videos : null,
          videosByCategory: {...current.videosByCategory, category: videos},
        ),
        videoCategories: {
          ...state.videoCategories,
          category: AsyncData(videos),
        },
      );
    } catch (_) {
      if (!_current(epoch)) return;
      state = state.copyWith(videoCategories: {
        ...state.videoCategories,
        category: AsyncError(StateError('Vidéos temporairement indisponibles.'),
            StackTrace.current,),
      },);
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

  List<VideoItem> _parseVideos(dynamic data, {required String category}) {
    final result = <VideoItem>[];
    final seen = <String>{};
    final validId = RegExp(r'^[A-Za-z0-9_-]{11}$');
    for (final raw in data as List) {
      if (raw is! Map) throw StateError('Vidéos non confirmées.');
      final videoId = raw['videoId'] ?? raw['key'];
      final title = raw['title'] ?? raw['name'];
      if (videoId is! String ||
          !validId.hasMatch(videoId) ||
          title is! String ||
          title.trim().isEmpty) {
        throw StateError('Vidéos non confirmées.');
      }
      if (!seen.add(videoId)) continue;
      final thumbnails = raw['thumbnails'];
      String? string(Object? value) => value is String ? value : null;
      result.add(VideoItem(
        key: videoId,
        name: title,
        type: string(raw['type']) ?? 'Trailer',
        category: category,
        channelTitle: string(raw['channelTitle']),
        publishedAt: string(raw['publishedAt']),
        duration: string(raw['duration']),
        viewCount: string(raw['viewCount']),
        thumbnailHighUrl: thumbnails is Map
            ? string(thumbnails['maxres']) ?? string(thumbnails['high'])
            : null,
      ),);
    }
    return result;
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
