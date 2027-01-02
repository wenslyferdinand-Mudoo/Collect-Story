import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/datasources/remote/backend_api_service.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

typedef QuizEntry = Map<String, dynamic>;
typedef QuizAttempt = Map<String, dynamic>;

String? canonicalQuizType(Object? type) {
  if (type is! String || type.isEmpty) return null;
  return type == 'series' ? 'tv' : type;
}

class QuizCatalog {
  const QuizCatalog({required this.quizzes, required this.attempts,
    this.quizzesComplete = true, this.attemptsComplete = true,
  });

  final List<QuizEntry> quizzes;
  final List<QuizAttempt> attempts;
  final bool quizzesComplete;
  final bool attemptsComplete;
  bool get hasConfirmedScores => attemptsComplete && attempts.every((item) =>
      item['score'] is int && (item['score'] as int) >= 0 && (item['score'] as int) <= 100,);
  bool get hasConfirmedXp => attemptsComplete && attempts.every((item) =>
      item['xp_earned'] is int && (item['xp_earned'] as int) >= 0,);

  int? bestScoreFor(String quizId) {
    int? best;
    for (final attempt in attempts) {
      final score = attempt['score'];
      if (attempt['quiz_id'] == quizId &&
          score is int &&
          score >= 0 &&
          score <= 100) {
        if (best == null || score > best) best = score;
      }
    }
    return best;
  }

  QuizEntry? quizForContent(String contentId,
      {String? contentType, int? tmdbId,}) {
    if (!quizzesComplete) return null;
    final type = canonicalQuizType(contentType);
    final matches = quizzes.where((quiz) {
      if (quiz['available'] == false) return false;
      final quizType = canonicalQuizType(quiz['content_type']);
      if (type != null && type != quizType) return false;
      if (quiz['content_id'] == contentId) return true;
      return tmdbId != null &&
          (quizType == 'movie' || quizType == 'tv') &&
          quiz['tmdb_id'] == tmdbId;
    }).toList(growable: false);
    return matches.length == 1 ? matches.single : null;
  }
}

final quizApiProvider = Provider.family<BackendApiService, String>(
  (ref, uid) => BackendApiService(expectedFirebaseUid: uid),
);

final quizCatalogProvider =
    StateNotifierProvider<QuizCatalogNotifier, AsyncValue<QuizCatalog>>((ref) {
  final owner = ref.watch(authProvider.select((auth) => auth.user?.id));
  final notifier = QuizCatalogNotifier(
    ref.watch(quizApiProvider(owner ?? '')),
    ownerId: owner,
    isCurrentOwner: () => ref.read(authProvider).user?.id == owner,
  );
  if (owner != null) unawaited(notifier.refresh());
  return notifier;
});

class QuizCatalogNotifier extends StateNotifier<AsyncValue<QuizCatalog>> {
  QuizCatalogNotifier(
    this._api, {
    required String? ownerId,
    required bool Function() isCurrentOwner,
  })  : _ownerId = ownerId,
        _isCurrentOwner = isCurrentOwner,
        super(ownerId == null
            ? AsyncError(StateError('Connexion requise.'), StackTrace.current)
            : const AsyncLoading(),);

  final BackendApiService _api;
  final String? _ownerId;
  final bool Function() _isCurrentOwner;
  int _epoch = 0;
  Future<QuizCatalog?>? _pending;
  bool get _active => mounted && _ownerId != null && _isCurrentOwner();

  static const _pageSize = 50;
  static const _maximumPages = 10;

  Future<(List<Map<String,dynamic>>, bool)> _pages(
    int epoch, String key, String identityKey,
    Future<Response<Map<String,dynamic>>> Function({int limit, String? cursor}) fetch,
  ) async {
    String? cursor;
    final seen = <String>{};
    final rows = <Map<String,dynamic>>[];
    for (var page = 0; page < _maximumPages; page++) {
      if (!_active || _epoch != epoch) throw StateError('Compte modifié.');
      final response = await fetch(limit: _pageSize, cursor: cursor);
      if (!_active || _epoch != epoch) throw StateError('Compte modifié.');
      final data = response.data;
      if (response.statusCode != 200 || data == null || data['userId'] != _ownerId ||
          data[key] is! List || (data[key] as List).length > _pageSize ||
          data['has_more'] is! bool) {
        throw StateError('Catalogue non confirmé pour ce compte.');
      }
      final pageRows = <Map<String,dynamic>>[];
      for (final raw in data[key] as List) {
        if (raw is! Map || raw[identityKey] is! String ||
            (raw[identityKey] as String).isEmpty || !seen.add(raw[identityKey] as String)) {
          throw StateError('Page non confirmée.');
        }
        pageRows.add(Map<String,dynamic>.from(raw));
      }
      rows.addAll(pageRows);
      final next = data['next_cursor'];
      if (data['has_more'] == false) {
        if (next != null) throw StateError('Page non confirmée.');
        return (List<Map<String, dynamic>>.unmodifiable(rows), true);
      }
      if (next is! String || next.isEmpty || next == cursor ||
          pageRows.isEmpty || next != pageRows.last[identityKey]) {
        throw StateError('Page non confirmée.');
      }
      cursor = next;
    }
    return (List<Map<String, dynamic>>.unmodifiable(rows), false);
  }

  Future<QuizCatalog?> load() async {
    if (!_active) return null;
    return state.valueOrNull ?? await (_pending ?? _start());
  }

  Future<QuizCatalog?> _start() {
    final epoch = ++_epoch;
    final pending = _fetch(epoch);
    _pending = pending;
    return pending;
  }

  Future<QuizCatalog?> _fetch(int epoch) async {
    if (!_active) return null;
    try {
      final responses = await Future.wait([
        _pages(epoch, 'quizzes', 'id', _api.getAvailableQuizzes),
        _pages(epoch, 'attempts', 'quiz_id', _api.getQuizHistory),
      ]);
      final catalog = QuizCatalog(
        quizzes: responses[0].$1,
        attempts: responses[1].$1,
        quizzesComplete: responses[0].$2,
        attemptsComplete: responses[1].$2,
      );
      if (!_active || _epoch != epoch) return null;
      state = AsyncData(catalog);
      return catalog;
    } catch (_) {
      if (_active && _epoch == epoch) {
        state = AsyncError(
            StateError('Catalogue indisponible.'), StackTrace.current,);
      }
      return null;
    } finally {
      if (_active && _epoch == epoch) _pending = null;
    }
  }

  Future<void> refresh() async {
    if (_active) await _start();
  }
}
