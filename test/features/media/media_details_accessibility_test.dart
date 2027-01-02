import 'dart:async';
import 'dart:ui' as ui;

import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/domain/repositories/content_repository.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:collect_story/features/discovery/presentation/providers/content_details_provider.dart';
import 'package:collect_story/features/gamification/presentation/providers/quiz_catalog_provider.dart';
import 'package:collect_story/features/media/presentation/models/media_details_model.dart';
import 'package:collect_story/features/media/presentation/providers/media_details_provider.dart';
import 'package:collect_story/features/media/presentation/providers/viewing_history_provider.dart';
import 'package:collect_story/features/media/presentation/screens/media_details_screen.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends Fake implements BackendApiService {
  @override
  Future<Response<Map<String, dynamic>>> getAvailableQuizzes({
    int limit = 50,
    String? cursor,
  }) async =>
      Response(
        requestOptions: RequestOptions(path: '/quiz/available'),
        statusCode: 200,
        data: {
          'userId': 'qa',
          'quizzes': [],
          'has_more': false,
          'next_cursor': null,
        },
      );
  @override
  Future<Response<Map<String, dynamic>>> getQuizHistory({
    int limit = 50,
    String? cursor,
  }) async =>
      Response(
        requestOptions: RequestOptions(path: '/quiz/history'),
        statusCode: 200,
        data: {
          'userId': 'qa',
          'attempts': [],
          'has_more': false,
          'next_cursor': null,
        },
      );
}

class _Repository extends Fake implements ContentRepository {}

class _AuthRepo extends Fake implements AuthRepositoryImpl {
  @override
  Stream<UserEntity?> get authStateChanges => const Stream.empty();
}

class _Auth extends AuthNotifier {
  _Auth() : super(_AuthRepo()) {
    state = AuthState.authenticated(
      UserEntity(
        id: 'qa',
        email: 'qa@example.invalid',
        createdAt: DateTime.utc(2027),
      ),
    );
  }
}

class _Collection extends CollectionNotifier {
  _Collection() : super(_Api(), ownerId: 'qa', cacheEnabled: false) {
    state = const CollectionState(
      items: [
        CollectionItemEntity(
          id: 'movie_42',
          userId: 'qa',
          contentId: '42',
          contentType: 'movie',
          watchlist: true,
          isFavorite: true,
          review: 'Une critique personnelle de test',
          memoryTag: 'adolescence',
        ),
      ],
    );
  }
  @override
  Future<void> initialize() async {}
}

class _History extends ViewingHistoryNotifier {
  _History() : super(_Api(), '42', 'movie', ownerId: 'qa') {
    state = const ViewingHistoryState(
      entries: [
        ViewingHistoryEntryModel(
          id: 'qa-history',
          contentId: '42',
          contentType: 'movie',
          title: 'Titre QA',
          viewingDate: 'adolescence',
          score: 9,
          personalNote: 'Souvenir fictif',
        ),
      ],
    );
  }
  @override
  Future<void> load() async {}
}

class _Detail extends MediaDetailsNotifier {
  _Detail(
      {bool fail = false,
      String link = 'https://www.themoviedb.org/movie/42/watch',})
      : super(_Repository(), _Api(), '42', 'movie', 'FR') {
    state = fail
        ? AsyncValue.error(StateError('PRIVATE_TEST_TOKEN'), StackTrace.empty)
        : AsyncValue.data(
            MediaDetailsModel(
              content: ContentDetails(
                id: '42',
                title: 'Une histoire cinématographique très longue',
                type: 'movie',
                overview: 'Un synopsis fictif pour contrôler la mise en page.',
                rating: 8.5,
                releaseYear: 2027,
                runtime: 120,
                genres: ['Science-fiction', 'Aventure'],
                status: 'Disponible',
                watchProviders: {
                  'flatrate': [
                    WatchProvider(id: 1, name: 'Plateforme de test'),
                  ],
                },
                watchProviderLink: link,
              ),
              watchRegion: 'FR',
              watchProvidersVerified: true,
            ),
          );
  }
  @override
  Future<void> load() async {}
}

Future<void> pumpDetails(
  WidgetTester tester, {
  double width = 320,
  double scale = 2,
  bool light = false,
  bool fail = false,
  String link = 'https://www.themoviedb.org/movie/42/watch',
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 900);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((ref) => _Auth()),
        quizApiProvider('qa').overrideWithValue(_Api()),
        collectionProvider.overrideWith((ref) => _Collection()),
        mediaDetailsProvider('42:movie')
            .overrideWith((ref) => _Detail(fail: fail, link: link)),
        viewingHistoryProvider('42:movie').overrideWith((ref) => _History()),
      ],
      child: MaterialApp(
        theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: const MediaDetailsScreen(contentId: '42', contentType: 'movie'),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('media actions have 48dp selected and disabled semantics',
      (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await pumpDetails(tester, width: 390, scale: 1);
      final favorite = find.text('Favori');
      await tester.ensureVisible(favorite);
      final semantic = tester.getSemantics(favorite).getSemanticsData();
      expect(semantic.hasFlag(ui.SemanticsFlag.isSelected), isTrue);
      final watched = find.text('Déjà vu');
      expect(
        tester.getSemantics(watched).rect.height,
        greaterThanOrEqualTo(48),
      );
      final watchlist =
          tester.getSemantics(find.text('À regarder')).getSemanticsData();
      expect(watchlist.hasFlag(ui.SemanticsFlag.hasEnabledState), isTrue);
      expect(watchlist.hasFlag(ui.SemanticsFlag.isEnabled), isFalse);
    } finally {
      semantics.dispose();
    }
  });
  for (final light in [false, true]) {
    testWidgets('long title and history fit 320dp scale2, light=$light',
        (tester) async {
      await pumpDetails(tester, light: light);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Mon souvenir'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Adolescence'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('unknown exception has safe user-facing copy', (tester) async {
    await pumpDetails(tester, width: 390, scale: 1, fail: true);
    expect(find.textContaining('PRIVATE_TEST_TOKEN'), findsNothing);
    expect(find.text('Réessayer'), findsOneWidget);
  });
  testWidgets('untrusted external link is rejected with feedback',
      (tester) async {
    await pumpDetails(tester,
        width: 390,
        scale: 1,
        link: 'https://www.themoviedb.org.example.invalid/watch',);
    final target = find.text('Ouvrir TMDb');
    await Scrollable.ensureVisible(tester.element(target), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
        find.text('Impossible d’ouvrir le lien. Réessayez.'), findsOneWidget,);
  });
}
