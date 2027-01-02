import 'dart:convert';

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
  });

  final List<ViewingHistoryEntryModel> entries;
  final bool isLoading;
  final String? error;

  ViewingHistoryState copyWith({
    List<ViewingHistoryEntryModel>? entries,
    bool? isLoading,
    String? error,
  }) =>
      ViewingHistoryState(
        entries: entries ?? this.entries,
        isLoading: isLoading ?? this.isLoading,
        error: error,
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
        if (a.createdAt == null && b.createdAt == null) return 0;
        if (a.createdAt == null) return 1;
        if (b.createdAt == null) return -1;
        return b.createdAt!.compareTo(a.createdAt!);
      });
    return List.unmodifiable(sorted.take(100));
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
      if (res.statusCode != 200 || res.data == null) {
        throw StateError('Historique non confirmé.');
      }
      final entries = res.data!.map((row) => _entry(row)).toList();
      if (entries.map((item) => item.id).toSet().length != entries.length) {
        throw StateError('Historique ambigu.');
      }
      _hasCompleteRead = true;
      state = state.copyWith(entries: _ordered(entries), isLoading: false);
    } catch (_) {
      if (_active && epoch == _readEpoch) {
        state =
            state.copyWith(isLoading: false, error: 'Historique indisponible.');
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
