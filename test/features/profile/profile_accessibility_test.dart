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
import 'package:collect_story/features/profile/presentation/screens/profile_screen.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:collect_story/presentation/providers/gamification_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  _Collection() : super(_Api(), ownerId: 'qa', cacheEnabled: false) {
    state = CollectionState(
      items: [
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

Future<void> pumpProfile(
  WidgetTester tester, {
  double width = 320,
  double scale = 2,
  bool light = false,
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
        home: const ProfileScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  for (final light in [false, true]) {
    testWidgets('profile is legible at 320dp text scale two, light=$light',
        (tester) async {
      SharedPreferences.setMockInitialValues({'privacy_private_profile': true});
      await pumpProfile(tester, light: light);
      expect(tester.takeException(), isNull);
      final scroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(find.text('Compte & Préférences'), 250,
          scrollable: scroll,);
      await tester.scrollUntilVisible(find.text('Se déconnecter'), 200,
          scrollable: scroll,);
      await tester.pumpAndSettle();
      expect(find.text('Se déconnecter'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
