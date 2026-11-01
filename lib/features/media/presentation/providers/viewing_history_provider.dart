import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/datasources/remote/backend_api_service.dart';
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

class ViewingHistoryNotifier extends StateNotifier<ViewingHistoryState> {
  ViewingHistoryNotifier(this._api, this._contentId, this._contentType)
      : super(const ViewingHistoryState()) {
    load();
  }

  final BackendApiService _api;
  final String _contentId;
  final String _contentType;

  Future<void> load() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final res = await _api.getViewingHistory(
        contentId: _contentId,
        contentType: _contentType,
      );
      final dynamic rawData = res.data;
      final dataList = rawData is List<dynamic> ? rawData : <dynamic>[];
      final data = dataList
          .whereType<Map<String, dynamic>>()
          .map(ViewingHistoryEntryModel.fromJson)
          .toList()
        ..sort((a, b) {
          final ad = a.createdAt;
          final bd = b.createdAt;
          if (ad == null && bd == null) return 0;
          if (ad == null) return 1;
          if (bd == null) return -1;
          return bd.compareTo(ad);
        });
      state = state.copyWith(entries: data, isLoading: false);
    } catch (e) {
      if (kDebugMode) print('[ViewingHistory] load failed: $e');
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> addEntry(ViewingHistoryEntryModel entry) async {
    try {
      await _api.addViewingHistory(entry.toJson());
      await load();
    } catch (e) {
      if (kDebugMode) print('[ViewingHistory] add failed: $e');
      state = state.copyWith(error: e.toString());
      rethrow;
    }
  }

  Future<void> updateEntry(ViewingHistoryEntryModel entry) async {
    try {
      await _api.updateViewingHistory(entry.id, entry.toJson());
      await load();
    } catch (e) {
      if (kDebugMode) print('[ViewingHistory] update failed: $e');
      state = state.copyWith(error: e.toString());
      rethrow;
    }
  }

  Future<void> deleteEntry(String entryId) async {
    try {
      await _api.deleteViewingHistory(entryId);
      await load();
    } catch (e) {
      if (kDebugMode) print('[ViewingHistory] delete failed: $e');
      state = state.copyWith(error: e.toString());
      rethrow;
    }
  }
}

final viewingHistoryProvider = StateNotifierProvider.family<
    ViewingHistoryNotifier, ViewingHistoryState, String>(
  (ref, compositeKey) {
    final parts = compositeKey.split(':');
    final contentId = parts[0];
    final contentType = parts.length > 1 ? parts[1] : 'movie';
    return ViewingHistoryNotifier(BackendApiService(), contentId, contentType);
  },
);
