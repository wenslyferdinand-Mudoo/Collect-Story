import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/datasources/remote/backend_api_service.dart';
import '../../data/models/collection_item_model.dart';
import '../../data/services/gamification_engine.dart';
import '../../domain/entities/collection_item_entity.dart';
import 'auth_provider.dart';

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

  static const Object _unset = Object();

  CollectionState copyWith({
    List<CollectionItemEntity>? items,
    List<CollectionItemEntity>? favorites,
    bool? isLoading,
    String? error,
    Object? selectedType = _unset,
    Object? selectedMemoryTag = _unset,
    Object? searchQuery = _unset,
    int? totalCount,
    Map<String, dynamic>? stats,
  }) {
    return CollectionState(
      items: items ?? this.items,
      favorites: favorites ?? this.favorites,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      selectedType: identical(selectedType, _unset)
          ? this.selectedType
          : selectedType as String?,
      selectedMemoryTag: identical(selectedMemoryTag, _unset)
          ? this.selectedMemoryTag
          : selectedMemoryTag as String?,
      searchQuery: identical(searchQuery, _unset)
          ? this.searchQuery
          : searchQuery as String?,
      totalCount: totalCount ?? this.totalCount,
      stats: stats ?? this.stats,
    );
  }

  List<CollectionItemEntity> get filteredItems {
    final type = selectedType;
    final tag = selectedMemoryTag;
    final query = (searchQuery != null && searchQuery!.isNotEmpty)
        ? searchQuery!.toLowerCase()
        : null;

    // Fast-path: return items directly when no filters are active
    if (type == null && tag == null && query == null) {
      return items;
    }

    final isTvSeries = type == 'tv' || type == 'series';

    // Performance optimization: Single-pass filtering combining all criteria.
    // Avoids multiple intermediate List allocations and precomputes
    // lowercased search query once rather than O(N) times inside the loop.
    return items.where((i) {
      if (type != null) {
        final matchesType = isTvSeries
            ? (i.contentType == 'tv' || i.contentType == 'series')
            : (i.contentType == type);
        if (!matchesType) return false;
      }

      if (tag != null && i.memoryTag != tag) {
        return false;
      }

      if (query != null) {
        final title = i.content?.title.toLowerCase();
        if (title == null || !title.contains(query)) {
          return false;
        }
      }

      return true;
    }).toList(growable: false);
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
    required String? ownerId,
    bool Function()? isCurrentOwner,
    GamificationEngine? gamification,
    bool cacheEnabled = true,
  })  : _ownerId = ownerId,
        _isCurrentOwner = isCurrentOwner,
        _gamification = gamification ?? GamificationEngine(api: _api),
        _cacheEnabled = cacheEnabled,
        super(const CollectionState());

  final BackendApiService _api;
  final GamificationEngine _gamification;
  final bool _cacheEnabled;
  static const String _cacheBoxName = 'collection_cache';
  final String? _ownerId;
  final bool Function()? _isCurrentOwner;
  String get _cacheKey => 'items_v2:$_ownerId';
  bool get _active =>
      mounted &&
      (_ownerId?.isNotEmpty ?? false) &&
      (_isCurrentOwner?.call() ?? true);

  void _requireActive() {
    if (!_active) throw StateError('Collection account changed');
  }

  void _requireOwner(CollectionItemEntity item) {
    if (item.userId != _ownerId) {
      throw StateError('Collection item belongs to a different account');
    }
  }

  Timer? _syncTimer;

  Future<void> initialize() async {
    if (!_active) return;
    await _hydrateFromCache();
    if (!_active) return;
    await loadCollection();
    if (_active) _startRealtimeSync();
  }

  void _startRealtimeSync() {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      unawaited(loadCollection(silent: true));
    });
  }

  dynamic _normalizeCacheValue(dynamic value) {
    if (value is Map) {
      return value.map<String, dynamic>(
        (key, value) => MapEntry(key.toString(), _normalizeCacheValue(value)),
      );
    }
    if (value is List) return value.map(_normalizeCacheValue).toList();
    return value;
  }

  Future<void> _hydrateFromCache() async {
    if (!_cacheEnabled || !_active) return;
    try {
      final box = await Hive.openBox<dynamic>(_cacheBoxName);
      if (!_active) return;
      final raw = box.get(_cacheKey);
      if (raw is! List) return;
      final cached = raw
          .whereType<Map<dynamic, dynamic>>()
          .map((item) => _normalizeCacheValue(item) as Map<String, dynamic>)
          .map(CollectionItemModel.fromJson)
          .where((item) => item.userId == _ownerId)
          .toList(growable: false);
      if (_active && cached.isNotEmpty) {
        state = state.copyWith(items: cached, totalCount: cached.length);
        await refreshStats();
      }
    } catch (_) {
      // Keep silent: cache should never block app startup.
    }
  }

  Future<void> _persistCache(List<CollectionItemEntity> items) async {
    if (!_cacheEnabled || !_active) return;
    try {
      final box = await Hive.openBox<dynamic>(_cacheBoxName);
      if (!_active) return;
      final payload = items
          .where((item) => item.userId == _ownerId)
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
    if (!_active) return;
    if (!silent) {
      state = state.copyWith(isLoading: true);
    }
    try {
      String? cursor;
      var hasMore = true;
      final allItems = <CollectionItemEntity>[];
      final seenCursors = <String>{};
      while (hasMore && _active) {
        final response = await _api.getUserCollections(
          startAfter: cursor,
        );
        if (!_active) return;
        final data = response.data ?? const <String, dynamic>{};
        final rawList = _extractCollectionList(data);
        final pageItems = rawList.map(CollectionItemModel.fromJson).toList();
        for (final item in pageItems) {
          _requireOwner(item);
        }
        allItems.addAll(pageItems);
        hasMore = data['has_more'] == true;
        final nextCursor = data['next_cursor'] as String?;
        if (!hasMore || nextCursor == null || !seenCursors.add(nextCursor)) {
          hasMore = false;
        } else {
          cursor = nextCursor;
        }
      }
      if (!_active) return;
      final deduped = _dedupe(allItems);
      state = state.copyWith(
        isLoading: false,
        items: deduped,
        totalCount: deduped.length,
      );
      await _persistCache(deduped);
      await refreshStats();
    } catch (e) {
      if (!_active) return;
      state = state.copyWith(
        isLoading: false,
        error: state.items.isEmpty ? e.toString() : null,
      );
    }
  }

  Future<void> addToCollection(CollectionItemEntity item) async {
    _requireActive();
    _requireOwner(item);
    final body = CollectionItemModel.fromEntity(item).toJson();
    try {
      final response = await _api.addToCollection(body);
      _requireActive();
      final created = CollectionItemModel.fromJson(response.data ?? body);
      _requireOwner(created);
      final newItems = _dedupe([...state.items, created]);
      state = state.copyWith(items: newItems, totalCount: newItems.length);
      await _persistCache(newItems);
      await refreshStats();
    } catch (error) {
      // Never report an offline optimistic item as persisted: the backend is
      // the only writer and the only authority for XP, streaks and counters.
      await loadCollection(silent: true);
      rethrow;
    }
  }

  Future<void> removeFromCollection(String id) async {
    _requireActive();
    final newItems = state.items.where((i) => i.id != id).toList();
    state = state.copyWith(items: newItems, totalCount: newItems.length);
    await _persistCache(newItems);
    await refreshStats();
    try {
      _requireActive();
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
    _requireActive();
    final idx = state.items.indexWhere((i) => i.id == id);
    if (idx == -1) return;
    final updated = transform(state.items[idx]);
    final newItems = [...state.items]..[idx] = updated;
    state = state.copyWith(items: newItems);
    await _persistCache(newItems);
    await refreshStats();
    try {
      _requireActive();
      final response = await _api.updateCollection(
        id,
        CollectionItemModel.fromEntity(updated).toJson(),
      );
      _requireActive();
      final serverItem = CollectionItemModel.fromJson(
        response.data as Map<String, dynamic>,
      );
      _requireOwner(serverItem);
      final syncedItems =
          newItems.map((i) => i.id == id ? serverItem : i).toList();
      state = state.copyWith(items: syncedItems);
      await _persistCache(syncedItems);
      await refreshStats();
    } catch (_) {
      await loadCollection();
    }
  }

  Future<void> updateItem(CollectionItemEntity item) async {
    _requireActive();
    _requireOwner(item);
    final newItems =
        state.items.map((i) => i.id == item.id ? item : i).toList();
    state = state.copyWith(items: newItems);
    await _persistCache(newItems);
    await refreshStats();
    try {
      _requireActive();
      final response = await _api.updateCollection(
        item.id,
        CollectionItemModel.fromEntity(item).toJson(),
      );
      _requireActive();
      final serverItem = CollectionItemModel.fromJson(
        response.data as Map<String, dynamic>,
      );
      _requireOwner(serverItem);
      final syncedItems =
          newItems.map((i) => i.id == item.id ? serverItem : i).toList();
      state = state.copyWith(items: syncedItems);
      await _persistCache(syncedItems);
      await refreshStats();
    } catch (_) {
      await loadCollection(silent: true);
      rethrow;
    }
  }

  void setTypeFilter(String? type) {
    if (!_active) return;
    state = state.copyWith(selectedType: type);
  }

  void setMemoryTagFilter(String? tag) {
    if (!_active) return;
    state = state.copyWith(selectedMemoryTag: tag);
  }

  void search(String query) {
    if (!_active) return;
    state = state.copyWith(searchQuery: query.isEmpty ? null : query);
  }

  Future<int> _loadAuthoritativeXp() async {
    try {
      final stats = await _gamification.getAuthoritativeStats();
      final value = stats['total_xp'] ?? stats['totalXp'] ?? 0;
      return value is num ? value.toInt() : 0;
    } catch (_) {
      if (!_active) return 0;
      final cached = state.stats['totalXp'];
      return cached is num ? cached.toInt() : 0;
    }
  }

  Future<void> refreshStats() async {
    if (!_active) return;
    final totalXp = await _loadAuthoritativeXp();
    if (!_active) return;
    final items = state.items;
    if (items.isEmpty) {
      state = state.copyWith(
        stats: {
          'total': 0,
          'movies': 0,
          'series': 0,
          'anime': 0,
          'withReview': 0,
          'withMemoryTag': 0,
          'favorites': 0,
          'totalXp': totalXp,
        },
      );
      return;
    }

    // Performance optimization: Single-pass aggregation instead of 7 separate
    // traversals with intermediate WhereIterable allocations. Computes all stats in O(N).
    var movies = 0;
    var series = 0;
    var anime = 0;
    var withReview = 0;
    var withMemoryTag = 0;
    var favorites = 0;

    for (final i in items) {
      if (i.contentType == 'movie') {
        movies++;
      } else if (i.contentType == 'tv') {
        series++;
      } else if (i.contentType == 'anime') {
        anime++;
      }
      if (i.hasReview) withReview++;
      if (i.hasMemoryTag) withMemoryTag++;
      if (i.isFavorite) favorites++;
    }

    state = state.copyWith(
      stats: {
        'total': items.length,
        'movies': movies,
        'series': series,
        'anime': anime,
        'withReview': withReview,
        'withMemoryTag': withMemoryTag,
        'favorites': favorites,
        'totalXp': totalXp,
      },
    );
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
  final owner = ref.watch(
    authProvider.select((auth) => auth.isAuthenticated ? auth.user?.id : null),
  );
  return CollectionNotifier(
    BackendApiService(expectedFirebaseUid: owner),
    ownerId: owner,
    isCurrentOwner: () {
      final auth = ref.read(authProvider);
      return auth.isAuthenticated && auth.user?.id == owner;
    },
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
