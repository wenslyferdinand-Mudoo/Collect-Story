import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../data/datasources/remote/backend_api_service.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../models/media_details_model.dart';

class ViewingHistoryState {
  const ViewingHistoryState({
    this.entries = const [],
    this.isLoading = false,
    this.error,
    this.nextCursor,
    this.truncated = false,
  });

  final List<ViewingHistoryEntryModel> entries;
  final bool isLoading;
  final String? error;
  final String? nextCursor;
  final bool truncated;
  bool get canLoadMore => nextCursor != null && entries.length < 500;

  ViewingHistoryState copyWith({
    List<ViewingHistoryEntryModel>? entries,
    bool? isLoading,
    String? error,
  }) =>
      ViewingHistoryState(
        entries: entries ?? this.entries,
        isLoading: isLoading ?? this.isLoading,
        error: error,
        nextCursor: nextCursor,
        truncated: truncated,
      );
}

String _canonical(String type) => type == 'series' ? 'tv' : type;

class ViewingHistoryNotifier extends StateNotifier<ViewingHistoryState> {
  ViewingHistoryNotifier(
    this._api,
    this._contentId,
    String contentType, {
    required String? ownerId,
    bool Function()? isCurrentOwner,
  })  : _contentType = _canonical(contentType),
        _ownerId = ownerId,
        _isCurrentOwner = isCurrentOwner,
        super(const ViewingHistoryState()) {
    load();
  }

  final BackendApiService _api;
  final String _contentId;
  final String _contentType;
  final String? _ownerId;
  final bool Function()? _isCurrentOwner;
  int _readEpoch = 0;
  bool _mutating = false;
  bool _hasCompleteRead = false;
  // Scoped to this account/content instance. Keep a bounded in-memory key
  // only for unconfirmed attempts; never put private viewing notes in storage.
  final Map<String, String> _pendingCreates = {};

  bool get _active =>
      mounted &&
      (_ownerId?.isNotEmpty ?? false) &&
      (_isCurrentOwner?.call() ?? true);

  void _requireActive() {
    if (!_active) throw StateError('Compte modifié ou non connecté.');
  }

  ViewingHistoryEntryModel _entry(Object? value, {String? expectedId}) {
    if (value is! Map<String, dynamic> ||
        value['userId'] != _ownerId ||
        value['contentId'] != _contentId ||
        value['contentType'] is! String ||
        _canonical(value['contentType'] as String) != _contentType ||
        value['id'] is! String ||
        (value['id'] as String).isEmpty ||
        (expectedId != null && value['id'] != expectedId)) {
      throw StateError('Identité historique non confirmée.');
    }
    return ViewingHistoryEntryModel.fromJson(value);
  }

  List<ViewingHistoryEntryModel> _ordered(
    Iterable<ViewingHistoryEntryModel> entries,
  ) {
    final sorted = entries.toList()
      ..sort((a, b) {
        if (a.createdAt == null && b.createdAt == null) {
          return b.id.compareTo(a.id);
        }
        if (a.createdAt == null) return 1;
        if (b.createdAt == null) return -1;
        final date = b.createdAt!.compareTo(a.createdAt!);
        return date == 0 ? b.id.compareTo(a.id) : date;
      });
    return List.unmodifiable(sorted.take(500));
  }

  // Older servers retain the list body but may omit pagination headers.
  // A full-sized legacy page is explicitly incomplete, never an exact total.
  ({List<ViewingHistoryEntryModel> entries, String? cursor, bool truncated})
      _parsePage(Response<List<dynamic>> res, int limit, {String? previous}) {
    if (res.statusCode != 200 || res.data == null || res.data!.length > limit) {
      throw StateError('Historique non confirmé.');
    }
    final entries = res.data!.map((row) => _entry(row)).toList();
    if (entries.map((item) => item.id).toSet().length != entries.length) {
      throw StateError('Historique ambigu.');
    }
    final hasMore = res.headers.value('x-history-has-more');
    final cursor = res.headers.value('x-history-next-cursor');
    if (hasMore == null && previous == null && cursor == null) {
      return (
        entries: entries,
        cursor: null,
        truncated: entries.length == limit
      );
    }
    if (hasMore == 'false' && cursor == null) {
      return (entries: entries, cursor: null, truncated: false);
    }
    if (hasMore == 'true' &&
        entries.length == limit &&
        cursor != null &&
        cursor.isNotEmpty &&
        cursor.length <= 128 &&
        !cursor.contains('/') &&
        cursor != previous &&
        cursor == entries.last.id) {
      return (entries: entries, cursor: cursor, truncated: true);
    }
    throw StateError('Pagination historique non confirmée.');
  }

  Future<void> load() async {
    if (!_active || _mutating) return;
    final epoch = ++_readEpoch;
    state = state.copyWith(isLoading: true);
    try {
      final res = await _api.getViewingHistory(
        contentId: _contentId,
        contentType: _contentType,
      );
      if (!_active || epoch != _readEpoch) return;
      final page = _parsePage(res, 100);
      _hasCompleteRead = !page.truncated;
      state = ViewingHistoryState(
          entries: _ordered(page.entries),
          nextCursor: page.cursor,
          truncated: page.truncated,);
    } catch (_) {
      if (_active && epoch == _readEpoch) {
        state =
            state.copyWith(isLoading: false, error: 'Historique indisponible.');
      }
    }
  }

