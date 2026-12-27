import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/models/collection_item_model.dart';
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
    this.isLoading = false,
    this.error,
  });

  final bool isInCollection;
  final bool isFavorite;
  final bool isWatchlist;
  final bool isLoading;
  final String? error;

  MediaActionsState copyWith({
    bool? isInCollection,
    bool? isFavorite,
    bool? isWatchlist,
    bool? isLoading,
    String? error,
  }) =>
      MediaActionsState(
        isInCollection: isInCollection ?? this.isInCollection,
        isFavorite: isFavorite ?? this.isFavorite,
        isWatchlist: isWatchlist ?? this.isWatchlist,
        isLoading: isLoading ?? this.isLoading,
        error: error,
      );
}

class MediaActionsNotifier extends StateNotifier<MediaActionsState> {
  MediaActionsNotifier(this._ref, this._contentId, this._contentType)
      : super(const MediaActionsState()) {
    _syncWithCollection();
  }

  final Ref _ref;
  final String _contentId;
  final String _contentType;

  String? get _userId => _ref.read(authProvider).user?.id;

  void _syncWithCollection() {
    final collection = _ref.read(collectionProvider).items;
    final item = collection.firstWhere(
      (i) => i.contentId == _contentId && i.contentType == _contentType,
      orElse: () => CollectionItemModel(
        id: '',
        userId: _userId ?? '',
        contentId: _contentId,
        contentType: _contentType,
      ),
    );
    state = state.copyWith(
      isInCollection: item.id.isNotEmpty,
      isFavorite: item.isFavorite,
      isWatchlist: item.watchlist,
    );
  }

  Future<void> toggleFavorite({String? title, String? posterPath}) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final item = _findCollectionItem();
      if (item == null) {
        await _addToCollection(
          title: title,
          posterPath: posterPath,
          isFavorite: true,
        );
        _syncWithCollection();
        return;
      }
      await _ref.read(collectionProvider.notifier).toggleFavorite(item.id);
      _syncWithCollection();
    } catch (e) {
      if (kDebugMode) print('[MediaActions] toggleFavorite failed: $e');
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> toggleWatchlist({String? title, String? posterPath}) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final item = _findCollectionItem();
      if (item != null) {
        await _ref.read(collectionProvider.notifier).toggleWatchlist(item.id);
      } else {
        await _addToCollection(
          title: title,
          posterPath: posterPath,
          watchlist: true,
        );
      }
      _syncWithCollection();
    } catch (e) {
      if (kDebugMode) print('[MediaActions] toggleWatchlist failed: $e');
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> addToCollection({
    required String title,
    String? posterPath,
    bool watchlist = false,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      await _addToCollection(
        title: title,
        posterPath: posterPath,
        watchlist: watchlist,
      );
      _syncWithCollection();
    } catch (e) {
      if (kDebugMode) print('[MediaActions] addToCollection failed: $e');
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> _addToCollection({
    String? title,
    String? posterPath,
    bool watchlist = false,
    bool isFavorite = false,
  }) async {
    final userId = _userId;
    if (userId == null) throw Exception('User not authenticated');
    final existing = _findCollectionItem();
    if (existing != null) {
      if (watchlist) {
        await _ref
            .read(collectionProvider.notifier)
            .toggleWatchlist(existing.id);
      }
      return;
    }
    await _ref.read(collectionProvider.notifier).addToCollection(
          CollectionItemEntity(
            id: '',
            userId: userId,
            contentId: _contentId,
            contentType: _contentType,
            title: title ?? '',
            posterPath: posterPath,
            watchlist: watchlist,
            isFavorite: isFavorite,
            addedAt: DateTime.now(),
          ),
        );
  }

  Future<void> removeFromCollection() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final item = _findCollectionItem();
      if (item != null) {
        await _ref
            .read(collectionProvider.notifier)
            .removeFromCollection(item.id);
      }
      _syncWithCollection();
    } catch (e) {
      if (kDebugMode) print('[MediaActions] removeFromCollection failed: $e');
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> markAsWatched(ViewingHistoryEntryModel entry) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      await _ref
          .read(viewingHistoryProvider('$_contentId:$_contentType').notifier)
          .addEntry(entry);
      await _addToCollection(
        title: entry.title,
        posterPath: entry.posterPath,
      );
      _syncWithCollection();
    } catch (e) {
      if (kDebugMode) print('[MediaActions] markAsWatched failed: $e');
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  CollectionItemEntity? _findCollectionItem() {
    final collection = _ref.read(collectionProvider).items;
    try {
      return collection.firstWhere(
        (i) => i.contentId == _contentId && i.contentType == _contentType,
      );
    } catch (_) {
      return null;
    }
  }
}

final mediaActionsProvider = StateNotifierProvider.family<MediaActionsNotifier,
    MediaActionsState, String>(
  (ref, compositeKey) {
    final parts = compositeKey.split(':');
    final contentId = parts[0];
    final contentType = parts.length > 1 ? parts[1] : 'movie';
    return MediaActionsNotifier(ref, contentId, contentType);
  },
);
