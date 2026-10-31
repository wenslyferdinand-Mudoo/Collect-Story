import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/datasources/remote/backend_api_service.dart';
import '../../data/models/collection_item_model.dart';
import '../../data/services/gamification_engine.dart';
import '../../domain/entities/collection_item_entity.dart';
import '../../domain/entities/user_entity.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';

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
      final type = selectedType!;
      filtered = filtered.where((i) {
        if (type == 'tv' || type == 'series') {
          return i.contentType == 'tv' || i.contentType == 'series';
        }
        return i.contentType == type;
      }).toList();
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
  CollectionNotifier(
    this._api, {
    GamificationEngine? gamification,
    UserEntity? Function()? userResolver,
  })  : _gamification = gamification ?? GamificationEngine(),
        _userResolver = userResolver,
        super(const CollectionState());

  final BackendApiService _api;
  final GamificationEngine _gamification;
  final UserEntity? Function()? _userResolver;
  static const String _cacheBoxName = 'collection_cache';
  static const String _cacheKey = 'items_v1';
  Timer? _syncTimer;

  Future<void> initialize() async {
    await _hydrateFromCache();
    await loadCollection();
    _startRealtimeSync();
  }

  void _startRealtimeSync() {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      unawaited(loadCollection(silent: true));
    });
  }

  Future<void> _hydrateFromCache() async {
    try {
      final box = await Hive.openBox<dynamic>(_cacheBoxName);
      final raw = box.get(_cacheKey);
      if (raw is! List) return;
      final cached = raw
          .whereType<Map<dynamic, dynamic>>()
          .map(Map<String, dynamic>.from)
          .map(CollectionItemModel.fromJson)
          .toList(growable: false);
      if (cached.isNotEmpty) {
        // Bolt ⚡ Optimization: Compute stats inline in a single state emission
        // to prevent duplicate widget rebuilds across the app.
        state = state.copyWith(
          items: cached,
          totalCount: cached.length,
          stats: _computeStats(cached),
        );
      }
    } catch (_) {
      // Keep silent: cache should never block app startup.
    }
  }

  Future<void> _persistCache(List<CollectionItemEntity> items) async {
    try {
      final box = await Hive.openBox<dynamic>(_cacheBoxName);
      final payload = items
          .map((e) => CollectionItemModel.fromEntity(e).toJson())
          .toList(growable: false);
      await box.put(_cacheKey, payload);
    } catch (_) {
      // Keep silent: runtime behavior should not fail on cache write issues.
    }
  }

  List<Map<String, dynamic>> _extractCollectionList(dynamic raw) {
    if (raw is List) {
      return raw.whereType<Map<String, dynamic>>().map((e) => e).toList();
    }
    if (raw is Map<String, dynamic>) {
      final nested = raw['collections'];
      if (nested is List) {
        return nested
            .whereType<Map<dynamic, dynamic>>()
            .map(Map<String, dynamic>.from)
            .toList();
      }
    }
    return const [];
  }

  List<CollectionItemEntity> _dedupe(List<CollectionItemEntity> items) {
    final byId = <String, CollectionItemEntity>{};
    for (final item in items) {
      final key = item.id.isNotEmpty
          ? item.id
          : '${item.contentType}_${item.contentId}';
      byId[key] = item;
    }
    return byId.values.toList(growable: false)
      ..sort((a, b) {
        final ad = a.addedAt;
        final bd = b.addedAt;
        if (ad == null && bd == null) return 0;
        if (ad == null) return 1;
        if (bd == null) return -1;
        return bd.compareTo(ad);
      });
  }

  Future<void> loadCollection({bool silent = false}) async {
    if (!silent) {
      state = state.copyWith(isLoading: true);
    }
    try {
      final response = await _api.getUserCollections();
      final rawList = _extractCollectionList(response.data);
      final items =
          rawList.map(CollectionItemModel.fromJson).toList(growable: false);
      final deduped = _dedupe(items);
      // Bolt ⚡ Optimization: Update items and compute stats simultaneously in a single pass.
      state = state.copyWith(
        isLoading: false,
        items: deduped,
        totalCount: deduped.length,
        stats: _computeStats(deduped),
      );
      await _persistCache(deduped);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: state.items.isEmpty ? e.toString() : null,
      );
    }
  }

  Future<void> addToCollection(CollectionItemEntity item) async {
    var backendSucceeded = false;
    try {
      final body = CollectionItemModel.fromEntity(item).toJson();
      final response = await _api.addToCollection(body);
      final created = CollectionItemModel.fromJson(response.data ?? body);
      final newItems = _dedupe([...state.items, created]);
      state = state.copyWith(
        items: newItems,
        totalCount: newItems.length,
        stats: _computeStats(newItems),
      );
      await _persistCache(newItems);
      backendSucceeded = true;
    } catch (_) {
      final newItems = _dedupe([...state.items, item]);
      state = state.copyWith(
        items: newItems,
        totalCount: newItems.length,
        stats: _computeStats(newItems),
      );
      await _persistCache(newItems);
    }
    // Gamification: award XP, update counters, evaluate badges. The user
    // entity stays in sync via Firestore live stream in AuthNotifier.
    // The backend collection endpoint already awards base XP, so only award
    // it locally when the backend call failed (offline mode).
    final user = _userResolver?.call();
    if (user != null) {
      await _gamification.onContentAdded(
        user: user,
        contentType: item.contentType,
        hasReview: item.hasReview,
        hasMemoryTag: item.hasMemoryTag,
        awardBaseXp: !backendSucceeded,
      );
    }
  }

  Future<void> removeFromCollection(String id) async {
    final newItems = state.items.where((i) => i.id != id).toList();
    state = state.copyWith(
      items: newItems,
      totalCount: newItems.length,
      stats: _computeStats(newItems),
    );
    await _persistCache(newItems);
    try {
      await _api.removeFromCollection(id);
    } catch (_) {
      await loadCollection();
    }
  }

  Future<void> toggleFavorite(String id) async {
    await _toggleBoolean(
      id,
      (item) => item.copyWith(isFavorite: !item.isFavorite),
    );
  }

  Future<void> toggleWatchlist(String id) async {
    await _toggleBoolean(
      id,
      (item) => item.copyWith(watchlist: !item.watchlist),
    );
  }

  Future<void> _toggleBoolean(
    String id,
    CollectionItemEntity Function(CollectionItemEntity) transform,
  ) async {
    final idx = state.items.indexWhere((i) => i.id == id);
    if (idx == -1) return;
    final updated = transform(state.items[idx]);
    final newItems = [...state.items]..[idx] = updated;
    state = state.copyWith(
      items: newItems,
      stats: _computeStats(newItems),
    );
    await _persistCache(newItems);
    try {
      final response = await _api.updateCollection(
        id,
        CollectionItemModel.fromEntity(updated).toJson(),
      );
      final serverItem = CollectionItemModel.fromJson(
        response.data as Map<String, dynamic>,
      );
      final syncedItems =
          newItems.map((i) => i.id == id ? serverItem : i).toList();
      state = state.copyWith(
        items: syncedItems,
        stats: _computeStats(syncedItems),
      );
      await _persistCache(syncedItems);
    } catch (_) {
      await loadCollection();
    }
  }

  Future<void> updateItem(CollectionItemEntity item) async {
    final newItems =
        state.items.map((i) => i.id == item.id ? item : i).toList();
    state = state.copyWith(
      items: newItems,
      stats: _computeStats(newItems),
    );
    await _persistCache(newItems);
    try {
      final response = await _api.updateCollection(
        item.id,
        CollectionItemModel.fromEntity(item).toJson(),
      );
      final serverItem = CollectionItemModel.fromJson(
        response.data as Map<String, dynamic>,
      );
      final syncedItems =
          newItems.map((i) => i.id == item.id ? serverItem : i).toList();
      state = state.copyWith(
        items: syncedItems,
        stats: _computeStats(syncedItems),
      );
      await _persistCache(syncedItems);
    } catch (_) {
      // Keep optimistic update on failure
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

  /// Bolt ⚡ Optimization: Single-pass O(N) stats computation.
  /// Replaces 7 separate scans (.where().length, .fold()) with a single loop,
  /// avoiding redundant list traversals and WhereIterable allocations.
  static Map<String, dynamic> _computeStats(List<CollectionItemEntity> items) {
    var movies = 0;
    var series = 0;
    var anime = 0;
    var withReview = 0;
    var withMemoryTag = 0;
    var favorites = 0;
    var totalXp = 0;

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final type = item.contentType;
      if (type == 'movie') {
        movies++;
      } else if (type == 'tv') {
        series++;
      } else if (type == 'anime') {
        anime++;
      }
      if (item.hasReview) withReview++;
      if (item.hasMemoryTag) withMemoryTag++;
      if (item.isFavorite) favorites++;
      totalXp += item.xpEarned;
    }

    return <String, dynamic>{
      'total': items.length,
      'movies': movies,
      'series': series,
      'anime': anime,
      'withReview': withReview,
      'withMemoryTag': withMemoryTag,
      'favorites': favorites,
      'totalXp': totalXp,
    };
  }

  /// Exposed for testing & benchmarking.
  Map<String, dynamic> computeStatsForTesting(
    List<CollectionItemEntity> items,
  ) =>
      _computeStats(items);

  Future<void> refreshStats() async {
    final stats = _computeStats(state.items);
    state = state.copyWith(stats: stats);
  }

  Future<void> refresh() => loadCollection();

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }
}

// Provider
final collectionProvider =
    StateNotifierProvider<CollectionNotifier, CollectionState>((ref) {
  return CollectionNotifier(
    BackendApiService(),
    // Resolve the current user lazily so the notifier can read XP / counts
    // at write time without watching authProvider (which would rebuild it).
    userResolver: () => ref.read(authProvider).user,
  );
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
