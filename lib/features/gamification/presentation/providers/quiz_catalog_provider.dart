import 'dart:async';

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
  const QuizCatalog({required this.quizzes, required this.attempts});

  final List<QuizEntry> quizzes;
  final List<QuizAttempt> attempts;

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
    final type = canonicalQuizType(contentType);
    final matches = quizzes.where((quiz) {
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

  List<Map<String, dynamic>> _verified(
    Map<String, dynamic>? data,
    int? status,
    String key,
  ) {
    if (status != 200 ||
        data == null ||
        data['userId'] != _ownerId ||
        data[key] is! List ||
        (data[key] as List).any((item) => item is! Map)) {
      throw StateError('Catalogue non confirmé pour ce compte.');
    }
    return List<Map<String, dynamic>>.from(
      (data[key] as List).map((item) => Map<String, dynamic>.from(item as Map)),
    );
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
        _api.getAvailableQuizzes(),
        _api.getQuizHistory(),
      ]);
      final catalog = QuizCatalog(
        quizzes:
            _verified(responses[0].data, responses[0].statusCode, 'quizzes'),
        attempts:
            _verified(responses[1].data, responses[1].statusCode, 'attempts'),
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
