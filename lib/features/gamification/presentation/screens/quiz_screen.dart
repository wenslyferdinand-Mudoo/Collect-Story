import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/services/gamification_engine.dart';
import '../../../../presentation/providers/gamification_provider.dart';

class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({
    super.key,
    required this.contentId,
  });

  final String contentId;

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  final GamificationEngine _gamification = GamificationEngine();

  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _errorMessage;
  String? _quizId;
  DateTime? _startedAt;
  int _currentQuestion = 0;
  List<Map<String, dynamic>> _questions = [];
  List<int?> _answers = [];
  Map<String, dynamic>? _result;

  @override
  void initState() {
    super.initState();
    _loadQuiz();
  }

  Future<void> _loadQuiz() async {
    if (!_isLoading || _errorMessage != null || _result != null) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
        _result = null;
      });
    }
    try {
      final available = await _gamification.getAvailableQuizzes();
      Map<String, dynamic>? matchingQuiz;
      for (final quiz in available) {
        if (quiz['content_id']?.toString() == widget.contentId) {
          matchingQuiz = quiz;
          break;
        }
      }
      if (matchingQuiz == null) {
        throw StateError('Aucun quiz disponible pour ce contenu.');
      }

      final quizId = matchingQuiz['id']?.toString();
      if (quizId == null || quizId.isEmpty) {
        throw StateError('Identifiant de quiz invalide.');
      }

      final details = await _gamification.getQuizDetails(quizId);
      final rawQuestions = details['questions'];
      if (rawQuestions is! List || rawQuestions.isEmpty) {
        throw StateError('Ce quiz ne contient aucune question.');
      }
      final questions = rawQuestions
          .whereType<Map<dynamic, dynamic>>()
          .map(Map<String, dynamic>.from)
          .toList(growable: false);

      if (!mounted) return;
      setState(() {
        _quizId = quizId;
        _questions = questions;
        _answers = List<int?>.filled(questions.length, null);
        _currentQuestion = 0;
        _startedAt = DateTime.now();
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = error.toString();
      });
    }
  }

  void _selectAnswer(int answerIndex) {
    setState(() {
      _answers[_currentQuestion] = answerIndex;
    });
  }

  Future<void> _nextOrSubmit() async {
    if (_answers[_currentQuestion] == null || _isSubmitting) return;
    if (_currentQuestion < _questions.length - 1) {
      setState(() => _currentQuestion++);
      return;
    }
    await _submitQuiz();
  }

  Future<void> _submitQuiz() async {
    final quizId = _quizId;
    if (quizId == null || _answers.any((answer) => answer == null)) return;

    setState(() => _isSubmitting = true);
    try {
      final answers = _answers.cast<int>();
      final timeTaken = _startedAt == null
          ? 0
          : DateTime.now().difference(_startedAt!).inSeconds;
      final result = await _gamification.onQuizCompleted(
        quizId: quizId,
        answers: answers,
        timeTaken: timeTaken,
      );
      await ref.read(gamificationProvider.notifier).refresh();
      if (!mounted) return;
      setState(() {
        _result = result;
        _isSubmitting = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = 'Impossible de valider le quiz : $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _result == null && _questions.isNotEmpty
              ? 'Quiz ${_currentQuestion + 1}/${_questions.length}'
              : 'Quiz',
        ),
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
              Text(_errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadQuiz,
                child: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }
    if (_result != null) {
      return _buildResult(context);
    }
    if (_questions.isEmpty) {
      return const Center(child: Text('Aucune question disponible.'));
    }

    final question = _questions[_currentQuestion];
    final options = question['options'] is List
        ? List<String>.from(question['options'] as List)
        : <String>[];

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LinearProgressIndicator(
            value: (_currentQuestion + 1) / _questions.length,
          ),
          const SizedBox(height: 24),
          Text(
            question['question']?.toString() ?? '',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView.builder(
              itemCount: options.length,
              itemBuilder: (context, index) => Card(
                child: RadioListTile<int>(
                  value: index,
                  groupValue: _answers[_currentQuestion],
                  onChanged: (value) {
                    if (value != null) _selectAnswer(value);
                  },
                  title: Text(options[index]),
                ),
              ),
            ),
          ),
          ElevatedButton(
            onPressed: _answers[_currentQuestion] == null || _isSubmitting
                ? null
                : _nextOrSubmit,
            child: _isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    _currentQuestion == _questions.length - 1
                        ? 'Valider mes réponses'
                        : 'Question suivante',
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildResult(BuildContext context) {
    final result = _result ?? const <String, dynamic>{};
    final score = result['score'] ?? 0;
    final correct = result['correct_answers'] ?? 0;
    final total = result['total_questions'] ?? _questions.length;
    final xpEarned = result['xp_earned'] ?? 0;
    final newBadges = result['new_badges'] is List
        ? (result['new_badges'] as List).length
        : 0;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Quiz terminé', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 20),
            Text(
              '$score%',
              style: Theme.of(context).textTheme.displayMedium,
            ),
            Text('$correct bonnes réponses sur $total'),
            const SizedBox(height: 16),
            Text('+$xpEarned XP attribués par le serveur'),
            if (newBadges > 0) Text('$newBadges nouveau(x) badge(s)'),
            if (result['leveled_up'] == true)
              const Text('Niveau supérieur atteint !'),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Terminer'),
            ),
          ],
        ),
      ),
    );
  }
}
