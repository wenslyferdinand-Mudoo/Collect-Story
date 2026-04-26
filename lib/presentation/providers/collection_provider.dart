import 'package:flutter_riverpod/flutter_riverpod.dart';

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
      filtered = filtered.where((i) => i.memoryTag == selectedMemoryTag).toList();
    }
    
    if (searchQuery != null && searchQuery!.isNotEmpty) {
      filtered = filtered.where((i) => 
        i.content?.title.toLowerCase().contains(searchQuery!.toLowerCase()) ?? false,
      ).toList();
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
  CollectionNotifier() : super(const CollectionState());

  Future<void> loadCollection() async {
    state = state.copyWith(isLoading: true);
    try {
      // TODO: Implement actual loading
      await Future.delayed(const Duration(seconds: 1));
      state = state.copyWith(isLoading: false, items: [], totalCount: 0);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> addToCollection(CollectionItemEntity item) async {
    // TODO: Implement actual add
    final newItems = [...state.items, item];
    state = state.copyWith(items: newItems, totalCount: newItems.length);
  }

  Future<void> removeFromCollection(String id) async {
    // TODO: Implement actual remove
    final newItems = state.items.where((i) => i.id != id).toList();
    state = state.copyWith(items: newItems, totalCount: newItems.length);
  }

  Future<void> toggleFavorite(String id) async {
    // TODO: Implement actual toggle
  }

  Future<void> updateItem(CollectionItemEntity item) async {
    // TODO: Implement actual update
    final newItems = state.items.map((i) => i.id == item.id ? item : i).toList();
    state = state.copyWith(items: newItems);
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
    // TODO: Implement stats calculation
  }
}

// Provider
final collectionProvider = StateNotifierProvider<CollectionNotifier, CollectionState>((ref) {
  return CollectionNotifier();
});

// Derived providers
final collectionCountProvider = Provider<int>((ref) {
  return ref.watch(collectionProvider).totalCount;
});

final filteredCollectionProvider = Provider<List<CollectionItemEntity>>((ref) {
  return ref.watch(collectionProvider).filteredItems;
});

final collectionByMemoryTagProvider = Provider<Map<String, List<CollectionItemEntity>>>((ref) {
  return ref.watch(collectionProvider).groupedByMemoryTag;
});
