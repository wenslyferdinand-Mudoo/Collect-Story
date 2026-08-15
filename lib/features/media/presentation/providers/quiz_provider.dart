import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/services/firestore_instance.dart';

import '../../../../data/services/gamification_engine.dart';
import '../../../../features/auth/presentation/providers/auth_provider.dart';

/// Quiz question generated from content metadata.
class QuizQuestion {
  const QuizQuestion({
    required this.question,
    required this.options,
    required this.correctIndex,
  });
  final String question;
  final List<String> options;
  final int correctIndex;
}

/// State for the quiz system.
class QuizState {
  const QuizState({
    this.questions = const [],
    this.currentQuestion = 0,
    this.score = 0,
    this.attempts = 0,
    this.bestScore = 0,
    this.isComplete = false,
    this.isLoading = false,
    this.error,
  });

  final List<QuizQuestion> questions;
  final int currentQuestion;
  final int score;
  final int attempts;
  final int bestScore;
  final bool isComplete;
  final bool isLoading;
  final String? error;

  QuizState copyWith({
    List<QuizQuestion>? questions,
    int? currentQuestion,
    int? score,
    int? attempts,
    int? bestScore,
    bool? isComplete,
    bool? isLoading,
    String? error,
  }) =>
      QuizState(
        questions: questions ?? this.questions,
        currentQuestion: currentQuestion ?? this.currentQuestion,
        score: score ?? this.score,
        attempts: attempts ?? this.attempts,
        bestScore: bestScore ?? this.bestScore,
        isComplete: isComplete ?? this.isComplete,
        isLoading: isLoading ?? this.isLoading,
        error: error,
      );
}

/// Generates quiz questions from content details and persists
/// attempts/score/bestScore to Firestore.
class QuizNotifier extends StateNotifier<QuizState> {
  QuizNotifier(
    this._ref,
    this._contentId,
    this._contentType,
    this._title,
    this._releaseYear,
  ) : super(const QuizState()) {
    _generateQuestions();
    _loadFromFirestore();
  }

  final Ref _ref;
  final String _contentId;
  final String _contentType;
  final String _title;
  final int? _releaseYear;

  final FirebaseFirestore _firestore = firestoreInstance;

  String? get _uid => _ref.read(authProvider).user?.id;

  void _generateQuestions() {
    final questions = <QuizQuestion>[];

    // Q1: Release year
    if (_releaseYear != null) {
      final wrongYears = <int>{};
      final rng = DateTime.now().millisecondsSinceEpoch;
      for (var i = 0; wrongYears.length < 3; i++) {
        final offset = ((rng + i * 7) % 11) - 5;
        final year = _releaseYear! + offset;
        if (year != _releaseYear && year > 1900 && year <= DateTime.now().year) {
          wrongYears.add(year);
        }
      }
      final options = [...wrongYears, _releaseYear!]..sort();
      questions.add(QuizQuestion(
        question: 'En quelle année est sorti « $_title » ?',
        options: options.map((y) => y.toString()).toList(),
        correctIndex: options.indexOf(_releaseYear!),
      ));
    }

    // Q2: Content type
    final typeMap = {
      'movie': 'Film',
      'tv': 'Série',
      'anime': 'Anime',
      'manga': 'Manga',
      'comic': 'Comic',
    };
    final correctType = typeMap[_contentType] ?? 'Film';
    final wrongTypes = typeMap.values.where((t) => t != correctType).take(3).toList();
    final typeOptions = [...wrongTypes, correctType]..sort();
    questions.add(QuizQuestion(
      question: 'Quel type de contenu est « $_title » ?',
      options: typeOptions,
      correctIndex: typeOptions.indexOf(correctType),
    ));

    // Q3: Title recognition
    final titleOptions = [_title, 'Titre inconnu', 'Autre nom', 'Sans titre']..sort();
    questions.add(QuizQuestion(
      question: 'Comment s\'appelle ce contenu ?',
      options: titleOptions,
      correctIndex: titleOptions.indexOf(_title),
    ));

    state = state.copyWith(questions: questions);
  }

  Future<void> _loadFromFirestore() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      final doc = await _firestore
          .collection('users')
          .doc(uid)
          .collection('quizzes')
          .doc('${_contentType}_$_contentId')
          .get();
      if (doc.exists) {
        final data = doc.data()!;
        state = state.copyWith(
          attempts: (data['attempts'] as num?)?.toInt() ?? 0,
          bestScore: (data['bestScore'] as num?)?.toInt() ?? 0,
        );
      }
    } catch (e) {
      if (kDebugMode) print('[Quiz] load failed: $e');
    }
  }

  void answerQuestion(int selectedIndex) {
    if (state.isComplete) return;
    final q = state.questions[state.currentQuestion];
    if (selectedIndex == q.correctIndex) {
      state = state.copyWith(score: state.score + 1);
    }
    if (state.currentQuestion + 1 < state.questions.length) {
      state = state.copyWith(currentQuestion: state.currentQuestion + 1);
    } else {
      state = state.copyWith(
        isComplete: true,
        attempts: state.attempts + 1,
      );
      _persistResult();
    }
  }

  Future<void> _persistResult() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      final ref = _firestore
          .collection('users')
          .doc(uid)
          .collection('quizzes')
          .doc('${_contentType}_$_contentId');
      final newBest = state.score > state.bestScore ? state.score : state.bestScore;
      await ref.set({
        'contentId': _contentId,
        'contentType': _contentType,
        'title': _title,
        'attempts': state.attempts,
        'lastScore': state.score,
        'bestScore': newBest,
        'totalQuestions': state.questions.length,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      state = state.copyWith(bestScore: newBest);

      // Award XP and badges via the gamification engine.
      final engine = GamificationEngine();
      await engine.onQuizCompleted(
        uid: uid,
        correctAnswers: state.score,
        totalQuestions: state.questions.length,
      );
    } catch (e) {
      if (kDebugMode) print('[Quiz] persist failed: $e');
    }
  }

  void reset() {
    state = QuizState(
      questions: state.questions,
      attempts: state.attempts,
      bestScore: state.bestScore,
    );
  }
}

final quizProvider = StateNotifierProvider.family<
    QuizNotifier, QuizState, String>(
  (ref, compositeKey) {
    final parts = compositeKey.split('|');
    return QuizNotifier(
      ref,
      parts[0],
      parts.length > 1 ? parts[1] : 'movie',
      parts.length > 2 ? parts[2] : '',
      parts.length > 3 ? int.tryParse(parts[3]) : null,
    );
  },
);
