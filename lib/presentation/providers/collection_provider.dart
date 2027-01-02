import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/datasources/remote/backend_api_service.dart';
import '../../data/models/collection_item_model.dart';
import '../../data/services/gamification_engine.dart';
import '../../domain/entities/collection_item_entity.dart';
import 'auth_provider.dart';

const collectionProgressionPendingMessage =
    'Titre enregistré. Progression en attente de vérification.';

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
    this.isStale = false,
    this.hasCompleteSnapshot = false,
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
  final bool isStale;

  /// True only when the visible items derive from an attested full traversal.
  /// An old complete cache may still be stale; a partial view is never total.
  final bool hasCompleteSnapshot;

  static const Object _unset = Object();

  CollectionState copyWith({
    List<CollectionItemEntity>? items,
    List<CollectionItemEntity>? favorites,
    bool? isLoading,
    Object? error = _unset,
    Object? selectedType = _unset,
    Object? selectedMemoryTag = _unset,
    Object? searchQuery = _unset,
    int? totalCount,
    Map<String, dynamic>? stats,
    bool? hasConfirmedXp,
    bool? isStale,
    bool? hasCompleteSnapshot,
  }) {
    return CollectionState(
      items: items ?? this.items,
      favorites: favorites ?? this.favorites,
      isLoading: isLoading ?? this.isLoading,
      error: identical(error, _unset) ? this.error : error as String?,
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
      isStale: isStale ?? this.isStale,
      hasCompleteSnapshot: hasCompleteSnapshot ?? this.hasCompleteSnapshot,
    );
  }

  List<CollectionItemEntity> get filteredItems {
    final type = selectedType;
    final tag = selectedMemoryTag;
    final normalizedQuery = searchQuery?.trim().toLowerCase();
    final query = normalizedQuery == null || normalizedQuery.isEmpty
        ? null
        : normalizedQuery;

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

      if (query != null &&
          !i.title.toLowerCase().contains(query) &&
          !(i.content?.title.toLowerCase().contains(query) ?? false)) {
        return false;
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
    Duration syncInterval = const Duration(seconds: 60),
    int maxLoadPages = 100,
  })  : _ownerId = ownerId,
        _isCurrentOwner = isCurrentOwner,
        _gamification = gamification ?? GamificationEngine(api: _api),
        _cacheEnabled = cacheEnabled,
        _syncInterval = syncInterval,
        _maxLoadPages = maxLoadPages,
        super(const CollectionState());

  final BackendApiService _api;
  final GamificationEngine _gamification;
  final bool _cacheEnabled;
  final Duration _syncInterval;
  final int _maxLoadPages;
  bool _foreground = true;
  int _syncFailures = 0;
  int _syncTicket = 0;
  bool _largeCollectionBlocked = false;
  Future<void>? _inFlightLoad;
  int? _inFlightEpoch;
  static const String _cacheBoxName = 'collection_cache';
  final String? _ownerId;
  final bool Function()? _isCurrentOwner;
  String get _cacheKey => 'items_v3:$_ownerId';
  String get _legacyCacheKey => 'items_v2:$_ownerId';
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
        _scheduleSync();
      }
    } finally {
      _initializing = null;
    }
  }

  // A single scheduled poll after completion. Pause stops scheduled reads and
  // invalidates delayed pages; an already-started HTTP request can finish.
  // Foreground return and pull-to-refresh stay immediate.
  void _scheduleSync({bool immediate = false}) {
    _syncTimer?.cancel();
    final ticket = ++_syncTicket;
    if (!_active || !_foreground || !_initialized || _largeCollectionBlocked) {
      return;
    }
    final delay =
        immediate ? Duration.zero : _syncInterval * (1 << _syncFailures);
    _syncTimer = Timer(delay, () async {
      if (!_active || !_foreground || ticket != _syncTicket) return;
      await loadCollection(silent: true);
      if (ticket == _syncTicket) _scheduleSync();
    });
  }

  void setForeground(bool foreground) {
    if (!_active || _foreground == foreground) return;
    _foreground = foreground;
    if (!foreground) {
      _syncTimer?.cancel();
      _syncTicket++;
      _loadEpoch++;
      if (state.isLoading) state = state.copyWith(isLoading: false);
    } else {
      _scheduleSync(immediate: true);
    }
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
      final envelope = box.get(_cacheKey);
      final attested = envelope is Map &&
          envelope['schema'] == 3 &&
          envelope['ownerId'] == _ownerId &&
          envelope['complete'] == true &&
          envelope['items'] is List;
      // A legacy list has no completeness proof. Keep it readable, but
      // don't replace it during a mutation or present it as a full snapshot.
      final raw = attested ? envelope['items'] : box.get(_legacyCacheKey);
      if (raw is! List) return;
      final cached = <CollectionItemEntity>[];
      final ids = <String>{};
      var complete = attested;
      for (final row in raw) {
        if (!_active) return;
        try {
          if (row is! Map) throw StateError('Invalid cache row');
          final item = _parseConfirmedItem(
              _normalizeCacheValue(row) as Map<String, dynamic>,);
          if (!ids.add(item.id)) throw StateError('Duplicate cached item');
          cached.add(item);
        } catch (_) {
          // A corrupt/foreign row cannot appear in the owner view. Keep
          // independently verified rows while explicitly dropping completeness.
          complete = false;
        }
      }
      if (_active &&
          _collectionRevision == 0 &&
          (cached.isNotEmpty || complete)) {
        state = state.copyWith(
          items: _dedupe(cached),
          isStale: true,
          hasCompleteSnapshot: complete,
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
    if (!_cacheEnabled || !_active || !state.hasCompleteSnapshot) {
      return Future.value();
    }
    final operation = _cacheTail.then((_) async {
      if (!_active ||
          revision != _collectionRevision ||
          !state.hasCompleteSnapshot) {
        return;
      }
      try {
        final box = await Hive.openBox<dynamic>(_cacheBoxName);
        if (!_active ||
            revision != _collectionRevision ||
            !state.hasCompleteSnapshot) {
          return;
        }
        if (items.any((item) => item.userId != _ownerId)) return;
        final payload = items
            .map((e) => CollectionItemModel.fromEntity(e).toCacheJson())
            .toList(growable: false);
        // Single Hive value keeps identity, completeness and rows together.
        // The v2 value is deliberately left untouched for safe historical fallback.
        await box.put(_cacheKey, {
          'schema': 3,
          'ownerId': _ownerId,
          'complete': true,
          'items': payload,
        });
      } catch (_) {
        // Server success remains authoritative even if local snapshot fails.
      }
    });
    _cacheTail = operation;
    return operation;
  }

  Future<void> _commitItems(
    List<CollectionItemEntity> items, {
    bool completeSnapshot = false,
    String? progressionWarning,
  }) async {
    _requireActive();
    final revision = ++_collectionRevision;
    final complete = completeSnapshot || state.hasCompleteSnapshot;
    state = state.copyWith(
      items: items,
      totalCount: items.length,
      favorites: items.where((item) => item.isFavorite).toList(growable: false),
      isLoading: false,
      error: progressionWarning ??
          (items.any((item) => item.hasPendingRewatch)
              ? collectionProgressionPendingMessage
              : null),
      hasCompleteSnapshot: complete,
      isStale: completeSnapshot ? false : state.isStale || !complete,
    );
    if (complete) await _persistCache(items, revision);
    if (_active && revision == _collectionRevision) unawaited(refreshStats());
  }

  List<Map<String, dynamic>> _extractCollectionList(Map<String, dynamic> data) {
    final nested = data['collections'];
    if (nested is! List ||
        nested.length > 100 ||
        nested.any((item) => item is! Map)) {
      throw StateError('Unconfirmed collection page');
    }
    return nested
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList(growable: false);
  }

  CollectionItemEntity _parseConfirmedItem(Map<String, dynamic> data) {
    // Reject absent identity before DTO fallback values can turn an invalid
    // row into a movie or make a partial update appear confirmed.
    for (final key in ['id', 'userId', 'contentId', 'contentType']) {
      final value = data[key];
      if (value is! String || value.trim().isEmpty) {
        throw StateError('Missing collection identity');
      }
    }
    if ((data['id'] as String).contains('/')) {
      throw StateError('Invalid collection identity');
    }
    final item = CollectionItemModel.fromJson(data);
    _requireOwner(item);
    return item;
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
    if (!_active || !_foreground || (silent && _largeCollectionBlocked)) return;
    while (_pendingMutations > 0) {
      if (silent) return;
      await _mutationTail;
      if (!_active || !_foreground) return;
    }
    final existing = _inFlightLoad;
    if (existing != null && _inFlightEpoch == _loadEpoch) {
      if (!silent && !state.isLoading) state = state.copyWith(isLoading: true);
      return existing;
    }
    if (!silent) _largeCollectionBlocked = false;
    final epoch = ++_loadEpoch;
    _inFlightEpoch = epoch;
    final future = _performLoad(epoch, silent);
    _inFlightLoad = future;
    try {
      await future;
    } finally {
      if (identical(_inFlightLoad, future)) {
        _inFlightLoad = null;
        _inFlightEpoch = null;
        if (!silent) _scheduleSync();
      }
    }
  }

  Future<void> _performLoad(int epoch, bool silent) async {
    bool current() => _active && _foreground && epoch == _loadEpoch;
    if (!silent) state = state.copyWith(isLoading: true);
    try {
      String? cursor;
      var hasMore = true;
      final allItems = <CollectionItemEntity>[];
      final seenCursors = <String>{};
      final seenIds = <String>{};
      var pages = 0;
      while (hasMore && current()) {
        if (pages++ >= _maxLoadPages) {
          _largeCollectionBlocked = true;
          throw StateError('Collection page budget exceeded');
        }
        final response = await _api.getUserCollections(startAfter: cursor);
        if (!current()) return;
        final data = response.data;
        if (response.statusCode != 200 ||
            data == null ||
            data['has_more'] is! bool) {
          throw StateError('Unconfirmed collection page');
        }
        final pageItems = _extractCollectionList(data)
            .map(_parseConfirmedItem)
            .toList(growable: false);
        for (final item in pageItems) {
          if (!seenIds.add(item.id)) {
            throw StateError('Duplicate collection document in cursor pages');
          }
        }
        allItems.addAll(pageItems);
        hasMore = data['has_more'] == true;
        final nextCursor = data['next_cursor'];
        if (hasMore) {
          if (nextCursor is! String ||
              nextCursor.isEmpty ||
              !seenCursors.add(nextCursor) ||
              pageItems.isEmpty ||
              nextCursor != pageItems.last.id) {
            throw StateError('Incomplete collection pagination');
          }
          cursor = nextCursor;
        } else if (nextCursor != null) {
          throw StateError('Unexpected cursor for final collection page');
        }
      }
      if (!current()) return;
      _syncFailures = 0;
      await _commitItems(_dedupe(allItems), completeSnapshot: true);
    } catch (_) {
      if (!current()) return;
      _syncFailures = (_syncFailures + 1).clamp(0, 3);
      state = state.copyWith(
        isLoading: false,
        isStale: true,
        error: _largeCollectionBlocked
            ? 'Collection volumineuse : lecture complète différée. Aucune donnée supprimée.'
            : 'Collection indisponible. Dernières données confirmées conservées.',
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
        if (_pendingMutations == 0 && _active && !state.hasCompleteSnapshot) {
          _scheduleSync(immediate: true);
        }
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
    final item = _parseConfirmedItem(data);
    final type = _canonicalType(expected.contentType);
    if (item.id.isEmpty ||
        (!creating && item.id != expected.id) ||
        item.contentId != expected.contentId ||
        _canonicalType(item.contentType) != type) {
      throw StateError('Identité de collection non confirmée');
    }
    return item;
  }

  String? _progressionWarning(Response<Map<String, dynamic>> response) {
    final status = response.data?['progression_status'];
    return status != null && status != 'confirmed'
        ? collectionProgressionPendingMessage
        : null;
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
        if (!item.watchStateKnown) {
          throw StateError('Précisez le statut du titre.');
        }
        final response = await _api
            .addToCollection(CollectionItemModel.fromEntity(item).toJson());
        _requireActive();
        final created = _confirmedItem(response, item, creating: true);
        await _commitItems(
          _dedupe([...state.items, created]),
          progressionWarning: _progressionWarning(response),
        );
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
        final changes = patch(existing);
        final response = await _api.updateCollection(id, changes);
        _requireActive();
        final updated = _confirmedItem(response, existing);
        if ((changes.containsKey('watchlist') &&
                (!updated.watchStateKnown ||
                    updated.watchlist != changes['watchlist'])) ||
            (changes.containsKey('isFavorite') &&
                updated.isFavorite != changes['isFavorite']) ||
            (changes.containsKey('rewatchCount') &&
                updated.rewatchCount != changes['rewatchCount'])) {
          throw StateError('Modification non confirmée.');
        }
        await _commitItems(
          state.items.map((item) => item.id == id ? updated : item).toList(),
          progressionWarning: _progressionWarning(response),
        );
      });

  Future<void> toggleFavorite(String id) =>
      _updateConfirmed(id, (item) => {'isFavorite': !item.isFavorite});
  Future<void> toggleWatchlist(String id) =>
      _updateConfirmed(id, (item) => {'watchlist': !item.watchlist});
  Future<void> markForLater(String id) =>
      _updateConfirmed(id, (item) => {'watchlist': true});
  Future<void> markWatched(String id, DateTime? watchedAt) => _updateConfirmed(
        id,
        (item) => {
          'watchlist': false,
          if (watchedAt != null) 'watchedDate': watchedAt.toIso8601String(),
        },
      );
  Future<void> logRewatch(String id) => _updateConfirmed(id, (item) {
        if (!item.isDeclaredWatched) {
          throw StateError('Le visionnage du titre doit être confirmé.');
        }
        return {
          'isRewatched': true,
          'rewatchCount': item.hasPendingRewatch
              ? item.rewatchPendingIndex!
              : (item.rewatchCount ?? 0) + 1,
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
          if (item.watchStateKnown &&
              (!existing.watchStateKnown ||
                  item.watchlist != existing.watchlist))
            'watchlist': item.watchlist,
          if (item.watchStateKnown &&
              item.watchedDate != null &&
              item.watchedDate != existing.watchedDate)
            'watchedDate': item.watchedDate!.toIso8601String(),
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

// Lifecycle signal supplied by the app root; standalone unit tests start active.
final collectionForegroundProvider = StateProvider<bool>((ref) => true);

// Provider
final collectionProvider =
    StateNotifierProvider<CollectionNotifier, CollectionState>((ref) {
  final owner = ref.watch(
    authProvider.select((auth) => auth.isAuthenticated ? auth.user?.id : null),
  );
  final notifier = CollectionNotifier(
    BackendApiService(expectedFirebaseUid: owner),
    ownerId: owner,
    isCurrentOwner: () {
      final auth = ref.read(authProvider);
      return auth.isAuthenticated && auth.user?.id == owner;
    },
  );
  notifier.setForeground(ref.read(collectionForegroundProvider));
  ref.listen(collectionForegroundProvider, (_, foreground) {
    notifier.setForeground(foreground);
  });
  return notifier;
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
