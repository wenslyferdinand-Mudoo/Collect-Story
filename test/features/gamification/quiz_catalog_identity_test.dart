import 'dart:async';

import 'package:collect_story/core/network/dio_client.dart';
import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:collect_story/features/gamification/presentation/providers/quiz_catalog_provider.dart';
import 'package:collect_story/features/gamification/presentation/screens/quiz_screen.dart';
import 'package:collect_story/presentation/providers/gamification_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repo extends Fake implements AuthRepositoryImpl {
  @override
  Stream<UserEntity?> get authStateChanges => const Stream.empty();
}

class _Auth extends AuthNotifier {
  _Auth() : super(_Repo()) {
    select('a');
  }
  void select(String id) {
    state = AuthState.authenticated(
      UserEntity(
        id: id,
        email: 'synthetic@example.invalid',
        createdAt: DateTime.utc(2027),
      ),
    );
  }
}

Response<Map<String, dynamic>> _response(Map<String, dynamic> data) => Response(
      requestOptions: RequestOptions(path: '/quiz'),
      statusCode: 200,
      data: data,
    );

class _Api extends Fake implements BackendApiService {
  _Api(this.owner);
  final String owner;
  final details = Completer<Response<Map<String, dynamic>>>();
  final submission = Completer<Response<Map<String, dynamic>>>();
  int submitCalls = 0;
  List<int>? submittedAnswers;
  @override
  Future<Response<Map<String, dynamic>>> getQuizDetails(String quizId) =>
      details.future;
  @override
  Future<Response<Map<String, dynamic>>> submitQuiz(
      {required String quizId,
      required List<int> answers,
      required int timeTaken,}) {
    submitCalls++;
    submittedAnswers = List.of(answers);
    return submission.future;
  }

  final history = <Completer<Response<Map<String, dynamic>>>>[];
  @override
  Future<Response<Map<String, dynamic>>> getAvailableQuizzes(
          {int limit = 50, String? cursor,}) async =>
      _response({
        'userId': owner,
        'quizzes': [],
        'has_more': false,
        'next_cursor': null,
      });
  @override
  Future<Response<Map<String, dynamic>>> getQuizHistory(
      {int limit = 50, String? cursor,}) {
    final pending = Completer<Response<Map<String, dynamic>>>();
    history.add(pending);
    return pending.future;
  }
}

class _Progress extends GamificationNotifier {
  _Progress() : super(_Api('a'), ownerId: 'a');
  @override
  Future<void> refresh() async {}
}

class _PagedApi extends Fake implements BackendApiService {
  final cursors = <String?>[];
  bool endless = false;
  @override
  Future<Response<Map<String, dynamic>>> getAvailableQuizzes(
      {int limit = 50, String? cursor,}) async {
    cursors.add(cursor);
    final index = cursor == null ? 0 : int.parse(cursor.substring(1)) + 1;
    final id = 'q$index';
    final more = endless || index == 0;
    return _response({
      'userId': 'a',
      'quizzes': [
        {'id': id, 'content_id': '$index', 'content_type': 'movie'},
      ],
      'has_more': more,
      'next_cursor': more ? id : null,
    });
  }

  @override
  Future<Response<Map<String, dynamic>>> getQuizHistory(
          {int limit = 50, String? cursor,}) async =>
      _response({
        'userId': 'a',
        'attempts': [],
        'has_more': false,
        'next_cursor': null,
      });
}

