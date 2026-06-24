import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/remote/backend_api_service.dart';
import '../../data/datasources/remote/tmdb_direct_service.dart';
import '../../domain/entities/content_entity.dart';

/// Discovery state — separate lists for trending, popular and top rated so the
/// home screen can render three distinct rails (instead of repeating the same
/// dataset).
class DiscoveryState {
  const DiscoveryState({
    this.trending = const [],
    this.popular = const [],
    this.topRated = const [],
    this.searchResults = const [],
    this.newReleases = const [],
    this.isLoading = false,
    this.error,
    this.selectedType,
    this.selectedGenre,
    this.searchQuery = '',
    this.currentPage = 1,
    this.hasMorePages = true,
  });
  final List<ContentEntity> trending;
  final List<ContentEntity> popular;
  final List<ContentEntity> topRated;
  final List<ContentEntity> searchResults;
  final List<ContentEntity> newReleases;
  final bool isLoading;
  final String? error;
  final String? selectedType;
  final String? selectedGenre;
  final String searchQuery;
  final int currentPage;
  final bool hasMorePages;

  bool get hasContent =>
      trending.isNotEmpty || popular.isNotEmpty || topRated.isNotEmpty;

  DiscoveryState copyWith({
    List<ContentEntity>? trending,
    List<ContentEntity>? popular,
    List<ContentEntity>? topRated,
    List<ContentEntity>? searchResults,
    List<ContentEntity>? newReleases,
    bool? isLoading,
    Object? error = _sentinel,
    String? selectedType,
    String? selectedGenre,
    String? searchQuery,
    int? currentPage,
    bool? hasMorePages,
  }) {
    return DiscoveryState(
      trending: trending ?? this.trending,
      popular: popular ?? this.popular,
      topRated: topRated ?? this.topRated,
      searchResults: searchResults ?? this.searchResults,
      newReleases: newReleases ?? this.newReleases,
      isLoading: isLoading ?? this.isLoading,
      error: identical(error, _sentinel) ? this.error : error as String?,
      selectedType: selectedType ?? this.selectedType,
      selectedGenre: selectedGenre ?? this.selectedGenre,
      searchQuery: searchQuery ?? this.searchQuery,
      currentPage: currentPage ?? this.currentPage,
      hasMorePages: hasMorePages ?? this.hasMorePages,
    );
  }
}

const _sentinel = Object();

class DiscoveryNotifier extends StateNotifier<DiscoveryState> {
  DiscoveryNotifier(this._api, this._tmdb) : super(const DiscoveryState());

  final BackendApiService _api;
  final TmdbDirectService _tmdb;

  // ---------------------------------------------------------------------------
  // Parsing
  // ---------------------------------------------------------------------------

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

  void _logDioError(String scope, Object error) {
    if (!kDebugMode) return;
    if (error is DioException) {
      final status = error.response?.statusCode;
      final body = error.response?.data;
      debugPrint(
        '[Discovery] $scope DioError status=$status message=${error.message}',
      );
      debugPrint('[Discovery] $scope response=$body');
      return;
    }
    debugPrint('[Discovery] $scope failed: $error');
  }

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

  // ---------------------------------------------------------------------------
  // Backend → TMDB direct fallback
  // ---------------------------------------------------------------------------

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

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  Future<void> loadHomeData() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final results = await Future.wait([
        _fetchTrendingRaw(),
        _fetchPopularRaw(),
        _fetchTopRatedRaw(),
      ]);
      final trending = _parseList(results[0]);
      final popular = _parseList(results[1]);
      final topRated = _parseList(results[2]);

      final allEmpty = trending.isEmpty && popular.isEmpty && topRated.isEmpty;
      state = state.copyWith(
        isLoading: false,
        trending: trending,
        popular: popular,
        topRated: topRated,
        newReleases: trending,
        error: allEmpty
            ? 'Aucun contenu disponible. Vérifiez votre connexion.'
            : null,
      );
    } catch (e) {
      if (kDebugMode) print('[Discovery] loadHomeData fatal: $e');
      state = state.copyWith(
        isLoading: false,
        error: 'Impossible de charger les contenus. Vérifiez votre connexion.',
      );
    }
  }

  Future<void> refresh() => loadHomeData();

  Future<void> search(String query, {String type = 'movie'}) async {
    if (query.isEmpty) {
      state = state.copyWith(searchResults: const [], searchQuery: '');
      return;
    }
    state = state.copyWith(isLoading: true, searchQuery: query, error: null);
    try {
      var raw = const <Map<String, dynamic>>[];
      try {
        final res = await _api.searchContent(query, type, 1);
        raw = ((res.data?['results'] as List<dynamic>?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .toList();
      } catch (e) {
        if (kDebugMode) print('[Discovery] backend search failed: $e');
      }
      if (raw.isEmpty && _tmdb.isAvailable) {
        raw = await _tmdb.search(query);
      }
      state = state.copyWith(
        isLoading: false,
        searchResults: _parseList(raw),
      );
    } catch (e) {
      if (kDebugMode) print('[Discovery] search fatal: $e');
      state = state.copyWith(
        isLoading: false,
        error: 'Recherche indisponible. Vérifiez votre connexion.',
      );
    }
  }

  void setTypeFilter(String? type) {
    state = state.copyWith(selectedType: type);
    loadHomeData();
  }

  void setGenreFilter(String? genre) {
    state = state.copyWith(selectedGenre: genre);
    loadHomeData();
  }
}

// ---------------------------------------------------------------------------
// Providers
// ---------------------------------------------------------------------------

final _backendApiServiceProvider =
    Provider<BackendApiService>((ref) => BackendApiService());

final _tmdbDirectServiceProvider =
    Provider<TmdbDirectService>((ref) => TmdbDirectService());

final discoveryProvider =
    StateNotifierProvider<DiscoveryNotifier, DiscoveryState>((ref) {
  return DiscoveryNotifier(
    ref.read(_backendApiServiceProvider),
    ref.read(_tmdbDirectServiceProvider),
  );
});

final trendingProvider = Provider<List<ContentEntity>>(
  (ref) => ref.watch(discoveryProvider).trending,
);

final popularProvider = Provider<List<ContentEntity>>(
  (ref) => ref.watch(discoveryProvider).popular,
);

final topRatedProvider = Provider<List<ContentEntity>>(
  (ref) => ref.watch(discoveryProvider).topRated,
);

final searchResultsProvider = Provider<List<ContentEntity>>(
  (ref) => ref.watch(discoveryProvider).searchResults,
);
