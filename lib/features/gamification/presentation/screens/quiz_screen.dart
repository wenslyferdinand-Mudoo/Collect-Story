import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../presentation/providers/gamification_provider.dart';
import '../providers/quiz_catalog_provider.dart';

/// Quiz playthrough — réf. Kotlin `QuizScreen` + `QuizResultView`.
///
/// The correct answers stay server-side: per-question correction is shown
/// only after submission via `question_results` returned by the backend.
class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({
    super.key,
    required this.contentId,
    this.quiz,
    this.contentType,
  });

  final String contentId;
  final String? contentType;

  /// Catalog entry forwarded by the hub (skips the lookup).
  final Map<String, dynamic>? quiz;

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  String? _owner;
  bool _invalidated = false;
  int _loadEpoch = 0;
  bool get _active => mounted && !_invalidated && _owner != null &&
      ref.read(authProvider).user?.id == _owner;

  Timer? _ticker;

  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _errorMessage;
  String? _quizId;
  String _quizTitle = 'Quiz';
  int _elapsedSeconds = 0;
  int _currentQuestion = 0;
  List<Map<String, dynamic>> _questions = [];
  List<int?> _answers = [];
  Map<String, dynamic>? _result;

  @override
  void initState() {
    super.initState();
    _owner = ref.read(authProvider).user?.id;
    _loadQuiz();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _loadQuiz() async {
    if (!_active) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Compte modifié. Rouvrez le quiz.';
      });
      return;
    }
    final epoch = ++_loadEpoch;
    _ticker?.cancel();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _result = null;
      _quizId = null;
      _questions = [];
      _answers = [];
    });
    try {
      var meta = widget.quiz;
      if (meta == null) {
        final catalog = await ref.read(quizCatalogProvider.notifier).load();
        if (!_active || epoch != _loadEpoch) return;
        meta = catalog?.quizForContent(
          widget.contentId,
          contentType: widget.contentType,
          tmdbId: int.tryParse(widget.contentId),
        );
      }
      if (meta == null || (widget.quiz != null && meta['content_id'] != widget.contentId) ||
          (widget.contentType != null &&
           canonicalQuizType(meta['content_type']) != canonicalQuizType(widget.contentType))) {
        throw StateError('Quiz indisponible.');
      }
      final quizId = meta['id'];
      if (quizId is! String || quizId.isEmpty) {
        throw StateError('Quiz indisponible.');
      }

      final response = await ref.read(quizApiProvider(_owner!)).getQuizDetails(quizId);
      if (!_active || epoch != _loadEpoch) return;
      final details = response.data;
      if (response.statusCode != 200 || details == null ||
          details['userId'] != _owner || details['id'] != quizId ||
          details['content_id'] != meta['content_id'] ||
          canonicalQuizType(details['content_type']) != canonicalQuizType(meta['content_type'])) {
        throw StateError('Quiz non confirmé.');
      }
      final rawQuestions = details['questions'];
      if (rawQuestions is! List || rawQuestions.isEmpty ||
          rawQuestions.length > 100 || details['total_questions'] != rawQuestions.length) {
        throw StateError('Quiz indisponible.');
      }
      final questions = <Map<String, dynamic>>[];
      for (final raw in rawQuestions) {
        if (raw is! Map || raw['question'] is! String ||
            (raw['question'] as String).trim().isEmpty ||
            raw['options'] is! List || (raw['options'] as List).isEmpty ||
            (raw['options'] as List).any((option) => option is! String || option.trim().isEmpty)) {
          throw StateError('Quiz indisponible.');
        }
        questions.add(Map<String, dynamic>.from(raw));
      }

      setState(() {
        _quizId = quizId;
        _quizTitle = details['title']?.toString() ?? 'Quiz';
        _questions = questions;
        _answers = List<int?>.filled(questions.length, null);
        _currentQuestion = 0;
        _elapsedSeconds = 0;
        _isLoading = false;
      });
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_active) setState(() => _elapsedSeconds++);
      });
    } catch (_) {
      if (!_active || epoch != _loadEpoch) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Impossible de charger ce quiz.';
      });
    }
  }

  Future<void> _nextOrSubmit() async {
    if (!_active || _answers.isEmpty ||
        _answers[_currentQuestion] == null || _isSubmitting) return;
    if (_currentQuestion < _questions.length - 1) {
      setState(() => _currentQuestion++);
      return;
    }
    await _submitQuiz();
  }

  Future<void> _submitQuiz() async {
    final quizId = _quizId;
    if (!_active || _isSubmitting || quizId == null ||
        _answers.isEmpty || _answers.any((answer) => answer == null)) return;

    setState(() => _isSubmitting = true);
    try {
      final response = await ref.read(quizApiProvider(_owner!)).submitQuiz(
        quizId: quizId,
        answers: List<int>.from(_answers.cast<int>()),
        timeTaken: _elapsedSeconds.clamp(0, 86400),
      );
      if (!_active) return;
      final result = response.data;
      if (response.statusCode != 200 || result == null ||
          result['userId'] != _owner || result['quiz_id'] != quizId ||
          result['score'] is! int || (result['score'] as int) < 0 ||
          (result['score'] as int) > 100 || result['total_questions'] is! int ||
          result['correct_answers'] is! int || result['xp_earned'] is! int ||
          (result['correct_answers'] as int) < 0 ||
          (result['correct_answers'] as int) > (result['total_questions'] as int) ||
          (result['total_questions'] as int) <= 0 ||
          (result['xp_earned'] as int) < 0 ||
          result['already_completed'] is! bool) {
        throw StateError('Résultat non confirmé.');
      }
      if (result['already_completed'] == false) {
        final corrections = result['question_results'];
        if (result['total_questions'] != _questions.length ||
            corrections is! List || corrections.length != _questions.length) {
          throw StateError('Correction non confirmée.');
        }
        for (var i = 0; i < corrections.length; i++) {
          final correction = corrections[i];
          if (correction is! Map || correction['index'] != i ||
              correction['correct'] is! bool || correction['correct_answer'] is! int ||
              (correction['correct_answer'] as int) < 0 ||
              (correction['correct_answer'] as int) >= (_questions[i]['options'] as List).length ||
              correction['correct'] != (_answers[i] == correction['correct_answer'])) {
            throw StateError('Correction non confirmée.');
          }
        }
      }
      _ticker?.cancel();
      unawaited(ref.read(gamificationProvider.notifier).refresh());
      unawaited(ref.read(quizCatalogProvider.notifier).refresh());
      setState(() {
        _result = result;
        _isSubmitting = false;
      });
    } catch (_) {
      if (!_active) return;
      _ticker?.cancel();
      setState(() {
        _isSubmitting = false;
        _errorMessage = 'Impossible de confirmer le résultat du quiz.';
      });
    }
  }

  static String _formatDuration(int seconds) {
    if (seconds < 60) return '${seconds}s';
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m}m ${s.toString().padLeft(2, '0')}s';
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authProvider.select((auth) => auth.user?.id), (_, owner) {
      if (owner != _owner && !_invalidated) {
        _invalidated = true;
        _ticker?.cancel();
        setState(() {
          _isLoading = false;
          _isSubmitting = false;
          _errorMessage = 'Compte modifié. Rouvrez le quiz.';
          _quizTitle = 'Quiz';
          _quizId = null;
          _result = null;
          _questions = [];
          _answers = [];
        });
      }
    });
    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: AppBar(
        backgroundColor: context.palette.background,
        title: Text(_result == null ? _quizTitle : 'Résultat'),
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(color: context.palette.textSecondary),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _invalidated ? null : _loadQuiz,
                child: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }
    if (_result != null) {
      return _QuizResultView(
        questions: _questions,
        answers: _answers,
        result: _result!,
        quizTitle: _quizTitle,
        onReplay: _loadQuiz,
        onOpenCatalog: () => context.go('/quiz'),
        onFinish: () => Navigator.of(context).maybePop(),
      );
    }
    if (_questions.isEmpty) {
      return const Center(child: Text('Aucune question disponible.'));
    }
    return _buildQuestion(context);
  }

  Widget _buildQuestion(BuildContext context) {
    final question = _questions[_currentQuestion];
    final options = question['options'] is List
        ? List<String>.from((question['options'] as List).map((o) => '$o'))
        : <String>[];
    final selected = _answers[_currentQuestion];
    final difficulty = question['difficulty']?.toString() ?? '';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Question ${_currentQuestion + 1}/${_questions.length}',
                style: TextStyle(
                  color: context.palette.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (difficulty.isNotEmpty) _DifficultyChip(difficulty),
              const SizedBox(width: 8),
              Icon(
                Icons.timer_outlined,
                size: 15,
                color: context.palette.textTertiary,
              ),
              const SizedBox(width: 4),
              Text(
                _formatDuration(_elapsedSeconds),
                style: TextStyle(
                  color: context.palette.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: List.generate(
              _questions.length,
              (i) => Expanded(
                child: Container(
                  height: 4,
                  margin: EdgeInsets.only(
                      right: i == _questions.length - 1 ? 0 : 4),
                  decoration: BoxDecoration(
                    color: i <= _currentQuestion
                        ? context.palette.primary
                        : context.palette.backgroundElevated,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Text(
            question['question']?.toString() ?? '',
            style: TextStyle(
              color: context.palette.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 18),
          Expanded(
            child: ListView.separated(
              itemCount: options.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final isSelected = selected == index;
                return GestureDetector(
                  onTap: () =>
                      setState(() => _answers[_currentQuestion] = index),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? context.palette.primary.withValues(alpha: 0.14)
                          : context.palette.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? context.palette.primary
                            : context.palette.border,
                        width: isSelected ? 1.5 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isSelected
                                ? context.palette.primary
                                : Colors.transparent,
                            border: Border.all(
                              color: isSelected
                                  ? context.palette.primary
                                  : context.palette.textTertiary,
                              width: 1.5,
                            ),
                          ),
                          child: isSelected
                              ? const Icon(Icons.check,
                                  size: 14, color: Colors.white)
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            options[index],
                            style: TextStyle(
                              color: isSelected
                                  ? context.palette.textPrimary
                                  : context.palette.textSecondary,
                              fontSize: 15,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: context.palette.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: selected == null || _isSubmitting
                ? null
                : _nextOrSubmit,
            child: _isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : Text(
                    _currentQuestion == _questions.length - 1
                        ? 'Valider mes réponses'
                        : 'Question suivante',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
          ),
        ],
      ),
    );
  }
}

class _DifficultyChip extends StatelessWidget {
  const _DifficultyChip(this.difficulty);

  final String difficulty;

  @override
  Widget build(BuildContext context) {
    final color = switch (difficulty.toLowerCase()) {
      'facile' => context.palette.accentGreen,
      'moyen' || 'intermédiaire' => context.palette.accentGold,
      'difficile' => context.palette.accentOrange,
      'expert' => context.palette.primary,
      _ => context.palette.textTertiary,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        difficulty,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _QuizResultView extends StatelessWidget {
  const _QuizResultView({
    required this.questions,
    required this.answers,
    required this.result,
    required this.quizTitle,
    required this.onReplay,
    required this.onOpenCatalog,
    required this.onFinish,
  });

  final List<Map<String, dynamic>> questions;
  final List<int?> answers;
  final Map<String, dynamic> result;
  final String quizTitle;
  final VoidCallback onReplay;
  final VoidCallback onOpenCatalog;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final previous = result['already_completed'] == true;
    final score = (result['score'] as num?)?.toInt() ?? 0;
    final correct = (result['correct_answers'] as num?)?.toInt() ?? 0;
    final total = (result['total_questions'] as num?)?.toInt() ??
        questions.length;
    final xpEarned = (result['xp_earned'] as num?)?.toInt() ?? 0;
    final timeTaken = (result['time_taken'] as num?)?.toInt() ?? 0;
    final maxCombo = (result['max_combo'] as num?)?.toInt() ?? 0;
    final newBadges = result['new_badges'] is List
        ? result['new_badges'] as List
        : const [];
    final leveledUp = result['leveled_up'] == true;
    final questionResults = result['question_results'] is List
        ? result['question_results'] as List
        : const [];

    final grade = switch (score) {
      100 => 'Score Parfait',
      >= 80 => 'Niveau Expert',
      >= 60 => 'Solide Maîtrise',
      > 0 => 'En progression',
      _ => 'À retenter',
    };
    final ringColor =
        score >= 80 ? context.palette.accentGreen : (score >= 60 ? context.palette.accentGold : context.palette.primary);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: context.palette.surface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Text(
                quizTitle,
                style: TextStyle(
                  color: context.palette.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (previous)
                const Text('Résultat enregistré précédemment. Aucun XP supplémentaire.'),
              const SizedBox(height: 16),
              SizedBox(
                width: 136,
                height: 136,
                child: CustomPaint(
                  painter: _ScoreRingPainter(
                    progress: score / 100,
                    color: ringColor,
                    track: context.palette.backgroundElevated,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$score%',
                          style: TextStyle(
                            color: context.palette.textPrimary,
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          grade,
                          style: TextStyle(
                            color: ringColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  _Kpi(label: 'Réponses', value: '$correct/$total'),
                  if (!previous) _Kpi(
                      label: 'Temps',
                      value: _QuizScreenState._formatDuration(timeTaken)),
                  _Kpi(label: 'Série max', value: 'x$maxCombo'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.palette.surface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Récompenses XP',
                    style: TextStyle(
                      color: context.palette.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    previous ? '$xpEarned XP déjà acquis' : '+$xpEarned XP',
                    style: TextStyle(
                      color: context.palette.accentGold,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              if (newBadges.isNotEmpty) ...[
                Divider(height: 18, color: context.palette.border),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Badge débloqué : '
                    '${newBadges.map((b) => b is Map ? (b['name'] ?? b['id'] ?? b) : b).join(', ')}',
                    style: TextStyle(
                      color: context.palette.accentGreen,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              if (leveledUp)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Passage au niveau supérieur !',
                      style: TextStyle(
                        color: context.palette.accentGold,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (!previous) ...[
        Text(
          'Correction détaillée',
          style: TextStyle(
            color: context.palette.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: context.palette.surface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: List.generate(questions.length, (i) {
              final q = questions[i];
              final picked = answers.length > i ? answers[i] : null;
              final qResult = i < questionResults.length &&
                      questionResults[i] is Map
                  ? questionResults[i] as Map
                  : const {};
              final isCorrect = qResult['correct'] == true;
              final correctIndex = (qResult['correct_answer'] as num?)?.toInt();
              final options = q['options'] is List
                  ? List<String>.from(
                      (q['options'] as List).map((o) => '$o'))
                  : <String>[];
              final correctLabel = correctIndex != null &&
                      correctIndex < options.length
                  ? options[correctIndex]
                  : '';
              final explanation = qResult['explanation'] is String ? qResult['explanation'] as String : '';
              final statusColor =
                  isCorrect ? context.palette.accentGreen : context.palette.primary;

              return Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: statusColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Q${i + 1} • ${q['difficulty'] ?? ''}',
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      q['question']?.toString() ?? '',
                      style: TextStyle(
                        color: context.palette.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (isCorrect)
                      Text(
                        'Réponse : $correctLabel',
                        style: TextStyle(
                          color: context.palette.accentGreen,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      )
                    else ...[
                      Text(
                        'Ta réponse : '
                        '${picked != null && picked < options.length ? options[picked] : 'Aucune'}',
                        style: TextStyle(
                          color: context.palette.primary,
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        'Réponse : $correctLabel',
                        style: TextStyle(
                          color: context.palette.accentGreen,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (explanation.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: context.palette.backgroundElevated,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              isCorrect
                                  ? Icons.lightbulb_outline
                                  : Icons.bookmark_outline,
                              size: 14,
                              color: context.palette.accentGold,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                explanation,
                                style: TextStyle(
                                  color: context.palette.textSecondary,
                                  fontSize: 12,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            }),
          ),
        ),
        ],
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.palette.textPrimary,
                  side: BorderSide(color: context.palette.border),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: onReplay,
                child: const Text('Rejouer'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.palette.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: onOpenCatalog,
                child: const Text('Catalogue',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextButton(onPressed: onFinish, child: const Text('Terminer')),
      ],
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            style: TextStyle(
              color: context.palette.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
                color: context.palette.textTertiary, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _ScoreRingPainter extends CustomPainter {
  const _ScoreRingPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final center = size.center(Offset.zero);
    final radius = (math.min(size.width, size.height) - 16) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    const start = -math.pi / 2;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    paint.color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint);
    final sweep = progress.clamp(0.0, 1.0) * math.pi * 2;
    if (sweep > 0) {
      paint.color = color;
      canvas.drawArc(rect, start, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(_ScoreRingPainter old) =>
      old.progress != progress || old.color != color;
}