void main() {
  test('catalog follows cursor and explicitly marks bounded partial result',
      () async {
    final api = _PagedApi();
    final notifier =
        QuizCatalogNotifier(api, ownerId: 'a', isCurrentOwner: () => true);
    addTearDown(notifier.dispose);
    await notifier.refresh();
    final result = notifier.state.valueOrNull!;
    expect(result.quizzesComplete, isTrue);
    expect(result.quizzes.map((q) => q['id']), ['q0', 'q1']);
    expect(api.cursors, [null, 'q0']);
    api.endless = true;
    api.cursors.clear();
    await notifier.refresh();
    final partial = notifier.state.valueOrNull!;
    expect(api.cursors.length, 10);
    expect(partial.quizzesComplete, isFalse);
    expect(partial.quizForContent('0', contentType: 'movie'), isNull);
  });

  testWidgets(
      'quiz drops delayed submission and clears questions on account change',
      (tester) async {
    final auth = _Auth();
    final a = _Api('a');
    final b = _Api('b');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith((ref) => auth),
          quizApiProvider('a').overrideWith((ref) => a),
          quizApiProvider('b').overrideWith((ref) => b),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const QuizScreen(
            contentId: '42',
            contentType: 'movie',
            quiz: {'id': 'q', 'content_id': '42', 'content_type': 'movie'},
          ),
        ),
      ),
    );
    a.details.complete(
      _response({
        'userId': 'a',
        'id': 'q',
        'content_id': '42',
        'content_type': 'movie',
        'title': 'Private quiz',
        'total_questions': 1,
        'questions': [
          {
            'question': 'Synthetic question',
            'options': ['A', 'B'],
          }
        ],
      }),
    );
    await tester.pump();
    expect(find.text('Synthetic question'), findsOneWidget);
    await tester.tap(find.text('A'));
    await tester.pump();
    await tester.tap(find.text('Valider mes réponses'));
    await tester.pump();
    expect(a.submitCalls, 1);
    auth.select('b');
    await tester.pump();
    a.submission.complete(_response({
      'userId': 'a',
      'quiz_id': 'q',
      'score': 100,
      'total_questions': 1,
      'correct_answers': 1,
      'xp_earned': 15,
      'already_completed': false,
    }),);
    await tester.pump();
    expect(find.text('Compte modifié. Rouvrez le quiz.'), findsOneWidget);
    expect(find.text('Synthetic question'), findsNothing);
    expect(find.text('100%'), findsNothing);
    expect(b.submitCalls, 0);
    await tester.pumpWidget(const SizedBox());
  });

  for (final light in [false, true]) {
    testWidgets(
        'quiz question and result remain usable at 320dp 2x, light=$light',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final api = _Api('a');
      final auth = _Auth();
      const prompt = 'Dans ce récit fictif, quel personnage traverse le désert '
          'pour retrouver le village perdu et protéger les souvenirs de sa famille ?';
      const first = 'Le voyageur qui garde le carnet de son père';
      const second = 'La gardienne de la bibliothèque ancienne';
      await tester.pumpWidget(ProviderScope(
          overrides: [
            authProvider.overrideWith((ref) => auth),
            quizApiProvider('a').overrideWithValue(api),
            gamificationProvider.overrideWith((ref) => _Progress()),
          ],
          child: MaterialApp(
            theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(2)),
              child: child!,
            ),
            home: const QuizScreen(
                contentId: '42',
                contentType: 'movie',
                quiz: {'id': 'q', 'content_id': '42', 'content_type': 'movie'},),
          ),),);
      api.details.complete(_response({
        'userId': 'a',
        'id': 'q',
        'content_id': '42',
        'content_type': 'movie',
        'title': 'Un très long titre de quiz fictif',
        'total_questions': 1,
        'questions': [
          {
            'question': prompt,
            'difficulty': 'intermédiaire',
            'options': [first, second],
          }
        ],
      }),);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'question layout');
      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(find.text(first), 120, scrollable: list);
      await Scrollable.ensureVisible(tester.element(find.text(first)),
          alignment: .5,);
      await tester.pump();
      await tester.tap(find.text(first));
      await tester.pump(const Duration(milliseconds: 200));
      final submit = find.text('Valider mes réponses');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pump();
      expect(api.submittedAnswers, [0]);
      await tester.scrollUntilVisible(find.text(second), 120, scrollable: list);
      await Scrollable.ensureVisible(tester.element(find.text(second)),
          alignment: .5,);
      await tester.pump();
      await tester.tap(find.text(second));
      await tester.pump();
      api.submission.complete(_response({
        'userId': 'a',
        'quiz_id': 'q',
        'score': 100,
        'total_questions': 1,
        'correct_answers': 1,
        'xp_earned': 15,
        'already_completed': false,
        'time_taken': 1,
        'max_combo': 1,
        'new_badges': [],
        'badge_status': light ? 'confirmed' : 'reconciliation_required',
        'leveled_up': false,
        'question_results': [
          {
            'index': 0,
            'correct': true,
            'correct_answer': 0,
            'explanation': 'Une explication confirmée.',
          }
        ],
      }),);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'result layout');
      expect(find.text('100%'), findsOneWidget);
      expect(
        find.text('Score enregistré. Badges en attente de vérification.'),
        light ? findsNothing : findsOneWidget,
      );
      expect(find.text('Impossible de confirmer le résultat du quiz.'),
          findsNothing,);
      await tester.scrollUntilVisible(find.text('+15 XP'), 150,
          scrollable: find.byType(Scrollable).first,);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(find.text('Terminer'), 150,
          scrollable: find.byType(Scrollable).first,);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('owner change rejects late history and wrong-owner results', () async {
    final auth = _Auth();
    final a = _Api('a');
    final b = _Api('b');
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith((ref) => auth),
        quizApiProvider('a').overrideWith((ref) => a),
        quizApiProvider('b').overrideWith((ref) => b),
      ],
    );
    addTearDown(container.dispose);
    container.read(quizCatalogProvider);
    a.history[0].complete(
      _response({
        'userId': 'a',
        'has_more': false,
        'next_cursor': null,
        'attempts': [
          {'quiz_id': 'q', 'score': 100},
        ],
      }),
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(quizCatalogProvider).valueOrNull?.bestScoreFor('q'),
      100,
    );
    final old = container.read(quizCatalogProvider.notifier).refresh();
    auth.select('b');
    expect(container.read(quizCatalogProvider).valueOrNull, isNull);
    b.history[0].complete(
      _response({
        'userId': 'b',
        'has_more': false,
        'next_cursor': null,
        'attempts': [
          {'quiz_id': 'q', 'score': 25},
        ],
      }),
    );
    await Future<void>.delayed(Duration.zero);
    a.history[1].complete(
      _response({
        'userId': 'a',
        'has_more': false,
        'next_cursor': null,
        'attempts': [
          {'quiz_id': 'q', 'score': 99},
        ],
      }),
    );
    await old;
    expect(
      container.read(quizCatalogProvider).valueOrNull?.bestScoreFor('q'),
      25,
    );
    final wrong = container.read(quizCatalogProvider.notifier).refresh();
    b.history[1].complete(
      _response({
        'userId': 'a',
        'has_more': false,
        'next_cursor': null,
        'attempts': [
          {'quiz_id': 'q', 'score': 100},
        ],
      }),
    );
    await wrong;
    expect(container.read(quizCatalogProvider).hasError, isTrue);
    expect(container.read(quizCatalogProvider).valueOrNull, isNull);
  });

  test('quiz for a reused numeric content ID must not select the wrong type',
      () {
    const catalog = QuizCatalog(
      quizzes: [
        {'id': 'movie-quiz', 'content_id': '42', 'content_type': 'movie'},
        {'id': 'tv-quiz', 'content_id': '42', 'content_type': 'tv'},
      ],
      attempts: [],
    );
    // Existing untyped matching is unsafe on colliding IDs.
    expect(catalog.quizForContent('42', tmdbId: 42), isNull);
    expect(
      catalog.quizForContent('42', contentType: 'series', tmdbId: 42)?['id'],
      'tv-quiz',
    );
    expect(
      catalog.quizForContent('42', contentType: 'anime', tmdbId: 42),
      isNull,
    );
  });
  test('quiz requests carry the account binding on reads and submissions',
      () async {
    final dio = Dio();
    final calls = <RequestOptions>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          calls.add(options);
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: <String, dynamic>{},
            ),
          );
        },
      ),
    );
    final api = BackendApiService(dio: dio, expectedFirebaseUid: 'owner-a');
    await api.getAvailableQuizzes();
    await api.getQuizHistory();
    await api.getQuizDetails('q');
    await api.submitQuiz(quizId: 'q', answers: [0], timeTaken: 1);
    expect(
      calls.map((c) => c.extra[DioClient.expectedFirebaseUidKey]),
      everyElement('owner-a'),
    );
  });
}
