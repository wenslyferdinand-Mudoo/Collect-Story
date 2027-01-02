import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../domain/entities/collection_item_entity.dart';
import '../../../../features/auth/presentation/providers/auth_provider.dart';
import '../../../../presentation/providers/collection_provider.dart';
import '../models/media_details_model.dart';
import 'viewing_history_provider.dart';

class MediaActionsState {
  const MediaActionsState({
    this.isInCollection = false,
    this.isFavorite = false,
    this.isWatchlist = false,
    this.watchStateKnown = false,
    this.isLoading = false,
    this.error,
  });

  final bool isInCollection;
  final bool isFavorite;
  final bool isWatchlist;
  final bool watchStateKnown;
  final bool isLoading;
  final String? error;

  bool get isWatched => isInCollection && watchStateKnown && !isWatchlist;

  MediaActionsState copyWith({
    bool? isInCollection,
    bool? isFavorite,
    bool? isWatchlist,
    bool? watchStateKnown,
    bool? isLoading,
    String? error,
  }) =>
      MediaActionsState(
        isInCollection: isInCollection ?? this.isInCollection,
        isFavorite: isFavorite ?? this.isFavorite,
        isWatchlist: isWatchlist ?? this.isWatchlist,
        watchStateKnown: watchStateKnown ?? this.watchStateKnown,
        isLoading: isLoading ?? this.isLoading,
        error: error,
      );
}

String _canonicalType(String type) => type == 'series' ? 'tv' : type;

class MediaActionsNotifier extends StateNotifier<MediaActionsState> {
  MediaActionsNotifier(
    this._ref,
    this._contentId,
    this._contentType,
    this._ownerId,
  ) : super(const MediaActionsState()) {
    _syncWithCollection();
  }

  final Ref _ref;
  final String _contentId;
  final String _contentType;
  final String? _ownerId;

  bool get _active =>
      mounted &&
      (_ownerId?.isNotEmpty ?? false) &&
      _ref.read(authProvider).user?.id == _ownerId;

  void _requireActive() {
    if (!_active) throw StateError('Compte modifié ou non connecté.');
  }

  void _syncWithCollection() {
    if (!mounted) return;
    final item = _active ? _findCollectionItem() : null;
    state = state.copyWith(
      isInCollection: item?.id.isNotEmpty ?? false,
      isFavorite: item?.isFavorite ?? false,
      isWatchlist: item?.isDeclaredWatchlist ?? false,
      watchStateKnown: item?.watchStateKnown ?? false,
      error: state.error,
    );
  }

  CollectionNotifier get _collection {
    _requireActive();
    return _ref.read(collectionProvider.notifier);
  }

  Future<void> _run(Future<void> Function() operation) async {
    _requireActive();
    if (state.isLoading) {
      throw StateError('Une modification est déjà en cours.');
    }
    state = state.copyWith(isLoading: true);
    try {
      await operation();
      _requireActive();
      _syncWithCollection();
    } catch (_) {
      if (_active) {
        state = state.copyWith(error: 'Modification non confirmée.');
      }
      rethrow;
    } finally {
      if (_active) {
        state = state.copyWith(isLoading: false, error: state.error);
      }
    }
  }

  Future<void> toggleFavorite({String? title, String? posterPath}) =>
      _run(() async {
        final item = _findCollectionItem();
        if (item == null) {
          await _add(title: title, posterPath: posterPath, isFavorite: true);
        } else {
          await _collection.toggleFavorite(item.id);
        }
      });

  // Adding to the watchlist must never implicitly credit a viewing.
  Future<void> addToWatchlist({String? title, String? posterPath}) =>
      _run(() async {
        final item = _findCollectionItem();
        if (item == null) {
          await _add(title: title, posterPath: posterPath);
        } else if (!item.isDeclaredWatchlist) {
          await _collection.markForLater(item.id);
        }
      });

  Future<void> addToCollection({
    required String title,
    String? posterPath,
  }) =>
      _run(() async {
        if (_findCollectionItem() == null) {
          await _add(title: title, posterPath: posterPath);
        }
      });

  Future<void> _add({
    String? title,
    String? posterPath,
    bool isFavorite = false,
    DateTime? watchedAt,
    bool watched = false,
  }) =>
      _collection.addToCollection(
        CollectionItemEntity(
          id: '',
          userId: _ownerId!,
          contentId: _contentId,
          contentType: _contentType,
          title: title ?? '',
          posterPath: posterPath,
          watchlist: !watched,
          watchedDate: watchedAt,
          isFavorite: isFavorite,
          addedAt: DateTime.now(),
        ),
      );

  Future<void> removeFromCollection() => _run(() async {
        final item = _findCollectionItem();
        if (item != null) await _collection.removeFromCollection(item.id);
      });

  Future<void> markAsWatched(ViewingHistoryEntryModel entry) => _run(() async {
        if (entry.contentId != _contentId ||
            _canonicalType(entry.contentType) != _contentType) {
          throw StateError('Titre différent de la fiche ouverte.');
        }
        final watchedAt = DateTime.tryParse(entry.viewingDate ?? '');
        final item = _findCollectionItem();
        if (item == null) {
          await _add(
            title: entry.title,
            posterPath: entry.posterPath,
            watchedAt: watchedAt,
            watched: true,
          );
        }
        _requireActive();
        // An idempotent server create may return an existing watchlist entry.
        final confirmed = _findCollectionItem();
        if (confirmed == null) {
          throw StateError('Collection non confirmée.');
        }
        if (!confirmed.isDeclaredWatched) {
          await _collection.markWatched(confirmed.id, watchedAt);
        }
        _requireActive();
        if (_findCollectionItem()?.isDeclaredWatched != true) {
          throw StateError('Visionnage non confirmé.');
        }
        // If the history request fails, do not undo the confirmed server transition.
        // The next attempt sees the watched item and does not award XP again.
        _syncWithCollection();
        await _ref
            .read(viewingHistoryProvider('$_contentId:$_contentType').notifier)
            .addEntry(entry.copyWith(contentType: _contentType));
      });

  CollectionItemEntity? _findCollectionItem() {
    if (!_active) return null;
    return _ref
        .read(collectionProvider)
        .items
        .where(
          (item) =>
              item.userId == _ownerId &&
              item.contentId == _contentId &&
              _canonicalType(item.contentType) == _contentType,
        )
        .firstOrNull;
  }
}

final mediaActionsProvider = StateNotifierProvider.family<MediaActionsNotifier,
    MediaActionsState, String>(
  (ref, compositeKey) {
    final parts = compositeKey.split(':');
    final contentId = parts[0];
    final contentType = _canonicalType(parts.length > 1 ? parts[1] : 'movie');
    final owner = ref.watch(authProvider.select((state) => state.user?.id));
    final notifier = MediaActionsNotifier(ref, contentId, contentType, owner);
    ref.listen(collectionProvider, (_, __) => notifier._syncWithCollection());
    return notifier;
  },
);
