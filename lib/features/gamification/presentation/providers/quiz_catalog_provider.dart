import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/services/gamification_engine.dart';

/// One catalog entry as returned by `GET /api/v1/quiz/available`.
typedef QuizEntry = Map<String, dynamic>;

/// One completed attempt as returned by `GET /api/v1/quiz/history`.
typedef QuizAttempt = Map<String, dynamic>;

class QuizCatalog {
  const QuizCatalog({required this.quizzes, required this.attempts});

  final List<QuizEntry> quizzes;
  final List<QuizAttempt> attempts;

  /// Best score percent for a quiz, `null` when never attempted.
  int? bestScoreFor(String quizId) {
    int? best;
    for (final attempt in attempts) {
      if (attempt['quiz_id'] == quizId) {
        final score = (attempt['score'] as num?)?.toInt() ?? 0;
        if (best == null || score > best) best = score;
      }
    }
    return best;
  }

  /// Quiz matching a media entry point: by `content_id` or by TMDB id.
  QuizEntry? quizForContent(String contentId, {int? tmdbId}) {
    for (final quiz in quizzes) {
      if (quiz['content_id'] == contentId) return quiz;
    }
    if (tmdbId != null) {
      for (final quiz in quizzes) {
        if (quiz['tmdb_id'] == tmdbId) return quiz;
      }
    }
    return null;
  }
}

/// Quiz catalog + the current user's attempt history. Refreshed on demand.
final quizCatalogProvider =
    AsyncNotifierProvider<QuizCatalogNotifier, QuizCatalog>(
        QuizCatalogNotifier.new);

class QuizCatalogNotifier extends AsyncNotifier<QuizCatalog> {
  final GamificationEngine _engine = GamificationEngine();

  @override
  Future<QuizCatalog> build() => _load();

  Future<QuizCatalog> _load() async {
    final results = await Future.wait([
      _engine.getAvailableQuizzes(),
      _engine.getQuizHistory(),
    ]);
    return QuizCatalog(
      quizzes: results[0],
      attempts: results[1],
    );
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(_load);
  }
}
