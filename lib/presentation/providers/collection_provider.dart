import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/models/collection_item_model.dart';
import '../../data/repositories/collection_repository_impl.dart';
import '../../data/services/gamification_engine.dart';
import '../../domain/entities/collection_item_entity.dart';
import '../../domain/entities/user_entity.dart';
import '../../domain/repositories/collection_repository.dart';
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
//
// Sync strategy (replaces the old 25s `Timer.periodic` poll, which hammered
// the backend/Firestore regardless of whether the app was even visible):
//   1. Fetch once on [initialize].
//   2. Re-fetch whenever the app comes back to the foreground
//      ([AppLifecycleState.resumed]) via [WidgetsBindingObserver] — this is
//      the moment stale data is most likely (another device may have
//      mutated the collection while this app was backgrounded).
//   3. A long-interval fallback timer (5 min) still runs while the app stays
//      in the foreground for extended periods, as a safety net.
class CollectionNotifier extends StateNotifier<CollectionState>
    with WidgetsBindingObserver {
  CollectionNotifier(
    this._repository, {
    GamificationEngine? gamification,
    UserEntity? Function()? userResolver,
  })  : _gamification = gamification ?? GamificationEngine(),
        _userResolver = userResolver,
        super(const CollectionState()) {
    WidgetsBinding.instance.addObserver(this);
  }

  final CollectionRepository _repository;
  final GamificationEngine _gamification;
  final UserEntity? Function()? _userResolver;
  static const String _cacheBoxName = 'collection_cache';
  static const String _cacheKey = 'items_v1';
  static const Duration _fallbackSyncInterval = Duration(minutes: 5);
  Timer? _syncTimer;

  Future<void> initialize() async {
    await _hydrateFromCache();
    await loadCollection();
    _startFallbackSync();
  }

  void _startFallbackSync() {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(_fallbackSyncInterval, (_) {
      unawaited(loadCollection(silent: true));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(loadCollection(silent: true));
    }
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
        state = state.copyWith(items: cached, totalCount: cached.length);
        await refreshStats();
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

  List<CollectionItemEntity> _dedupe(List<CollectionItemEntity> items) {
    final byId = <String, CollectionItemEntity>{};
    for (final item in items) {
      final key = item.id.isNotEmpty
          ? item.id
          : '${item.contentType}_${item.contentId}';
      byId[key] = item;
    }
    return byId.values.toList(growable: false)..sort((a, b) {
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
    final result = await _repository.getCollection();
    result.fold(
      (failure) {
        state = state.copyWith(
          isLoading: false,
          error: state.items.isEmpty ? failure.message : null,
        );
      },
      (items) async {
        final deduped = _dedupe(items);
        state = state.copyWith(
          isLoading: false,
          items: deduped,
          totalCount: deduped.length,
        );
        await _persistCache(deduped);
        await refreshStats();
      },
    );
  }

  Future<void> addToCollection(CollectionItemEntity item) async {
    var backendSucceeded = false;
    final result = await _repository.addToCollection(item);
    await result.fold(
      (failure) async {
        final newItems = _dedupe([...state.items, item]);
        state = state.copyWith(items: newItems, totalCount: newItems.length);
        await _persistCache(newItems);
        await refreshStats();
      },
      (created) async {
        final newItems = _dedupe([...state.items, created]);
        state = state.copyWith(items: newItems, totalCount: newItems.length);
        await _persistCache(newItems);
        await refreshStats();
        backendSucceeded = true;
      },
    );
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
    state = state.copyWith(items: newItems, totalCount: newItems.length);
    await _persistCache(newItems);
    await refreshStats();
    final result = await _repository.removeFromCollection(id);
    if (result.isLeft()) {
      await loadCollection();
    }
  }

  Future<void> toggleFavorite(String id) async {
    await _toggleBoolean(id, (item) => item.copyWith(isFavorite: !item.isFavorite));
  }

  Future<void> toggleWatchlist(String id) async {
    await _toggleBoolean(id, (item) => item.copyWith(watchlist: !item.watchlist));
  }

  Future<void> _toggleBoolean(
    String id,
    CollectionItemEntity Function(CollectionItemEntity) transform,
  ) async {
    final idx = state.items.indexWhere((i) => i.id == id);
    if (idx == -1) return;
    final updated = transform(state.items[idx]);
    final newItems = [...state.items]..[idx] = updated;
    state = state.copyWith(items: newItems);
    await _persistCache(newItems);
    await refreshStats();
    final result = await _repository.updateItem(updated);
    await result.fold(
      (failure) => loadCollection(),
      (serverItem) async {
        final syncedItems =
            newItems.map((i) => i.id == id ? serverItem : i).toList();
        state = state.copyWith(items: syncedItems);
        await _persistCache(syncedItems);
        await refreshStats();
      },
    );
  }

  Future<void> updateItem(CollectionItemEntity item) async {
    final newItems =
        state.items.map((i) => i.id == item.id ? item : i).toList();
    state = state.copyWith(items: newItems);
    await _persistCache(newItems);
    await refreshStats();
    final result = await _repository.updateItem(item);
    await result.fold(
      (failure) async {
        // Keep optimistic update on failure.
      },
      (serverItem) async {
        final syncedItems =
            newItems.map((i) => i.id == item.id ? serverItem : i).toList();
        state = state.copyWith(items: syncedItems);
        await _persistCache(syncedItems);
        await refreshStats();
      },
    );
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

  Future<void> refresh() => loadCollection();

  @override
  void dispose() {
    _syncTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

// Repository provider — the single place that knows about BackendApiService
// for collection data.
final collectionRepositoryProvider = Provider<CollectionRepository>((ref) {
  return CollectionRepositoryImpl();
});

// Provider
final collectionProvider =
    StateNotifierProvider<CollectionNotifier, CollectionState>((ref) {
  return CollectionNotifier(
    ref.read(collectionRepositoryProvider),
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
