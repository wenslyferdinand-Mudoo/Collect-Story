import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/services/gamification_engine.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';

Response<Map<String, dynamic>> _res(Map<String, dynamic>? data) => Response(
      requestOptions: RequestOptions(path: '/'),
      data: data,
      statusCode: 200,
    );

class _FakeBackendApi extends BackendApiService {
  _FakeBackendApi() : super(dio: Dio());

  Map<String, dynamic>? activityData;
  Object? activityError;

  Map<String, dynamic>? xpData;
  Object? xpError;
  final List<({int amount, String? source})> xpCalls = [];

  final List<String> awardedBadges = [];

  @override
  Future<Response<Map<String, dynamic>>> recordActivity() async {
    if (activityError != null) throw activityError!;
    return _res(activityData);
  }

  @override
  Future<Response<Map<String, dynamic>>> awardXp({
    required int amount,
    String? source,
  }) async {
    if (xpError != null) throw xpError!;
    xpCalls.add((amount: amount, source: source));
    return _res(xpData);
  }

  @override
  Future<Response<Map<String, dynamic>>> awardBadge({
    required String badgeId,
  }) async {
    awardedBadges.add(badgeId);
    return _res({'badge_id': badgeId});
  }
}

UserEntity _user({
  int totalMovies = 0,
  int totalAnime = 0,
  int totalSeries = 0,
}) =>
    UserEntity(
      id: 'u1',
      email: 'u1@test.dev',
      createdAt: DateTime(2026),
      totalMovies: totalMovies,
      totalAnime: totalAnime,
      totalSeries: totalSeries,
    );

void main() {
  late _FakeBackendApi api;
  late GamificationEngine engine;

  setUp(() {
    api = _FakeBackendApi();
    engine = GamificationEngine(api: api, logger: Logger(level: Level.off));
  });

  group('onAppOpened', () {
    test('returns StreakDelta and awards streak badges when extended',
        () async {
      api.activityData = {
        'previous_streak': 6,
        'new_streak': 7,
        'longest_streak': 7,
        'counted_today': false,
      };

      final delta = await engine.onAppOpened(_user());

      expect(delta, isNotNull);
      expect(delta!.extended, isTrue);
      expect(api.awardedBadges, contains('streak_7'));
      expect(api.awardedBadges, isNot(contains('consistency_master')));
    });

    test('does not award badges when today already counted', () async {
      api.activityData = {
        'previous_streak': 7,
        'new_streak': 7,
        'longest_streak': 7,
        'counted_today': true,
      };

      final delta = await engine.onAppOpened(_user());

      expect(delta!.extended, isFalse);
      expect(api.awardedBadges, isEmpty);
    });

    test('returns null and never throws on backend failure', () async {
      api.activityError = Exception('offline');

      final delta = await engine.onAppOpened(_user());

      expect(delta, isNull);
    });
  });

  group('onContentAdded — XP amounts', () {
    setUp(() {
      api.xpData = {
        'previous_xp': 0,
        'new_xp': 10,
        'previous_level': 1,
        'new_level': 1,
      };
    });

    test('movie base XP is 10', () async {
      await engine.onContentAdded(user: _user(), contentType: 'movie');

      expect(api.xpCalls.single.amount, 10);
      expect(api.xpCalls.single.source, 'content_added:movie');
    });

    test('anime base XP is 12', () async {
      await engine.onContentAdded(user: _user(), contentType: 'anime');

      expect(api.xpCalls.single.amount, 12);
    });

    test('review and memory tag bonuses stack (10 + 8 + 7)', () async {
      await engine.onContentAdded(
        user: _user(),
        contentType: 'movie',
        hasReview: true,
        hasMemoryTag: true,
      );

      expect(api.xpCalls.single.amount, 25);
    });

    test('awardBaseXp=false only grants bonuses', () async {
      await engine.onContentAdded(
        user: _user(),
        contentType: 'movie',
        hasReview: true,
        awardBaseXp: false,
      );

      expect(api.xpCalls.single.amount, 8);
    });

    test('no XP call at all when nothing to award', () async {
      await engine.onContentAdded(
        user: _user(),
        contentType: 'movie',
        awardBaseXp: false,
      );

      expect(api.xpCalls, isEmpty);
    });
  });

  group('onContentAdded — badges', () {
    setUp(() {
      api.xpData = {
        'previous_xp': 0,
        'new_xp': 10,
        'previous_level': 1,
        'new_level': 1,
      };
    });

    test('first item unlocks first_watch', () async {
      await engine.onContentAdded(user: _user(), contentType: 'movie');

      expect(api.awardedBadges, contains('first_watch'));
    });

    test('5th movie unlocks cinema_explorer', () async {
      await engine.onContentAdded(
        user: _user(totalMovies: 4),
        contentType: 'movie',
      );

      expect(api.awardedBadges, contains('cinema_explorer'));
    });

    test('first anime unlocks anime_starter', () async {
      await engine.onContentAdded(
        user: _user(),
        contentType: 'anime',
      );

      expect(api.awardedBadges, contains('anime_starter'));
    });

    test('level up triggers level badges', () async {
      api.xpData = {
        'previous_xp': 100,
        'new_xp': 5000,
        'previous_level': 19,
        'new_level': 20,
      };

      final delta = await engine.onContentAdded(
        user: _user(),
        contentType: 'movie',
      );

      expect(delta!.leveledUp, isTrue);
      expect(api.awardedBadges, contains('level_20'));
      expect(api.awardedBadges, isNot(contains('level_50')));
    });

    test('returns null and never throws on backend failure', () async {
      api.xpError = Exception('offline');

      final delta = await engine.onContentAdded(
        user: _user(),
        contentType: 'movie',
      );

      expect(delta, isNull);
    });
  });

  group('onQuizCompleted', () {
    setUp(() {
      api.xpData = {
        'previous_xp': 0,
        'new_xp': 250,
        'previous_level': 1,
        'new_level': 1,
      };
    });

    test('awards 50 XP per correct answer', () async {
      await engine.onQuizCompleted(
        uid: 'u1',
        correctAnswers: 3,
        totalQuestions: 5,
      );

      expect(api.xpCalls.single.amount, 150);
      expect(api.awardedBadges, isEmpty);
    });

    test('perfect score adds 100 XP bonus and quiz_wizard badge', () async {
      await engine.onQuizCompleted(
        uid: 'u1',
        correctAnswers: 5,
        totalQuestions: 5,
      );

      expect(api.xpCalls.single.amount, 5 * 50 + 100);
      expect(api.awardedBadges, contains('quiz_wizard'));
    });

    test('returns null for zero questions', () async {
      final delta = await engine.onQuizCompleted(
        uid: 'u1',
        correctAnswers: 0,
        totalQuestions: 0,
      );

      expect(delta, isNull);
      expect(api.xpCalls, isEmpty);
    });

    test('returns null for zero correct answers', () async {
      final delta = await engine.onQuizCompleted(
        uid: 'u1',
        correctAnswers: 0,
        totalQuestions: 5,
      );

      expect(delta, isNull);
      expect(api.xpCalls, isEmpty);
    });
  });
}
