import 'dart:async';

import 'package:collect_story/core/network/dio_client.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:collect_story/presentation/providers/gamification_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _stats(int xp, {String uid = 'a'}) => {
      'userId': uid,
      'total_xp': xp,
      'current_level': 1,
      'next_level_xp': 300,
      'level_title': 'Beginner',
      'level_progress': xp / 300,
      'current_streak': 0,
      'longest_streak': 0,
      'badges': [],
    };

Response<Map<String, dynamic>> _response(Map<String, dynamic> data) => Response(
      requestOptions: RequestOptions(path: '/gamification'),
      statusCode: 200,
      data: data,
    );

class _Repo extends Fake implements AuthRepositoryImpl {
  @override
  Stream<UserEntity?> get authStateChanges => const Stream.empty();
}

class _Auth extends AuthNotifier {
  _Auth() : super(_Repo()) {
    select('a');
  }
  void select(String uid) {
    state = AuthState.authenticated(
      UserEntity(
        id: uid,
        email: 'synthetic@example.invalid',
        createdAt: DateTime.utc(2027),
      ),
    );
  }
}

class _Api extends Fake implements BackendApiService {
  _Api({this.uid = 'a'});
  final String uid;
  final pending = <Completer<Response<Map<String, dynamic>>>>[];
  @override
  Future<Response<Map<String, dynamic>>> getGamificationStats() {
    final c = Completer<Response<Map<String, dynamic>>>();
    pending.add(c);
    return c.future;
  }

  @override
  Future<Response<Map<String, dynamic>>> getUserBadges() async =>
      _response({'userId': 'a', 'badges': []});
  @override
  Future<Response<Map<String, dynamic>>> getXpHistory({int limit = 50}) async =>
      _response({'userId': uid, 'events': []});
}

void main() {
  test('profile-scoped gamification requests carry the expected UID', () async {
    final dio = Dio();
    final requests = <RequestOptions>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          handler.resolve(_response({}));
        },
      ),
    );
    final api = BackendApiService(dio: dio, expectedFirebaseUid: 'a');
    await api.getGamificationStats();
    await api.getXpHistory();
    await api.getUserBadges();
    await api.getStreakInfo();
    await api.completeQuiz(quizId: 'quiz', answers: [0]);
    expect(
      requests.map((r) => r.extra[DioClient.expectedFirebaseUidKey]),
      everyElement('a'),
    );
  });
  test('delayed gamification refresh does not replace more recent progression',
      () async {
    final api = _Api();
    final container = ProviderContainer(
      overrides: [
        gamificationProvider
            .overrideWith((ref) => GamificationNotifier(api, ownerId: 'a')),
      ],
    );
    addTearDown(container.dispose);
    final n = container.read(gamificationProvider.notifier);
    final old = n.loadUserData();
    final next = n.loadUserData();
    api.pending[1].complete(_response(_stats(200)));
    await next;
    api.pending[0].complete(_response(_stats(10)));
    await old;
    expect(container.read(gamificationProvider).totalXp, 200);
  });
  test('malformed response cannot zero previously verified progression',
      () async {
    final api = _Api();
    final container = ProviderContainer(
      overrides: [
        gamificationProvider
            .overrideWith((ref) => GamificationNotifier(api, ownerId: 'a')),
      ],
    );
    addTearDown(container.dispose);
    final n = container.read(gamificationProvider.notifier);
    final first = n.loadUserData();
    api.pending[0].complete(_response(_stats(120)));
    await first;
    final broken = n.loadUserData();
    api.pending[1].complete(_response({'ok': true}));
    await broken;
    expect(container.read(gamificationProvider).totalXp, 120);
    expect(container.read(gamificationProvider).error, isNotNull);
  });

  test(
      'new account receives a fresh provider and late previous account is ignored',
      () async {
    final a = _Api();
    final b = _Api(uid: 'b');
    final auth = _Auth();
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith((ref) => auth),
        gamificationApiProvider('a').overrideWith((ref) => a),
        gamificationApiProvider('b').overrideWith((ref) => b),
      ],
    );
    addTearDown(container.dispose);
    final initial = container.read(gamificationProvider.notifier);
    a.pending[0].complete(_response(_stats(100)));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(gamificationProvider).totalXp, 100);
    final stale = initial.refresh();
    auth.select('b');
    expect(container.read(gamificationProvider).totalXp, 0);
    b.pending[0].complete(_response(_stats(20, uid: 'b')));
    await Future<void>.delayed(Duration.zero);
    a.pending[1].complete(_response(_stats(999)));
    await stale;
    expect(container.read(gamificationProvider).totalXp, 20);
  });

  test('badge evidence is validated and actual award may be zero', () async {
    final api = _Api();
    final container = ProviderContainer(overrides: [
      gamificationProvider
          .overrideWith((ref) => GamificationNotifier(api, ownerId: 'a')),
    ],);
    addTearDown(container.dispose);
    final notifier = container.read(gamificationProvider.notifier);
    final pending = notifier.loadUserData();
    api.pending[0].complete(_response({
      ..._stats(100),
      'badge_progress': {
        'quiz_wizard': {'current': 1, 'target': 10, 'max_bonus': 100},
        'streak_7': {'current': 3, 'target': 0, 'max_bonus': 75},
        'genre_diversifier': {'current': '15', 'target': 15, 'max_bonus': 250},
      },
      'badges': [
        {'id': 'first_watch', 'xpAwarded': 0},
      ],
    }),);
    await pending;
    final state = container.read(gamificationProvider);
    expect(state.badgeProgress.keys, ['quiz_wizard']);
    expect(state.badgeProgress['quiz_wizard']!.ratio, .1);
    expect(state.badgeXpAwarded['first_watch'], 0);
    final legacy = notifier.refresh();
    api.pending[1].complete(_response(_stats(100)));
    await legacy;
    expect(container.read(gamificationProvider).badgeProgress, isEmpty);
    expect(container.read(gamificationProvider).badgeXpAwarded, isEmpty);
  });

  test('wrong owner stats are not displayed', () async {
    final api = _Api();
    final container = ProviderContainer(
      overrides: [
        gamificationProvider
            .overrideWith((ref) => GamificationNotifier(api, ownerId: 'a')),
      ],
    );
    addTearDown(container.dispose);
    final n = container.read(gamificationProvider.notifier);
    final pending = n.loadUserData();
    api.pending[0].complete(_response(_stats(999, uid: 'b')));
    await pending;
    expect(container.read(gamificationProvider).hasConfirmedStats, isFalse);
    expect(container.read(gamificationProvider).totalXp, 0);
    expect(container.read(gamificationProvider).error, isNotNull);
  });
}
