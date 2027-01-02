import 'dart:async';

import 'package:collect_story/core/errors/failures.dart';
import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/core/widgets/search_bar.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/domain/entities/content_entity.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/domain/repositories/content_repository.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:collect_story/features/discovery/presentation/screens/search_screen.dart';
import 'package:collect_story/presentation/providers/discovery_provider.dart';
import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Fake implements AuthRepositoryImpl {
  @override
  Stream<UserEntity?> get authStateChanges => const Stream.empty();
}

class _Auth extends AuthNotifier {
  _Auth() : super(_Repo()) {
    select('a');
  }
  void select(String uid) {
    state = AuthState.authenticated(UserEntity(
      id: uid,
      email: 'synthetic@example.invalid',
      createdAt: DateTime.utc(2027),
    ),);
  }
}

class _Content extends Fake implements ContentRepository {
  final types = <String?>[];
  final queries = <String>[];
  List<ContentEntity> results = const [];
  @override
  Future<Either<Failure, List<ContentEntity>>> searchContent({
    required String query,
    String? type,
    int page = 1,
  }) async {
    types.add(type);
    queries.add(query);
    return Right(results);
  }
}

class _Api extends Fake implements BackendApiService {
  final replies = <String, Completer<Response<Map<String, dynamic>>>>{};
  @override
  Future<Response<Map<String, dynamic>>> getSearchSuggestions(
    String query, {
    int limit = 10,
    String? mediaType,
  }) {
    final completer = Completer<Response<Map<String, dynamic>>>();
    replies[query] = completer;
    return completer.future;
  }

  void complete(String query, String value) {
    replies[query]!.complete(Response(
      requestOptions: RequestOptions(path: '/search/suggestions'),
      statusCode: 200,
      data: {
        'suggestions': [value],
      },
    ),);
  }
}

Future<void> _pump(WidgetTester tester, _Auth auth, _Content content, _Api api,
    {String? type,}) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authProvider.overrideWith((ref) => auth),
      contentRepositoryProvider.overrideWithValue(content),
      backendApiServiceProvider.overrideWithValue(api),
    ],
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      home: SearchScreen(initialType: type),
    ),
  ),);
  await tester.pump();
}

void main() {
  testWidgets(
      'category selection follows route type and submits history tap into field',
      (tester) async {
    final auth = _Auth();
    final content = _Content();
    final api = _Api();
    await _pump(tester, auth, content, api, type: 'series');
    final chips = tester.widgetList<CategoryChip>(find.byType(CategoryChip));
    expect(chips.singleWhere((chip) => chip.isSelected).label, 'Série');
    await tester.tap(find.text('Marvel'));
    await tester.pump();
    expect(content.types.single, 'tv');
    expect(content.queries.single, 'Marvel');
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Marvel',);
    expect(find.text('Aucun résultat pour "Marvel"'), findsOneWidget);
  });

  testWidgets(
      'late suggestions never replace newer suggestions or survive clearing',
      (tester) async {
    final auth = _Auth();
    final content = _Content();
    final api = _Api();
    await _pump(tester, auth, content, api);
    await tester.enterText(find.byType(TextField), 'old');
    await tester.pump(const Duration(milliseconds: 310));
    await tester.enterText(find.byType(TextField), 'new');
    await tester.pump(const Duration(milliseconds: 310));
    api.complete('new', 'Newest suggestion');
    await tester.pump();
    api.complete('old', 'Obsolete suggestion');
    await tester.pump();
    expect(find.text('Newest suggestion', findRichText: true), findsOneWidget);
    expect(find.text('Obsolete suggestion', findRichText: true), findsNothing);
    await tester.enterText(find.byType(TextField), 'third');
    await tester.pump(const Duration(milliseconds: 310));
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    api.complete('third', 'Hidden after clear');
    await tester.pump();
    expect(find.text('Hidden after clear', findRichText: true), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,);
  });

  testWidgets('changing account clears query and late in-flight suggestions',
      (tester) async {
    final auth = _Auth();
    final content = _Content();
    final api = _Api();
    await _pump(tester, auth, content, api);
    await tester.enterText(find.byType(TextField), 'private');
    await tester.pump(const Duration(milliseconds: 310));
    auth.select('b');
    await tester.pump();
    api.complete('private', 'Private result');
    await tester.pump();
    expect(find.text('Private result', findRichText: true), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,);
  });

  testWidgets('suggestion highlighting safely preserves Unicode and literal punctuation', (tester) async {
    final auth = _Auth();
    final content = _Content();
    final api = _Api();
    await _pump(tester, auth, content, api);
    await tester.enterText(find.byType(TextField), 'x');
    await tester.pump(const Duration(milliseconds: 310));
    api.complete('x', 'İx');
    await tester.pump();
    expect(find.text('İx', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.enterText(find.byType(TextField), '[');
    await tester.pump(const Duration(milliseconds: 310));
    api.complete('[', 'A [title]');
    await tester.pump();
    expect(find.text('A [title]', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one-character search is validated locally rather than querying the backend', (tester) async {
    final auth = _Auth();
    final content = _Content();
    final api = _Api();
    await _pump(tester, auth, content, api);
    await tester.enterText(find.byType(TextField), 'a');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(content.queries, isEmpty);
    expect(find.text('Saisissez entre 2 et 100 caractères.'), findsOneWidget);
    // Clear the pending suggestion timer before exiting this test.
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
  });
  testWidgets('static ideas are not advertised as actual search trends',
      (tester) async {
    await _pump(tester, _Auth(), _Content(), _Api());
    expect(find.text('Idées de recherche'), findsOneWidget);
    expect(find.text('Tendances'), findsNothing);
  });
  testWidgets('partial search renders available results and explicit notice',
      (tester) async {
    final content = _Content()
      ..results = const [
        ContentEntity(
            id: '42',
            title: 'Synthetic title',
            type: 'movie',
            isCatalogPartial: true,),
      ];
    await _pump(tester, _Auth(), content, _Api());
    await tester.tap(find.text('Marvel'));
    await tester.pumpAndSettle();
    expect(
        find.text(
            'Résultats partiels : certains titres n’ont pas pu être vérifiés. Réessayez plus tard.',),
        findsOneWidget,);
    expect(find.text('Synthetic title'), findsOneWidget);
  });
}
