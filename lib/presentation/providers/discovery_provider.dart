import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/remote/backend_api_service.dart';
import '../../data/datasources/remote/tmdb_direct_service.dart';
import '../../data/repositories/content_repository_impl.dart';
import '../../domain/entities/content_entity.dart';
import '../../domain/repositories/content_repository.dart';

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
  DiscoveryNotifier(this._repository, this._tmdb)
      : super(const DiscoveryState());

  final ContentRepository _repository;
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

  Future<List<ContentEntity>> _fetchTrending() async {
    final result = await _repository.getTrending();
    return result.fold(
      (l) async {
        if (_tmdb.isAvailable) {
          try {
            final raw = await _tmdb.getTrending(window: 'week');
            return _parseList(raw);
          } catch (_) {
            return <ContentEntity>[];
          }
        }
        return <ContentEntity>[];
      },
      (r) => r,
    );
  }

  Future<List<ContentEntity>> _fetchPopular() async {
    final result = await _repository.getPopular();
    return result.fold(
      (l) async {
        if (_tmdb.isAvailable) {
          try {
            final raw = await _tmdb.getPopularMovies();
            return _parseList(raw);
          } catch (_) {
            return <ContentEntity>[];
          }
        }
        return <ContentEntity>[];
      },
      (r) => r,
    );
  }

  Future<List<ContentEntity>> _fetchTopRated() async {
    final result = await _repository.getTopRated();
    return result.fold(
      (l) async {
        if (_tmdb.isAvailable) {
          try {
            final raw = await _tmdb.getTopRatedMovies();
            return _parseList(raw);
          } catch (_) {
            return <ContentEntity>[];
          }
        }
        return <ContentEntity>[];
      },
      (r) => r,
    );
  }

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  Future<void> loadHomeData() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final results = await Future.wait([
        _fetchTrending(),
        _fetchPopular(),
        _fetchTopRated(),
      ]);
      final trending = results[0];
      final popular = results[1];
      final topRated = results[2];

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
      final result = await _repository.searchContent(query: query, type: type);
      final list = await result.fold(
        (l) async {
          if (_tmdb.isAvailable) {
            try {
              final raw = await _tmdb.search(query);
              return _parseList(raw);
            } catch (_) {
              return <ContentEntity>[];
            }
          }
          return <ContentEntity>[];
        },
        (r) async => r,
      );

      state = state.copyWith(
        isLoading: false,
        searchResults: list,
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

final backendApiServiceProvider =
    Provider<BackendApiService>((ref) => BackendApiService());

final _tmdbDirectServiceProvider =
    Provider<TmdbDirectService>((ref) => TmdbDirectService());

final contentRepositoryProvider = Provider<ContentRepository>((ref) {
  final api = ref.read(backendApiServiceProvider);
  return ContentRepositoryImpl(api);
});

final userRegionProvider = Provider<String>((ref) {
  // In a real app, this could come from SharedPreferences or PlatformDispatcher.
  // Defaulting to 'FR' but prepared for localization.
  return 'FR';
});

final discoveryProvider =
    StateNotifierProvider<DiscoveryNotifier, DiscoveryState>((ref) {
  final repository = ref.read(contentRepositoryProvider);
  return DiscoveryNotifier(
    repository,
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
