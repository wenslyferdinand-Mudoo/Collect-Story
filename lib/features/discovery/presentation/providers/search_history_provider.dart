import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final searchHistoryProvider =
    StateNotifierProvider<SearchHistoryNotifier, List<String>>((ref) {
  return SearchHistoryNotifier();
});

final trendingSearchesProvider = Provider<List<String>>(
  (ref) => [
    'Marvel',
    'Stranger Things',
    'One Piece',
    'Attack on Titan',
    'Inception',
    'The Last of Us',
    'Dune',
    'Demon Slayer',
  ],
);

class SearchHistoryNotifier extends StateNotifier<List<String>> {
  SearchHistoryNotifier() : super([]) {
    _load();
  }

  static const _key = 'search_history_v1';
  static const _maxItems = 20;

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_key) ?? [];
      state = raw.where((s) => s.trim().isNotEmpty).toList();
    } catch (e) {
      if (kDebugMode) print('[SearchHistory] load failed: $e');
    }
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, state);
    } catch (e) {
      if (kDebugMode) print('[SearchHistory] save failed: $e');
    }
  }

  void add(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    final next = [
      trimmed,
      ...state.where((s) => s.toLowerCase() != trimmed.toLowerCase()),
    ].take(_maxItems).toList();
    state = next;
    _save();
  }

  void remove(String query) {
    state = state.where((s) => s != query).toList();
    _save();
  }

  void clear() {
    state = [];
    _save();
  }
}
