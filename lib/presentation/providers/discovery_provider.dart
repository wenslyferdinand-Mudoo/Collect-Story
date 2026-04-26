import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/remote/backend_api_service.dart';
import '../../domain/entities/content_entity.dart';

// Discovery state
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

  DiscoveryState copyWith({
    List<ContentEntity>? trending,
    List<ContentEntity>? popular,
    List<ContentEntity>? topRated,
    List<ContentEntity>? searchResults,
    List<ContentEntity>? newReleases,
    bool? isLoading,
    String? error,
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
      error: error,
      selectedType: selectedType ?? this.selectedType,
      selectedGenre: selectedGenre ?? this.selectedGenre,
      searchQuery: searchQuery ?? this.searchQuery,
      currentPage: currentPage ?? this.currentPage,
      hasMorePages: hasMorePages ?? this.hasMorePages,
    );
  }
}

// Discovery notifier
class DiscoveryNotifier extends StateNotifier<DiscoveryState> {
  DiscoveryNotifier(this._api) : super(const DiscoveryState());

  final BackendApiService _api;

  List<ContentEntity> _parseContentList(dynamic data) {
    try {
      final list = data as List<dynamic>? ?? [];
      return list
          .map((item) => _parseContent(item as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return [];
    }
  }

  ContentEntity _parseContent(Map<String, dynamic> map) {
    return ContentEntity(
      id: map['id']?.toString() ?? '',
      title: (map['title'] as String?) ?? (map['name'] as String?) ?? '',
      originalTitle: map['original_title'] as String?,
      overview: map['overview'] as String?,
      posterPath: map['poster_path'] as String?,
      backdropPath: map['backdrop_path'] as String?,
      type:
          (map['media_type'] as String?) ?? (map['type'] as String?) ?? 'movie',
      rating: (map['vote_average'] as num?)?.toDouble(),
      releaseYear: map['release_year'] as int?,
      releaseDate: (map['release_date'] as String?) ??
          (map['first_air_date'] as String?),
      popularity: (map['popularity'] as num?)?.toDouble() ?? 0.0,
      voteCount: map['vote_count'] as int?,
    );
  }

  Future<void> loadHomeData() async {
    state = state.copyWith(isLoading: true);
    try {
      final response = await _api.getTrendingContent();
      final data = response.data;
      final results = data?['results'];
      final trending = _parseContentList(results);
      state = state.copyWith(
        isLoading: false,
        trending: trending,
        popular: trending,
        newReleases: trending,
      );
    } catch (e) {
      if (kDebugMode) print('DiscoveryNotifier.loadHomeData error: $e');
      state = state.copyWith(
        isLoading: false,
        error: 'Impossible de charger les contenus. Vérifiez votre connexion.',
      );
    }
  }

  Future<void> search(String query, {String type = 'movie'}) async {
    if (query.isEmpty) {
      state = state.copyWith(searchResults: [], searchQuery: '');
      return;
    }
    state = state.copyWith(isLoading: true, searchQuery: query);
    try {
      final response = await _api.searchContent(query, type, 1);
      final data = response.data;
      final results = data?['results'];
      final items = _parseContentList(results);
      state = state.copyWith(isLoading: false, searchResults: items);
    } catch (e) {
      if (kDebugMode) print('DiscoveryNotifier.search error: $e');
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

  Future<void> loadMore() async {
    if (!state.hasMorePages || state.isLoading) return;
  }
}

// Providers
final _backendApiServiceProvider = Provider<BackendApiService>((ref) {
  return BackendApiService();
});

final discoveryProvider =
    StateNotifierProvider<DiscoveryNotifier, DiscoveryState>((ref) {
  return DiscoveryNotifier(ref.read(_backendApiServiceProvider));
});

// Derived providers
final trendingProvider = Provider<List<ContentEntity>>((ref) {
  return ref.watch(discoveryProvider).trending;
});

final popularProvider = Provider<List<ContentEntity>>((ref) {
  return ref.watch(discoveryProvider).popular;
});

final searchResultsProvider = Provider<List<ContentEntity>>((ref) {
  return ref.watch(discoveryProvider).searchResults;
});
