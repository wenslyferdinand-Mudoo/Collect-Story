import 'dart:async';

import 'package:dio/dio.dart';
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
    this.hasConfirmedXp = false,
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
  final bool hasConfirmedXp;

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
    bool? hasConfirmedXp,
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
      hasConfirmedXp: hasConfirmedXp ?? this.hasConfirmedXp,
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
  Future<void>? _initializing;
  bool _initialized = false;
  Future<void> _mutationTail = Future.value();
  Future<void> _cacheTail = Future.value();
  int _pendingMutations = 0;
  int _loadEpoch = 0;
  int _collectionRevision = 0;
  int _statsEpoch = 0;

  Future<void> initialize() {
    if (!_active || _initialized) return Future.value();
    return _initializing ??= _initialize();
  }

  Future<void> _initialize() async {
    try {
      await _hydrateFromCache();
      if (!_active) return;
      await loadCollection();
      if (_active) {
        _initialized = true;
        _startRealtimeSync();
      }
    } finally {
      _initializing = null;
    }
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
      if (_active && _collectionRevision == 0 && cached.isNotEmpty) {
        state = state.copyWith(
          items: cached,
          totalCount: cached.length,
          favorites:
              cached.where((item) => item.isFavorite).toList(growable: false),
        );
        unawaited(refreshStats());
      }
    } catch (_) {
      // Keep silent: cache should never block app startup.
    }
  }

  Future<void> _persistCache(List<CollectionItemEntity> items, int revision) {
    if (!_cacheEnabled || !_active) return Future.value();
    final operation = _cacheTail.then((_) async {
      if (!_active || revision != _collectionRevision) return;
      try {
        final box = await Hive.openBox<dynamic>(_cacheBoxName);
        if (!_active || revision != _collectionRevision) return;
        final payload = items
            .where((item) => item.userId == _ownerId)
            .map((e) => CollectionItemModel.fromEntity(e).toCacheJson())
            .toList(growable: false);
        await box.put(_cacheKey, payload);
      } catch (_) {
        // Server success remains authoritative even if local snapshot fails.
      }
    });
    _cacheTail = operation;
    return operation;
  }

  Future<void> _commitItems(List<CollectionItemEntity> items) async {
    _requireActive();
    final revision = ++_collectionRevision;
    state = state.copyWith(
      items: items,
      totalCount: items.length,
      favorites: items.where((item) => item.isFavorite).toList(growable: false),
      isLoading: false,
    );
    await _persistCache(items, revision);
    if (_active && revision == _collectionRevision) unawaited(refreshStats());
  }

  List<Map<String, dynamic>> _extractCollectionList(Map<String, dynamic> data) {
    final nested = data['collections'];
    if (nested is! List || nested.any((item) => item is! Map)) {
      throw StateError('Unconfirmed collection page');
    }
    return nested
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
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
    while (_pendingMutations > 0) {
      if (silent) return;
      await _mutationTail;
      if (!_active) return;
    }
    final epoch = ++_loadEpoch;
    bool current() => _active && epoch == _loadEpoch;
    if (!silent) state = state.copyWith(isLoading: true);
    try {
      String? cursor;
      var hasMore = true;
      final allItems = <CollectionItemEntity>[];
      final seenCursors = <String>{};
      while (hasMore && current()) {
        final response = await _api.getUserCollections(startAfter: cursor);
        if (!current()) return;
        final data = response.data;
        if (response.statusCode != 200 ||
            data == null ||
            data['has_more'] is! bool) {
          throw StateError('Unconfirmed collection page');
        }
        final pageItems = _extractCollectionList(data)
            .map(CollectionItemModel.fromJson)
            .toList();
        for (final item in pageItems) {
          _requireOwner(item);
          if (item.id.isEmpty) throw StateError('Missing collection identity');
        }
        allItems.addAll(pageItems);
        hasMore = data['has_more'] == true;
        final nextCursor = data['next_cursor'];
        if (hasMore) {
          if (nextCursor is! String ||
              nextCursor.isEmpty ||
              !seenCursors.add(nextCursor) ||
              pageItems.isEmpty) {
            throw StateError('Incomplete collection pagination');
          }
          cursor = nextCursor;
        }
      }
      if (!current()) return;
      await _commitItems(_dedupe(allItems));
    } catch (_) {
      if (!current()) return;
      state = state.copyWith(
        isLoading: false,
        error:
            'Collection indisponible. Dernières données confirmées conservées.',
      );
    }
  }

  // All mutations are committed only after backend confirmation. They are
  // serialized so two taps cannot send equivalent toggles from a stale state.
  Future<void> _mutate(Future<void> Function() operation) async {
    _requireActive();
    _pendingMutations++;
    _loadEpoch++;
    if (state.isLoading) state = state.copyWith(isLoading: false);
    final task = _mutationTail.then((_) async {
      try {
        _requireActive();
        await operation();
      } catch (_) {
        if (_active) {
          state =
              state.copyWith(error: 'Modification non confirmée. Réessayez.');
        }
        rethrow;
      } finally {
        _pendingMutations--;
      }
    });
    _mutationTail =
        task.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return task;
  }

  String _canonicalType(String type) => type == 'series' ? 'tv' : type;

  CollectionItemEntity _confirmedItem(
    Response<Map<String, dynamic>> response,
    CollectionItemEntity expected, {
    bool creating = false,
  }) {
    final data = response.data;
    if (response.statusCode != 200 || data == null) {
      throw StateError('Modification non confirmée');
    }
    final item = CollectionItemModel.fromJson(data);
    _requireOwner(item);
    final type = _canonicalType(expected.contentType);
    if (item.id.isEmpty ||
        (!creating && item.id != expected.id) ||
        item.contentId != expected.contentId ||
        _canonicalType(item.contentType) != type) {
      throw StateError('Identité de collection non confirmée');
    }
    return item;
  }

  CollectionItemEntity _findItem(String id) {
    final item = state.items.where((item) => item.id == id).firstOrNull;
    if (item == null) {
      throw StateError('Élément absent de la collection confirmée');
    }
    _requireOwner(item);
    return item;
  }

  Future<void> addToCollection(CollectionItemEntity item) => _mutate(() async {
        _requireOwner(item);
        final response = await _api
            .addToCollection(CollectionItemModel.fromEntity(item).toJson());
        _requireActive();
        final created = _confirmedItem(response, item, creating: true);
        await _commitItems(_dedupe([...state.items, created]));
      });

  Future<void> removeFromCollection(String id) => _mutate(() async {
        _findItem(id);
        final response = await _api.removeFromCollection(id);
        _requireActive();
        if (response.statusCode != 200 || response.data?['item_id'] != id) {
          throw StateError('Suppression non confirmée');
        }
        await _commitItems(state.items.where((item) => item.id != id).toList());
      });

  Future<void> _updateConfirmed(
    String id,
    Map<String, dynamic> Function(CollectionItemEntity) patch,
  ) =>
      _mutate(() async {
        final existing = _findItem(id);
        final response = await _api.updateCollection(id, patch(existing));
        _requireActive();
        final updated = _confirmedItem(response, existing);
        await _commitItems(
          state.items.map((item) => item.id == id ? updated : item).toList(),
        );
      });

  Future<void> toggleFavorite(String id) =>
      _updateConfirmed(id, (item) => {'isFavorite': !item.isFavorite});
  Future<void> toggleWatchlist(String id) =>
      _updateConfirmed(id, (item) => {'watchlist': !item.watchlist});
  Future<void> markForLater(String id) =>
      _updateConfirmed(id, (item) => {'watchlist': true});
  Future<void> markWatched(String id, DateTime? watchedAt) =>
      _updateConfirmed(id, (item) => {
            'watchlist': false,
            'watchedDate': watchedAt?.toIso8601String(),
          });
  Future<void> logRewatch(String id) => _updateConfirmed(id, (item) {
        if (item.watchlist) {
          throw StateError('Le titre doit déjà avoir été regardé.');
        }
        return {
          'isRewatched': true,
          'rewatchCount': (item.rewatchCount ?? 0) + 1,
        };
      });

  Future<void> updateItem(CollectionItemEntity item) =>
      _updateConfirmed(item.id, (existing) {
        _requireOwner(item);
        if (item.contentId != existing.contentId ||
            _canonicalType(item.contentType) !=
                _canonicalType(existing.contentType)) {
          throw StateError('Identité de collection modifiée');
        }
        // Edit only user-editable fields. Never send the old cached reward/rewatch
        // count or replace the authoritative catalog identity.
        return {
          'rating': item.rating,
          'memoryTag': item.memoryTag,
          'review': item.review,
          'recommendations': item.recommendations,
          'isFavorite': item.isFavorite,
          'watchlist': item.watchlist,
          'watchedDate': item.watchedDate?.toIso8601String(),
        };
      });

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

  Future<int?> _loadAuthoritativeXp() async {
    try {
      final stats = await _gamification.getAuthoritativeStats();
      final value = stats['total_xp'];
      if (stats['userId'] != _ownerId || value is! int || value < 0) {
        return null;
      }
      return value;
    } catch (_) {
      return null;
    }
  }

  void _updateLocalStats() {
    final items = state.items;
    var movies = 0;
    var series = 0;
    var anime = 0;
    var withReview = 0;
    var withMemoryTag = 0;
    var favorites = 0;
    for (final i in items) {
      if (i.contentType == 'movie') {
        movies++;
      } else if (i.contentType == 'tv' || i.contentType == 'series') {
        series++;
      } else if (i.contentType == 'anime') {
        anime++;
      }
      if (i.hasReview) withReview++;
      if (i.hasMemoryTag) withMemoryTag++;
      if (i.isFavorite) favorites++;
    }
    state = state.copyWith(
      error: state.error,
      stats: {
        'total': items.length,
        'movies': movies,
        'series': series,
        'anime': anime,
        'withReview': withReview,
        'withMemoryTag': withMemoryTag,
        'favorites': favorites,
        'totalXp': state.stats['totalXp'],
      },
    );
  }

  Future<void> refreshStats() async {
    if (!_active) return;
    final epoch = ++_statsEpoch;
    _updateLocalStats();
    final totalXp = await _loadAuthoritativeXp();
    if (!_active || epoch != _statsEpoch) return;
    // An unavailable response must not be presented as zero XP or change
    // the independently confirmed collection state.
    state = state.copyWith(
      error: state.error,
      hasConfirmedXp: totalXp != null,
      stats: {
        ...state.stats,
        if (totalXp != null) 'totalXp': totalXp,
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
