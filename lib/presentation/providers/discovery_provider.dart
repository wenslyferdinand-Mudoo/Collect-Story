import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/remote/backend_api_service.dart';
import '../../data/repositories/content_repository_impl.dart';
import '../../domain/entities/content_entity.dart';
import '../../domain/repositories/content_repository.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';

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
    this.searchType = 'movie',
    this.isSearching = false,
    this.searchError,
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
  final String searchType;
  final bool isSearching;
  final String? searchError;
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
    String? searchType,
    bool? isSearching,
    Object? searchError = _sentinel,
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
      searchType: searchType ?? this.searchType,
      isSearching: isSearching ?? this.isSearching,
      searchError: identical(searchError, _sentinel)
          ? this.searchError
          : searchError as String?,
      currentPage: currentPage ?? this.currentPage,
      hasMorePages: hasMorePages ?? this.hasMorePages,
    );
  }
}

const _sentinel = Object();

class DiscoveryNotifier extends StateNotifier<DiscoveryState> {
  DiscoveryNotifier(this._repository) : super(const DiscoveryState());

  final ContentRepository _repository;
  int _homeEpoch = 0;
  int _searchEpoch = 0;

  // ---------------------------------------------------------------------------
  // Backend content requests
  // ---------------------------------------------------------------------------

  Future<List<ContentEntity>> _fetchTrending() async {
    final result = await _repository.getTrending();
    return result.fold((_) => <ContentEntity>[], (items) => items);
  }

  Future<List<ContentEntity>> _fetchPopular() async {
    final result = await _repository.getPopular();
    return result.fold((_) => <ContentEntity>[], (items) => items);
  }

  Future<List<ContentEntity>> _fetchTopRated() async {
    final result = await _repository.getTopRated();
    return result.fold((_) => <ContentEntity>[], (items) => items);
  }

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  Future<void> loadHomeData() async {
    if (!mounted) return;
    final epoch = ++_homeEpoch;
    state = state.copyWith(isLoading: true, error: null);
    try {
      final results = await Future.wait([
        _fetchTrending(),
        _fetchPopular(),
        _fetchTopRated(),
      ]);
      if (!mounted || epoch != _homeEpoch) return;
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
      if (!mounted || epoch != _homeEpoch) return;
      if (kDebugMode) print('[Discovery] loadHomeData failed');
      state = state.copyWith(
        isLoading: false,
        error: 'Impossible de charger les contenus. Vérifiez votre connexion.',
      );
    }
  }

  Future<void> refresh() => loadHomeData();

  void clearSearch() {
    if (!mounted) return;
    ++_searchEpoch;
    state = state.copyWith(
      searchResults: const [],
      searchQuery: '',
      isSearching: false,
      searchError: null,
    );
  }

  Future<void> search(String query, {String type = 'movie'}) async {
    if (!mounted) return;
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      clearSearch();
      return;
    }
    final canonical = type == 'series' ? 'tv' : type;
    final epoch = ++_searchEpoch;
    state = state.copyWith(
      isSearching: true,
      searchQuery: trimmed,
      searchType: canonical,
      searchResults: const [],
      searchError: null,
    );
    try {
      final result =
          await _repository.searchContent(query: trimmed, type: canonical);
      if (!mounted || epoch != _searchEpoch) return;
      result.fold(
        (_) => state = state.copyWith(
          isSearching: false,
          searchError: 'Recherche indisponible. Réessayez.',
        ),
        (items) => state = state.copyWith(
          isSearching: false,
          searchResults: List.unmodifiable(items),
        ),
      );
    } catch (_) {
      if (!mounted || epoch != _searchEpoch) return;
      state = state.copyWith(
        isSearching: false,
        searchError: 'Recherche indisponible. Réessayez.',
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
  final notifier = DiscoveryNotifier(repository);
  ref.listen(authProvider.select((auth) => auth.user?.id), (_, __) {
    notifier.clearSearch();
  });
  return notifier;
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
