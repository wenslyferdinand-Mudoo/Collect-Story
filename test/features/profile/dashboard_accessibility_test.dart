import 'dart:async';

import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/domain/entities/content_entity.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:collect_story/features/profile/presentation/screens/dashboard_screen.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:collect_story/presentation/providers/gamification_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends Fake implements BackendApiService {}

class _Repo extends Fake implements AuthRepositoryImpl {
  @override
  Stream<UserEntity?> get authStateChanges => const Stream.empty();
}

class _Auth extends AuthNotifier {
  _Auth() : super(_Repo()) {
    state = AuthState.authenticated(
      UserEntity(
        id: 'qa',
        email: 'synthetic@example.invalid',
        createdAt: DateTime.utc(2027),
        displayName: 'Collectionneur',
        totalMovies: 999,
        totalSeries: 777,
        totalAnime: 555,
        totalManga: 333,
        totalXp: 9999,
        currentLevel: 8,
        totalWatchTimeMinutes: 10000,
      ),
    );
  }
}

class _Collection extends CollectionNotifier {
  _Collection({required bool confirmed, bool partial = false})
      : super(_Api(), ownerId: 'qa', cacheEnabled: false) {
    state = CollectionState(
      hasCompleteSnapshot: confirmed,
      isStale: partial,
      items: confirmed || partial
          ? const [
              CollectionItemEntity(
                id: 'movie_1',
                userId: 'qa',
                contentId: '1',
                contentType: 'movie',
                title: 'Synthetic film',
                isFavorite: true,
                content: ContentEntity(
                  id: '1',
                  title: 'Synthetic film',
                  type: 'movie',
                  runtime: 95,
                ),
              ),
              CollectionItemEntity(
                id: 'tv_2',
                userId: 'qa',
                contentId: '2',
                contentType: 'tv',
                title: 'Synthetic series',
                watchlist: true,
              ),
              CollectionItemEntity(
                id: 'comic_3',
                userId: 'qa',
                contentId: '3',
                contentType: 'comic',
                title: 'Synthetic comic',
              ),
            ]
          : [],
    );
  }
  @override
  Future<void> initialize() async {}
}

class _Progress extends GamificationNotifier {
  _Progress({required bool confirmed}) : super(_Api(), ownerId: 'qa') {
    state = GamificationState(
      hasConfirmedStats: confirmed,
      totalXp: 1200,
      currentLevel: 5,
      currentStreak: 3,
      levelProgress: .4,
      xpToNextLevel: 500,
    );
  }
  @override
  Future<void> loadUserData() async {}
}

Future<void> pumpDashboard(
  WidgetTester tester, {
  bool confirmed = true,
  bool partial = false,
  bool light = false,
  double width = 320,
  double scale = 2,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 800);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((ref) => _Auth()),
        collectionProvider.overrideWith(
          (ref) => _Collection(confirmed: confirmed, partial: partial),
        ),
        gamificationProvider
            .overrideWith((ref) => _Progress(confirmed: confirmed)),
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
        home: const DashboardScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final light in [false, true]) {
    testWidgets(
        'dashboard uses collection snapshot and verified XP at 320dp 2x, light=$light',
        (tester) async {
      await pumpDashboard(tester, light: light);
      expect(tester.takeException(), isNull);
      expect(find.text('999'), findsNothing);
      expect(find.text('9999'), findsNothing);
      expect(find.text('Comics'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('dashboard-total'))).data,
        '3',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('dashboard-metric-Films')),
            )
            .data,
        '1',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('dashboard-metric-Comics')),
            )
            .data,
        '1',
      );
      final scroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('1200'),
        180,
        scrollable: scroll,
      );
      expect(find.text('1200'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('1h 35m'),
        180,
        scrollable: scroll,
      );
      expect(find.text('1h 35m'), findsOneWidget);
      expect(find.text('Durée catalogue des films'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('dashboard three-column normal layout remains legible',
      (tester) async {
    await pumpDashboard(tester, width: 390, scale: 1);
    expect(tester.takeException(), isNull);
    expect(find.text('Comics'), findsOneWidget);
    final scroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('1h 35m'), 180,
        scrollable: scroll,);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'unconfirmed dashboard must not show cached profile counts as current verified totals',
      (tester) async {
    await pumpDashboard(tester, confirmed: false, width: 390, scale: 1);
    expect(find.text('999'), findsNothing);
    expect(find.text('9999'), findsNothing);
    expect(
      find.text('Collection en attente de synchronisation.'),
      findsOneWidget,
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('dashboard-total'))).data,
      '—',
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'partial dashboard identifies that the visible titles are not exhaustive',
      (tester) async {
    await pumpDashboard(
      tester,
      confirmed: false,
      partial: true,
      width: 390,
      scale: 1,
    );
    expect(
      find.text('Titres disponibles : exhaustivité non confirmée.'),
      findsOneWidget,
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('dashboard-total'))).data,
      '3',
    );
    expect(find.text('999'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
