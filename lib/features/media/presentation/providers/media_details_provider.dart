import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/datasources/remote/backend_api_service.dart';
import '../../../../data/repositories/content_repository_impl.dart';
import '../../../../domain/entities/content_entity.dart';
import '../../../../domain/repositories/content_repository.dart';
import '../../../../features/discovery/presentation/providers/content_details_provider.dart';
import '../../../../presentation/providers/discovery_provider.dart';
import '../models/media_details_model.dart';

/// Production media details provider.
/// It wraps the existing [ContentDetails] data layer and enriches it with the
/// user's local viewing state (history count, in-collection flags, etc.).
class MediaDetailsNotifier extends StateNotifier<AsyncValue<MediaDetailsModel>> {
  MediaDetailsNotifier(this._repository, this._api, this._contentId,
      this._contentType, this._region)
      : super(const AsyncValue.loading()) {
    load();
  }

  final ContentRepository _repository;
  final BackendApiService _api; // Kept for videos/credits not yet in repository
  final String _contentId;
  final String _contentType;
  final String _region;

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final detailsFuture =
          _repository.getContentDetails(id: _contentId, type: _contentType);
      final videosFuture = _isTmdbType
          ? _api.getContentVideos(_contentId, _contentType)
          : _nullFuture<Map<String, dynamic>>();
      final creditsFuture = _isTmdbType
          ? _api.getContentCredits(_contentId, _contentType)
          : _nullFuture<Map<String, dynamic>>();
      final providersFuture = _isTmdbType
          ? _api.getWatchProviders(_contentId, _contentType)
          : _nullFuture<Map<String, dynamic>>();
      final recommendationsFuture = _repository.getRecommendations(
        id: _contentId,
        type: _contentType,
      );

      final results = await Future.wait([
        detailsFuture,
        videosFuture,
        creditsFuture,
        providersFuture,
        recommendationsFuture,
      ]);

      final detailsResult = results[0] as Either<dynamic, ContentEntity>;
      final videosResponse = results[1] as Response<Map<String, dynamic>>;
      final creditsResponse = results[2] as Response<Map<String, dynamic>>;
      final providersResponse = results[3] as Response<Map<String, dynamic>>;
      final recommendationsResult =
          results[4] as Either<dynamic, List<ContentEntity>>;

      final details = detailsResult.fold(
        (l) => throw Exception(l.toString()),
        (r) => r,
      );

      final recommendations = recommendationsResult.fold(
        (l) => <ContentEntity>[],
        (r) => r,
      );

      final contentDetails = _buildContentDetailsFromEntity(
        details,
        videosData: videosResponse.data,
        creditsData: creditsResponse.data,
        providersData: providersResponse.data,
        recommendations: recommendations,
      );

      state = AsyncValue.data(
        MediaDetailsModel(
          content: contentDetails,
          viewingHistoryCount: 0, // Hydrated by viewingHistoryProvider.
        ),
      );
    } on DioException catch (e, st) {
      final message = _handleDioError(e);
      state = AsyncValue.error(message, st);
    } catch (e, st) {
      if (kDebugMode) print('[MediaDetails] load failed: $e');
      state = AsyncValue.error('Une erreur inattendue est survenue.', st);
    }
  }

  String _handleDioError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Le délai de connexion a expiré. Vérifiez votre connexion.';
      case DioExceptionType.connectionError:
        return 'Impossible de contacter le serveur. Vérifiez votre connexion internet.';
      case DioExceptionType.badResponse:
        final status = e.response?.statusCode;
        switch (status) {
          case 401:
          case 403:
            return 'Accès refusé. Veuillez vous reconnecter.';
          case 404:
            return 'Contenu introuvable.';
          case 429:
            return 'Trop de requêtes. Veuillez patienter un instant.';
          case 500:
          case 502:
          case 503:
            return 'Serveur indisponible. Réessayez plus tard.';
          default:
            return 'Erreur serveur ($status).';
        }
      default:
        return 'Erreur de connexion. Veuillez réessayer.';
    }
  }

  ContentDetails _buildContentDetailsFromEntity(
    ContentEntity entity, {
    Map<String, dynamic>? videosData,
    Map<String, dynamic>? creditsData,
    Map<String, dynamic>? providersData,
    List<ContentEntity> recommendations = const [],
  }) {
    final providers = _parseWatchProviders(providersData?['results']);
    return ContentDetails(
      id: entity.id,
      title: entity.title,
      type: entity.type,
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
      cast: _parseCast(creditsData?['cast']),
      videos: _parseVideos(videosData?['results']),
      videosByCategory: _categorizeVideos(videosData?['results']),
      similar: recommendations,
      watchProviders: providers,
      watchProviderLink: _parseWatchProviderLink(providersData?['results']),
    );
  }

  bool get _isTmdbType => _contentType == 'movie' || _contentType == 'tv';

  Future<Response<T>> _nullFuture<T>() async =>
      Response<T>(requestOptions: RequestOptions(path: ''), data: null as T?);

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
    if (type.contains('behind') || type.contains('bloop')) {
      return 'behind-the-scenes';
    }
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

  Map<String, List<WatchProvider>> _parseWatchProviders(dynamic data) {
    try {
      final results = data as Map<String, dynamic>? ?? {};
      final regionData = results[_region] as Map<String, dynamic>? ??
          results.values.firstWhere((v) => v is Map<String, dynamic>,
              orElse: () => null) as Map<String, dynamic>?;

      if (regionData == null) return {};

      final map = <String, List<WatchProvider>>{};
      const categories = ['flatrate', 'rent', 'buy'];

      for (final cat in categories) {
        final list = regionData[cat] as List? ?? [];
        map[cat] = list.map((item) {
          final m = item as Map<String, dynamic>;
          return WatchProvider(
            id: m['provider_id'] as int? ?? 0,
            name: m['provider_name'] as String? ?? '',
            logoPath: m['logo_path'] as String?,
            displayPriority: m['display_priority'] as int?,
          );
        }).toList();
      }
      return map;
    } catch (_) {
      return {};
    }
  }

  String? _parseWatchProviderLink(dynamic data) {
    try {
      final results = data as Map<String, dynamic>? ?? {};
      final regionData = results[_region] as Map<String, dynamic>? ??
          results.values.firstWhere((v) => v is Map<String, dynamic>,
              orElse: () => null) as Map<String, dynamic>?;
      return regionData?['link'] as String?;
    } catch (_) {
      return null;
    }
  }
}

final mediaDetailsProvider = StateNotifierProvider.autoDispose
    .family<MediaDetailsNotifier, AsyncValue<MediaDetailsModel>, String>(
  (ref, compositeKey) {
    final parts = compositeKey.split(':');
    final contentId = parts[0];
    final contentType = parts.length > 1 ? parts[1] : 'movie';

    final repository = ref.watch(contentRepositoryProvider);
    final api = ref.watch(backendApiServiceProvider);
    final region = ref.watch(userRegionProvider);

    return MediaDetailsNotifier(
      repository,
      api,
      contentId,
      contentType,
      region,
    );
  },
);
