import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  DiscoveryNotifier() : super(const DiscoveryState());

  Future<void> loadHomeData() async {
    state = state.copyWith(isLoading: true);
    try {
      // TODO: Implement actual API calls
      await Future.delayed(const Duration(seconds: 1));
      state = state.copyWith(
        isLoading: false,
        trending: [],
        popular: [],
        topRated: [],
        newReleases: [],
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> search(String query) async {
    if (query.isEmpty) {
      state = state.copyWith(searchResults: [], searchQuery: '');
      return;
    }
    
    state = state.copyWith(isLoading: true, searchQuery: query);
    try {
      // TODO: Implement actual search
      await Future.delayed(const Duration(milliseconds: 500));
      state = state.copyWith(isLoading: false, searchResults: []);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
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
    // TODO: Implement pagination
  }
}

// Provider
final discoveryProvider = StateNotifierProvider<DiscoveryNotifier, DiscoveryState>((ref) {
  return DiscoveryNotifier();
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
