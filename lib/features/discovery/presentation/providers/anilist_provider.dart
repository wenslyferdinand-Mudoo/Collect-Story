/*
 * Collect Story - AniList Riverpod Providers
 * State management for AniList anime/manga data
 */

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/di/injection.dart';
import '../../data/models/anime_model.dart';
import '../../data/models/manga_model.dart';
import '../../domain/repositories/anilist_repository.dart';

// Repository provider
final anilistRepositoryProvider = Provider<AniListRepository>((ref) {
  return getIt<AniListRepository>();
});

// Search anime provider (family for query parameter)
final animeSearchProvider = FutureProvider.family<List<AnimeModel>, String>((ref, query) async {
  if (query.isEmpty) return [];
  
  final repository = ref.watch(anilistRepositoryProvider);
  final result = await repository.searchAnime(query);
  
  return result.fold(
    (failure) => throw failure,
    (animeList) => animeList,
  );
});

// Search manga provider (family for query parameter)
final mangaSearchProvider = FutureProvider.family<List<MangaModel>, String>((ref, query) async {
  if (query.isEmpty) return [];
  
  final repository = ref.watch(anilistRepositoryProvider);
  final result = await repository.searchManga(query);
  
  return result.fold(
    (failure) => throw failure,
    (mangaList) => mangaList,
  );
});

// Trending anime provider
final trendingAnimeProvider = FutureProvider<List<AnimeModel>>((ref) async {
  final repository = ref.watch(anilistRepositoryProvider);
  final result = await repository.getTrendingAnime();
  
  return result.fold(
    (failure) => throw failure,
    (animeList) => animeList,
  );
});

// Popular anime provider
final popularAnimeProvider = FutureProvider<List<AnimeModel>>((ref) async {
  final repository = ref.watch(anilistRepositoryProvider);
  final result = await repository.getPopularAnime();
  
  return result.fold(
    (failure) => throw failure,
    (animeList) => animeList,
  );
});

// Anime details provider (family for anime ID)
final animeDetailsProvider = FutureProvider.family<AnimeModel, int>((ref, animeId) async {
  final repository = ref.watch(anilistRepositoryProvider);
  final result = await repository.getAnimeDetails(animeId);
  
  return result.fold(
    (failure) => throw failure,
    (anime) => anime,
  );
});

// Manga details provider (family for manga ID)
final mangaDetailsProvider = FutureProvider.family<MangaModel, int>((ref, mangaId) async {
  final repository = ref.watch(anilistRepositoryProvider);
  final result = await repository.getMangaDetails(mangaId);
  
  return result.fold(
    (failure) => throw failure,
    (manga) => manga,
  );
});

// Combined search state for unified search UI
class UnifiedSearchState {
  final List<AnimeModel> anime;
  final List<MangaModel> manga;
  final bool isLoading;
  final String? error;

  const UnifiedSearchState({
    this.anime = const [],
    this.manga = const [],
    this.isLoading = false,
    this.error,
  });

  UnifiedSearchState copyWith({
    List<AnimeModel>? anime,
    List<MangaModel>? manga,
    bool? isLoading,
    String? error,
  }) {
    return UnifiedSearchState(
      anime: anime ?? this.anime,
      manga: manga ?? this.manga,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

// Unified search notifier
class UnifiedSearchNotifier extends StateNotifier<UnifiedSearchState> {
  final AniListRepository _repository;

  UnifiedSearchNotifier(this._repository) : super(const UnifiedSearchState());

  Future<void> search(String query) async {
    if (query.isEmpty) {
      state = const UnifiedSearchState();
      return;
    }

    state = state.copyWith(isLoading: true, error: null);

    final result = await _repository.searchAll(query);

    result.fold(
      (failure) {
        state = state.copyWith(
          isLoading: false,
          error: failure.message,
        );
      },
      (results) {
        state = state.copyWith(
          anime: results['anime'] as List<AnimeModel>? ?? [],
          manga: results['manga'] as List<MangaModel>? ?? [],
          isLoading: false,
        );
      },
    );
  }

  void clear() {
    state = const UnifiedSearchState();
  }
}

// Unified search provider
final unifiedSearchProvider = StateNotifierProvider<UnifiedSearchNotifier, UnifiedSearchState>((ref) {
  final repository = ref.watch(anilistRepositoryProvider);
  return UnifiedSearchNotifier(repository);
});
