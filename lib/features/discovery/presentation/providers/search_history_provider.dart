import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../auth/presentation/providers/auth_provider.dart';

final searchHistoryProvider =
    StateNotifierProvider<SearchHistoryNotifier, List<String>>((ref) {
  final owner = ref.watch(
    authProvider.select((auth) => auth.isAuthenticated ? auth.user?.id : null),
  );
  return SearchHistoryNotifier(
    ownerId: owner,
    isCurrentOwner: () {
      final auth = ref.read(authProvider);
      return auth.isAuthenticated && auth.user?.id == owner;
    },
  );
});

// Editorial search ideas, not user activity or measured popularity.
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
  SearchHistoryNotifier({
    required String? ownerId,
    bool Function()? isCurrentOwner,
  })  : _ownerId = ownerId,
        _isCurrentOwner = isCurrentOwner,
        super([]) {
    ready = _load();
    _tail = ready.then((_) {});
  }

  final String? _ownerId;
  final bool Function()? _isCurrentOwner;
  late final Future<bool> ready;
  late Future<void> _tail;
  static const _maxItems = 20;
  // Never auto-import the unowned search_history_v1 value. Keep it intact.
  String get _key => 'search_history_v2:$_ownerId';
  bool get _active =>
      mounted &&
      (_ownerId?.isNotEmpty ?? false) &&
      (_isCurrentOwner?.call() ?? true);

  Future<bool> _load() async {
    if (!_active) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!_active) return false;
      final raw = prefs.getStringList(_key) ?? [];
      state = raw.where((s) => s.trim().isNotEmpty).take(_maxItems).toList();
      return true;
    } catch (_) {
      return false;
    }
  }

  // Serialize operations behind initial hydration so a late load cannot
  // resurrect history after clear or overwrite a newly added search.
  Future<bool> _change(List<String> Function(List<String>) update) {
    final operation = _tail.then((_) async {
      if (!_active || !await ready) return false;
      try {
        final prefs = await SharedPreferences.getInstance();
        if (!_active) return false;
        final next = update(state);
        final saved = await prefs.setStringList(_key, next);
        if (!saved || !_active) return false;
        state = List.unmodifiable(next);
        return true;
      } catch (_) {
        return false;
      }
    });
    _tail = operation.then((_) {});
    return operation;
  }

  Future<bool> add(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return Future.value(false);
    return _change(
      (previous) => [
        trimmed,
        ...previous.where((s) => s.toLowerCase() != trimmed.toLowerCase()),
      ].take(_maxItems).toList(),
    );
  }

  Future<bool> remove(String query) =>
      _change((previous) => previous.where((s) => s != query).toList());

  Future<bool> clear() => _change((_) => []);
}