  Future<void> loadMore() async {
    if (!_active || _mutating || state.isLoading || !state.canLoadMore) return;
    final cursor = state.nextCursor!;
    final epoch = ++_readEpoch;
    final limit = math.min(100, 500 - state.entries.length);
    state = state.copyWith(isLoading: true);
    try {
      final res = await _api.getViewingHistory(
        contentId: _contentId,
        contentType: _contentType,
        limit: limit,
        startAfter: cursor,
      );
      if (!_active || epoch != _readEpoch) return;
      final page = _parsePage(res, limit, previous: cursor);
      final existing = state.entries.map((row) => row.id).toSet();
      if (page.entries.any((row) => existing.contains(row.id))) {
        throw StateError('Historique ambigu.');
      }
      _hasCompleteRead = !page.truncated;
      state = ViewingHistoryState(
          entries: _ordered([...state.entries, ...page.entries]),
          nextCursor: page.cursor,
          truncated: page.truncated,);
    } catch (_) {
      if (_active && epoch == _readEpoch) {
        state = state.copyWith(
            isLoading: false,
            error: 'Suite de l’historique indisponible. Réessayez.',);
      }
    }
  }

  Future<void> _mutate(Future<void> Function() operation) async {
    _requireActive();
    if (_mutating) throw StateError('Une modification est déjà en cours.');
    _mutating = true;
    ++_readEpoch;
    state = state.copyWith(isLoading: true);
    var confirmed = false;
    try {
      await operation();
      _requireActive();
      confirmed = true;
    } catch (_) {
      if (_active) {
        state = state.copyWith(
          error: 'Modification de l’historique non confirmée.',
        );
      }
      rethrow;
    } finally {
      _mutating = false;
      if (_active) {
        state = state.copyWith(isLoading: false, error: state.error);
        if (confirmed && (!_hasCompleteRead || state.entries.length >= 99)) {
          load();
        }
      }
    }
  }

  void _requireContent(ViewingHistoryEntryModel entry) {
    if (entry.contentId != _contentId ||
        _canonical(entry.contentType) != _contentType) {
      throw StateError('Titre de l’historique différent.');
    }
  }

  void _requireExisting(String entryId) {
    if (!state.entries.any((entry) => entry.id == entryId)) {
      throw StateError('Entrée non confirmée.');
    }
  }

  void _upsert(ViewingHistoryEntryModel entry) {
    state = state.copyWith(
      entries: _ordered([
        ...state.entries.where((item) => item.id != entry.id),
        entry,
      ]),
    );
  }

  Future<void> addEntry(ViewingHistoryEntryModel entry) => _mutate(() async {
        _requireContent(entry);
        final payload = entry.copyWith(contentType: _contentType).toJson();
        final fingerprint = jsonEncode(payload);
        if (!_pendingCreates.containsKey(fingerprint) &&
            _pendingCreates.length >= 16) {
          _pendingCreates.remove(_pendingCreates.keys.first);
        }
        final requestId = _pendingCreates.putIfAbsent(
          fingerprint,
          () => const Uuid().v4(),
        );
        try {
          final response = await _api.addViewingHistory({
            ...payload,
            'clientRequestId': requestId,
          });
          _requireActive();
          if (response.statusCode != 200) {
            throw StateError('Création non confirmée.');
          }
          _upsert(_entry(response.data));
          _pendingCreates.remove(fingerprint);
        } on DioException catch (e) {
          // A confirmed conflict is not automatically replayed. Another
          // explicit action may start a new experience; network errors retain the key.
          if (e.response?.statusCode == 409) {
            _pendingCreates.remove(fingerprint);
          }
          rethrow;
        }
      });

  Future<void> updateEntry(ViewingHistoryEntryModel entry) => _mutate(() async {
        _requireContent(entry);
        _requireExisting(entry.id);
        final response = await _api.updateViewingHistory(entry.id, {
          'viewingDate': entry.viewingDate,
          'viewingContext': entry.viewingContext,
          'emotionalReactions': entry.emotionalReactions,
          'personalNote': entry.personalNote,
          'score': entry.score,
          'impactScore': entry.impactScore,
        });
        _requireActive();
        if (response.statusCode != 200) {
          throw StateError('Mise à jour non confirmée.');
        }
        _upsert(_entry(response.data, expectedId: entry.id));
      });

  Future<void> deleteEntry(String entryId) => _mutate(() async {
        _requireExisting(entryId);
        final response = await _api.deleteViewingHistory(entryId);
        _requireActive();
        if (response.statusCode != 200 ||
            response.data?['message'] != 'Entry deleted' ||
            response.data?['entry_id'] != entryId) {
          throw StateError('Suppression non confirmée.');
        }
        state = state.copyWith(
          entries: List.unmodifiable(
            state.entries.where((item) => item.id != entryId),
          ),
        );
      });
  @override
  void dispose() {
    _pendingCreates.clear();
    super.dispose();
  }
}

final viewingHistoryApiProvider = Provider.family<BackendApiService, String>(
  (ref, uid) => BackendApiService(expectedFirebaseUid: uid),
);

final viewingHistoryProvider = StateNotifierProvider.family<
    ViewingHistoryNotifier, ViewingHistoryState, String>(
  (ref, compositeKey) {
    final parts = compositeKey.split(':');
    final contentId = parts[0];
    final contentType = _canonical(parts.length > 1 ? parts[1] : 'movie');
    final owner = ref.watch(authProvider.select((state) => state.user?.id));
    final api = ref.watch(viewingHistoryApiProvider(owner ?? ''));
    return ViewingHistoryNotifier(
      api,
      contentId,
      contentType,
      ownerId: owner,
      isCurrentOwner: () => ref.read(authProvider).user?.id == owner,
    );
  },
);
