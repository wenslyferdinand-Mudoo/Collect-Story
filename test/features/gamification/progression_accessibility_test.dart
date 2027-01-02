import 'dart:async';

import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/domain/entities/badge_entity.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/domain/entities/content_entity.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:collect_story/features/gamification/presentation/providers/quiz_catalog_provider.dart';
import 'package:collect_story/features/gamification/presentation/screens/gamification_screen.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:collect_story/presentation/providers/gamification_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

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
        displayName: 'Cinéphile de test à nom long',
      ),
    );
  }
}

class _Collection extends CollectionNotifier {
  _Collection({bool complete = true, bool empty = false})
      : super(_Api(), ownerId: 'qa', cacheEnabled: false) {
    state = CollectionState(
      hasCompleteSnapshot: complete,
      items: empty
          ? []
          : [
              CollectionItemEntity(
                id: 'series_1',
                userId: 'qa',
                contentId: '1',
                contentType: 'tv',
                title: 'Une série fictive',
                addedAt: DateTime.now().subtract(const Duration(days: 2)),
                content: const ContentEntity(
                  id: '1',
                  title: 'Une série fictive',
                  type: 'tv',
                  seasonCount: 8,
                  episodeCount: 24,
                  genres: ['Science-fiction', 'Aventure'],
                ),
              ),
              const CollectionItemEntity(
                id: 'movie_2',
                userId: 'qa',
                contentId: '2',
                contentType: 'movie',
                title: 'Un film à voir',
                watchlist: true,
                content: ContentEntity(
                  id: '2',
                  title: 'Un film à voir',
                  type: 'movie',
                  runtime: 120,
                  genres: ['Drame'],
                ),
              ),
            ],
    );
  }
  @override
  Future<void> initialize() async {}
}

class _Progress extends GamificationNotifier {
  _Progress() : super(_Api(), ownerId: 'qa') {
    state = const GamificationState(
      totalXp: 1200,
      currentLevel: 5,
      levelProgress: .4,
      xpToNextLevel: 500,
      currentStreak: 3,
      longestStreak: 4,
      hasConfirmedStats: true,
      allBadges: BadgeEntity.predefinedBadges,
      badgeProgress: {
        'streak_7': BadgeQualification(current: 3, target: 7, maxBonus: 75),
      },
    );
  }
  @override
  Future<void> loadUserData() async {}
}

Future<void> pumpProgress(
  WidgetTester tester, {
  double width = 320,
  double scale = 2,
  bool light = false,
  bool complete = true,
  bool empty = false,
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
        collectionProvider.overrideWith(
            (ref) => _Collection(complete: complete, empty: empty),),
        gamificationProvider.overrideWith((ref) => _Progress()),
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
        home: const GamificationScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  testWidgets('unconfirmed empty snapshot does not fabricate local progression',
      (tester) async {
    await pumpProgress(tester, complete: false, empty: true);
    expect(find.text('Collection partielle ou en attente. Actualiser'),
        findsOneWidget,);
    expect(find.text('Statistiques de collection non confirmées.'),
        findsOneWidget,);
    expect(find.text('Films archivés'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('unknown episode progress is never fabricated', (tester) async {
    await pumpProgress(tester, width: 390, scale: 1);
    await tester.tap(find.text('Activité'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Une série fictive').last,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('60%'), findsNothing);
    expect(find.text('S8 · Épisode 24'), findsNothing);
    expect(find.text('Progression non renseignée'), findsOneWidget);
  });
  testWidgets(
      'personal goals and archived films do not claim earned rewards or views',
      (tester) async {
    await pumpProgress(tester, width: 390, scale: 1);
    expect(find.text('Films vus'), findsNothing);
    expect(find.text('Films archivés'), findsOneWidget);
    final tab = find.text('Objectifs');
    await Scrollable.ensureVisible(tester.element(tab), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(tab);
    await tester.pumpAndSettle();
    expect(find.text('Mes objectifs'), findsOneWidget);
    expect(find.text('Récompenses'), findsNothing);
    expect(find.text('XP total'), findsOneWidget);
  });
  for (final light in [false, true]) {
    testWidgets('progression tabs fit compact large text, light=$light',
        (tester) async {
      await pumpProgress(tester, light: light);
      expect(tester.takeException(), isNull);
      for (final tab in [
        ('Statistiques', 'Résumé général', 'Activité par jour'),
        (
          'Objectifs',
          'Mes objectifs',
          'Récompenses envisagées · non disponibles'
        ),
        ('Badges', 'Aperçu des badges', 'Tous les badges'),
        ('Activité', 'Activité récente', 'Séries archivées'),
      ]) {
        final scroll = find.byType(Scrollable).first;
        tester.state<ScrollableState>(scroll).position.jumpTo(0);
        await tester.pumpAndSettle();
        final label = find.text(tab.$1).first;
        await tester.scrollUntilVisible(label, 200, scrollable: scroll);
        await Scrollable.ensureVisible(tester.element(label), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(label);
        await tester.pumpAndSettle();
        expect(find.text(tab.$2), findsOneWidget, reason: tab.$1);
        await tester.scrollUntilVisible(
          find.text(tab.$3),
          250,
          scrollable: scroll,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: tab.$1);
      }
    });
  }
}
