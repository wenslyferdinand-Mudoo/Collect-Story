import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/failures.dart';
import '../../../../data/datasources/remote/backend_api_service.dart';
import '../../../../domain/entities/content_entity.dart';
import '../../../../domain/repositories/content_repository.dart';
import '../../../../features/discovery/presentation/providers/content_details_provider.dart';
import '../../../../presentation/providers/discovery_provider.dart';
import '../models/media_details_model.dart';

/// Production media details provider.
/// It wraps the existing [ContentDetails] data layer and enriches it with the
/// user's local viewing state (history count, in-collection flags, etc.).
class _Optional<T> {
  const _Optional(this.data, {this.failed = false});
  final T? data;
  final bool failed;
}

class _DetailsFailure implements Exception {
  const _DetailsFailure(this.message);
  final String message;
}

String _canonicalDetailsType(String type) => type == 'series' ? 'tv' : type;

class MediaDetailsNotifier
    extends StateNotifier<AsyncValue<MediaDetailsModel>> {
  MediaDetailsNotifier(this._repository, this._api, this._contentId,
      String contentType, this._region,)
      : _contentType = _canonicalDetailsType(contentType),
        super(const AsyncValue.loading()) {
    load();
  }

  final ContentRepository _repository;
  final BackendApiService _api; // Kept for videos/credits not yet in repository
  final String _contentId;
  final String _contentType;
  final String _region;

  int _epoch = 0;

  bool _current(int epoch) => mounted && epoch == _epoch;

  Future<_Optional<Map<String, dynamic>>> _optionalMap(
    Future<Response<Map<String, dynamic>>> Function() fetch,
    bool Function(Map<String, dynamic>) valid,
  ) async {
    try {
      final result = await fetch();
      final body = result.data;
      if (result.statusCode != 200 ||
          body == null ||
          !valid(body) ||
          ((body['content_id'] ?? body['id']) != null &&
              (body['content_id'] ?? body['id']).toString() != _contentId) ||
          (body['content_type'] != null &&
              _canonicalDetailsType(body['content_type'].toString()) !=
                  _contentType)) {
        return const _Optional(null, failed: true);
      }
      return _Optional(body);
    } catch (_) {
      return const _Optional(null, failed: true);
    }
  }

  Future<_Optional<List<ContentEntity>>> _optionalRecommendations() async {
    try {
      final result = await _repository.getRecommendations(
        id: _contentId,
        type: _contentType,
      );
      return result.fold(
        (_) => const _Optional(null, failed: true),
        (items) => _Optional(items),
      );
    } catch (_) {
      return const _Optional(null, failed: true);
    }
  }

  Future<void> load() async {
    if (!mounted) return;
    final epoch = ++_epoch;
    state = const AsyncValue.loading();
    try {
      final notApplicable =
          Future.value(const _Optional<Map<String, dynamic>>(null));
      // The supplements start in parallel but are not prerequisites of the
      // title itself. Their errors are contained even if the base request fails.
      final videos = _isTmdbType
          ? _optionalMap(() => _api.getContentVideos(_contentId, _contentType),
              (body) => body['results'] is List,)
          : notApplicable;
      final credits = _isTmdbType
          ? _optionalMap(() => _api.getContentCredits(_contentId, _contentType),
              (body) => body['cast'] is List,)
          : notApplicable;
      final providers = _isTmdbType
          ? _optionalMap(
              () => _api.getWatchProviders(_contentId, _contentType),
              (body) =>
                  body['results'] is Map<String, dynamic> &&
                  (body['results'][_region] == null ||
                      body['results'][_region] is Map<String, dynamic>),)
          : notApplicable;
      final recommendations = _optionalRecommendations();
      final result = await _repository.getContentDetails(
          id: _contentId, type: _contentType,);
      if (!_current(epoch)) return;
      final details = result.fold(
        (failure) => throw _DetailsFailure(_handleFailure(failure)),
        (value) => value,
      );
      if (details.id != _contentId ||
          details.title.trim().isEmpty ||
          _canonicalDetailsType(details.type) != _contentType) {
        throw const _DetailsFailure('Identité du titre non confirmée.');
      }

      state = AsyncValue.data(MediaDetailsModel(
        content: _buildContentDetailsFromEntity(details),
        supplementsLoading: true,
        watchRegion: _isTmdbType ? _region : null,
      ),);

      final videoResult = await videos;
      final creditResult = await credits;
      final providerResult = await providers;
      final related = await recommendations;
      if (!_current(epoch)) return;
      state = AsyncValue.data(MediaDetailsModel(
        content: _buildContentDetailsFromEntity(
          details,
          videosData: videoResult.data,
          creditsData: creditResult.data,
          providersData: providerResult.data,
          recommendations: related.data ?? const [],
        ),
        supplementsUnavailable: videoResult.failed ||
            creditResult.failed ||
            providerResult.failed ||
            related.failed,
        watchProvidersVerified: _isTmdbType && !providerResult.failed,
        watchRegion: _isTmdbType ? _region : null,
      ),);
    } on DioException catch (e, st) {
      if (_current(epoch)) state = AsyncValue.error(_handleDioError(e), st);
    } on _DetailsFailure catch (failure, st) {
      if (_current(epoch)) state = AsyncValue.error(failure.message, st);
    } catch (_, st) {
      if (_current(epoch)) {
        state =
            AsyncValue.error('Impossible de charger ce titre. Réessayez.', st);
      }
    }
  }

  String _handleFailure(Failure failure) {
    if (failure is NotFoundFailure) return 'Contenu introuvable.';
    if (failure is AuthenticationFailure || failure is UnauthorizedFailure) {
      return 'Accès refusé. Veuillez vous reconnecter.';
    }
    if (failure is RateLimitFailure) {
      return 'Trop de requêtes. Réessayez plus tard.';
    }
    if (failure is NetworkFailure) return 'Connexion indisponible. Réessayez.';
    return 'Impossible de charger ce titre. Réessayez.';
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
      type: _canonicalDetailsType(entity.type),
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
          .where((v) =>
              v.site.toLowerCase() == 'youtube' &&
              RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(v.key),)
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
      final regionData = results[_region] as Map<String, dynamic>?;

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
      final regionData = results[_region] as Map<String, dynamic>?;
      final link = regionData?['link'];
      if (link is! String) return null;
      final uri = Uri.tryParse(link);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.userInfo.isNotEmpty ||
          !{'www.themoviedb.org', 'themoviedb.org'}.contains(uri.host) ||
          (uri.hasPort && uri.port != 443)) {
        return null;
      }
      return uri.toString();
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
