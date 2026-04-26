import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/remote/backend_api_service.dart';
import '../../data/models/collection_item_model.dart';
import '../../domain/entities/collection_item_entity.dart';

// Collection state
class CollectionState {
  const CollectionState({
    this.items = const [],
    this.favorites = const [],
    this.isLoading = false,
    this.error,
    this.selectedType,
    this.selectedMemoryTag,
    this.searchQuery,
    this.totalCount = 0,
    this.stats = const {},
  });
  final List<CollectionItemEntity> items;
  final List<CollectionItemEntity> favorites;
  final bool isLoading;
  final String? error;
  final String? selectedType;
  final String? selectedMemoryTag;
  final String? searchQuery;
  final int totalCount;
  final Map<String, dynamic> stats;

  CollectionState copyWith({
    List<CollectionItemEntity>? items,
    List<CollectionItemEntity>? favorites,
    bool? isLoading,
    String? error,
    String? selectedType,
    String? selectedMemoryTag,
    String? searchQuery,
    int? totalCount,
    Map<String, dynamic>? stats,
  }) {
    return CollectionState(
      items: items ?? this.items,
      favorites: favorites ?? this.favorites,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      selectedType: selectedType ?? this.selectedType,
      selectedMemoryTag: selectedMemoryTag ?? this.selectedMemoryTag,
      searchQuery: searchQuery ?? this.searchQuery,
      totalCount: totalCount ?? this.totalCount,
      stats: stats ?? this.stats,
    );
  }

  List<CollectionItemEntity> get filteredItems {
    var filtered = items;

    if (selectedType != null) {
      filtered = filtered.where((i) => i.contentType == selectedType).toList();
    }

    if (selectedMemoryTag != null) {
      filtered =
          filtered.where((i) => i.memoryTag == selectedMemoryTag).toList();
    }

    if (searchQuery != null && searchQuery!.isNotEmpty) {
      filtered = filtered
          .where(
            (i) =>
                i.content?.title
                    .toLowerCase()
                    .contains(searchQuery!.toLowerCase()) ??
                false,
          )
          .toList();
    }

    return filtered;
  }

  Map<String, List<CollectionItemEntity>> get groupedByMemoryTag {
    final grouped = <String, List<CollectionItemEntity>>{};
    for (final item in items) {
      final tag = item.memoryTag ?? 'unspecified';
      grouped.putIfAbsent(tag, () => []).add(item);
    }
    return grouped;
  }
}

// Collection notifier
class CollectionNotifier extends StateNotifier<CollectionState> {
  CollectionNotifier(this._api) : super(const CollectionState());

  final BackendApiService _api;

  Future<void> loadCollection() async {
    state = state.copyWith(isLoading: true);
    try {
      final response = await _api.getUserCollections();
      final raw = response.data ?? <dynamic>[];
      final items = raw
          .whereType<Map<String, dynamic>>()
          .map(CollectionItemModel.fromJson)
          .toList();
      state = state.copyWith(
        isLoading: false,
        items: items,
        totalCount: items.length,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> addToCollection(CollectionItemEntity item) async {
    try {
      final body = CollectionItemModel.fromEntity(item).toJson();
      final response = await _api.addToCollection(body);
      final created = CollectionItemModel.fromJson(response.data ?? body);
      final newItems = [...state.items, created];
      state = state.copyWith(items: newItems, totalCount: newItems.length);
    } catch (_) {
      final newItems = [...state.items, item];
      state = state.copyWith(items: newItems, totalCount: newItems.length);
    }
  }

  Future<void> removeFromCollection(String id) async {
    final newItems = state.items.where((i) => i.id != id).toList();
    state = state.copyWith(items: newItems, totalCount: newItems.length);
    try {
      await _api.removeFromCollection(id);
    } catch (_) {
      await loadCollection();
    }
  }

  Future<void> toggleFavorite(String id) async {
    final idx = state.items.indexWhere((i) => i.id == id);
    if (idx == -1) return;
    final updated = state.items[idx].copyWith(
      isFavorite: !state.items[idx].isFavorite,
    );
    final newItems = [...state.items]..[idx] = updated;
    state = state.copyWith(items: newItems);
    try {
      await _api.addToCollection(
        CollectionItemModel.fromEntity(updated).toJson(),
      );
    } catch (_) {
      await loadCollection();
    }
  }

  Future<void> updateItem(CollectionItemEntity item) async {
    final newItems =
        state.items.map((i) => i.id == item.id ? item : i).toList();
    state = state.copyWith(items: newItems);
    try {
      await _api.addToCollection(
        CollectionItemModel.fromEntity(item).toJson(),
      );
    } catch (_) {
      // Keep optimistic update
    }
  }

  void setTypeFilter(String? type) {
    state = state.copyWith(selectedType: type);
  }

  void setMemoryTagFilter(String? tag) {
    state = state.copyWith(selectedMemoryTag: tag);
  }

  void search(String query) {
    state = state.copyWith(searchQuery: query.isEmpty ? null : query);
  }

  Future<void> refreshStats() async {
    final items = state.items;
    final stats = <String, dynamic>{
      'total': items.length,
      'movies': items.where((i) => i.contentType == 'movie').length,
      'series': items.where((i) => i.contentType == 'tv').length,
      'anime': items.where((i) => i.contentType == 'anime').length,
      'withReview': items.where((i) => i.hasReview).length,
      'withMemoryTag': items.where((i) => i.hasMemoryTag).length,
      'favorites': items.where((i) => i.isFavorite).length,
      'totalXp': items.fold<int>(0, (sum, i) => sum + i.xpEarned),
    };
    state = state.copyWith(stats: stats);
  }
}

// Provider
final collectionProvider =
    StateNotifierProvider<CollectionNotifier, CollectionState>((ref) {
  return CollectionNotifier(BackendApiService());
});

// Derived providers
final collectionCountProvider = Provider<int>((ref) {
  return ref.watch(collectionProvider).totalCount;
});

final filteredCollectionProvider = Provider<List<CollectionItemEntity>>((ref) {
  return ref.watch(collectionProvider).filteredItems;
});

final collectionByMemoryTagProvider =
    Provider<Map<String, List<CollectionItemEntity>>>((ref) {
  return ref.watch(collectionProvider).groupedByMemoryTag;
});
