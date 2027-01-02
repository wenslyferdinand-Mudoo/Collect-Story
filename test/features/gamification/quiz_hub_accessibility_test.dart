import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/features/gamification/presentation/providers/quiz_catalog_provider.dart';
import 'package:collect_story/features/gamification/presentation/screens/quiz_hub_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _Api extends Fake implements BackendApiService {}

class _Catalog extends QuizCatalogNotifier {
  _Catalog(QuizCatalog catalog)
      : super(_Api(), ownerId: 'qa', isCurrentOwner: () => true) {
    state = AsyncData(catalog);
  }
  @override
  Future<void> refresh() async {}
}

const _quizzes = [
  {
    'id': 'q1',
    'content_id': '42',
    'content_type': 'movie',
    'title': 'Film QA',
    'description': 'Description synthétique',
    'available': true,
    'total_questions': 5,
    'estimated_minutes': 2,
    'category_label': 'Films',
  },
  {
    'id': 'q2',
    'content_id': '55',
    'content_type': 'tv',
    'title': 'Série QA',
    'available': false,
    'category_label': 'Séries',
  },
];

Future<void> _pump(
  WidgetTester tester,
  QuizCatalog catalog, {
  double width = 320,
  double scale = 2,
  bool light = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1000);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, __) => const QuizHubScreen()),
      GoRoute(
        path: '/quiz/:id',
        builder: (_, state) =>
            Scaffold(body: Text('Quiz ouvert ${state.pathParameters['id']}')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [quizCatalogProvider.overrideWith((ref) => _Catalog(catalog))],
      child: MaterialApp.router(
        theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('compact 300dp 2x quiz cards and statistics do not overflow',
      (tester) async {
    await _pump(
      tester,
      const QuizCatalog(
        quizzes: _quizzes,
        attempts: [],
        attemptsComplete: false,
      ),
      width: 300,
    );
    await tester.scrollUntilVisible(find.text('Film QA'), 250);
    expect(tester.takeException(), isNull);
    expect(find.text('Film QA'), findsOneWidget);
    expect(find.text('À confirmer'), findsOneWidget);
  });

  testWidgets(
      'legacy malformed quiz metadata cannot crash or open ambiguous content',
      (tester) async {
    await _pump(
      tester,
      const QuizCatalog(
        quizzes: [
          {
            'id': 'q3',
            'title': 'Ancien quiz',
            'content_id': null,
            'content_type': 3,
            'available': 'yes',
            'total_questions': '5',
            'estimated_minutes': -1,
            'category_label': 4,
            'description': false,
          },
        ],
        attempts: [],
      ),
      width: 390,
      scale: 1,
      light: true,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Ancien quiz'), findsOneWidget);
    expect(find.text('Indisponible'), findsOneWidget);
    await tester.tap(find.text('Ancien quiz'));
    await tester.pumpAndSettle();
    expect(find.text('Quiz Studio'), findsOneWidget);
  });
  testWidgets('filter remains selectable and available quiz routes correctly',
      (tester) async {
    await _pump(
      tester,
      const QuizCatalog(quizzes: _quizzes, attempts: []),
      width: 390,
      scale: 1,
    );
    expect(find.byType(ChoiceChip), findsNWidgets(6));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Séries'));
    await tester.pumpAndSettle();
    expect(find.text('Film QA'), findsNothing);
    expect(find.text('Série QA'), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Séries'))
          .selected,
      isTrue,
    );
    await tester.tap(find.text('Série QA'));
    await tester.pumpAndSettle();
    expect(find.text('Quiz Studio'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Films'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Film QA'));
    await tester.pumpAndSettle();
    expect(find.text('Quiz ouvert 42'), findsOneWidget);
  });

  testWidgets('invalid XP remains unconfirmed even with complete valid scores',
      (tester) async {
    await _pump(
      tester,
      const QuizCatalog(
        quizzes: _quizzes,
        attempts: [
          {'quiz_id': 'q1', 'score': 90, 'xp_earned': null},
        ],
      ),
      width: 390,
      scale: 1,
    );
    expect(find.text('90%'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.textContaining('partiellement confirmé'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
