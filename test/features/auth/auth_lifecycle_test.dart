import 'dart:async';

import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/datasources/remote/firestore_user_service.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/data/services/gamification_engine.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Gamification extends Fake implements GamificationEngine {
  final called = <String>[];
  @override
  Future<Map<String, dynamic>?> onAppOpened(UserEntity user) async {
    called.add(user.id);
    return null;
  }
}

class _ControlledGamification extends Fake implements GamificationEngine {
  final called = <String>[];
  final pending = <Completer<Map<String, dynamic>?>>[];
  @override
  Future<Map<String, dynamic>?> onAppOpened(UserEntity user) {
    called.add(user.id);
    final response = Completer<Map<String, dynamic>?>();
    pending.add(response);
    return response.future;
  }
}

class _ActivityApi extends Fake implements BackendApiService {
  Map<String, dynamic>? data;
  @override
  Future<Response<Map<String, dynamic>>> recordActivity() async => Response(
    requestOptions: RequestOptions(path: '/record-activity'),
    statusCode: 200,
    data: data,
  );
}

class _Firestore extends Fake implements FirestoreUserService {
  final cancelBarrier = Completer<void>();
  final Map<String, StreamController<Map<String, dynamic>?>> _profiles = {};
  StreamController<Map<String, dynamic>?> profile(String uid) =>
      _profiles.putIfAbsent(
        uid,
        () => StreamController<Map<String, dynamic>?>(
          onCancel: uid == 'a' ? () => cancelBarrier.future : null,
        ),
      );
  @override
  Stream<Map<String, dynamic>?> userDocStream(String uid) =>
      profile(uid).stream;
}

class _Repo extends Fake implements AuthRepositoryImpl {
  final auth = StreamController<UserEntity?>();
  final profiles = _Firestore();
  final Map<String, Completer<bool>> bootstrap = {};
  @override
  Stream<UserEntity?> get authStateChanges => auth.stream;
  @override
  FirestoreUserService get firestoreUser => profiles;
  @override
  Future<bool> ensureCurrentUserDoc(String uid) =>
      bootstrap[uid]?.future ?? Future.value(true);
  @override
  UserEntity mergeWithFirestoreData(
    UserEntity base,
    Map<String, dynamic>? data,
  ) =>
      base.copyWith(totalXp: (data?['totalXp'] as int?) ?? 0);
}

UserEntity _user(String id) => UserEntity(
      id: id,
      email: 'qa@example.invalid',
      createdAt: DateTime.utc(2027),
    );
Future<void> _flush() => Future<void>.delayed(Duration.zero);
void main() {
  test('rapid auth switches do not leave stale profile listeners', () async {
    final repo = _Repo();
    final auth = AuthNotifier(repo, gamification: _Gamification());
    addTearDown(auth.dispose);
    repo.auth.add(_user('a'));
    await _flush();
    await _flush();
    expect(auth.state.user?.id, 'a');
    expect(repo.profiles.profile('a').hasListener, isTrue);
    repo.auth.add(_user('b'));
    await _flush();
    repo.auth.add(_user('c'));
    await _flush();
    repo.profiles.cancelBarrier.complete();
    await _flush();
    await _flush();
    expect(auth.state.user?.id, 'c');
    if (repo.profiles.profile('b').hasListener) {
      repo.profiles.profile('b').add({'totalXp': 999});
      await _flush();
    }
    expect(auth.state.user?.totalXp, 0);
    expect(repo.profiles.profile('b').hasListener, isFalse);
    repo.profiles.profile('c').add({'id': 'c', 'totalXp': 12});
    await _flush();
    expect(auth.state.user?.totalXp, 12);
    repo.profiles.profile('c').add({'id': 'a', 'totalXp': 999});
    await _flush();
    expect(auth.state.user?.totalXp, 12);
  });
  test(
      'late profile bootstrap for old account cannot attach or record activity',
      () async {
    final repo = _Repo();
    final game = _Gamification();
    final auth = AuthNotifier(repo, gamification: game);
    addTearDown(auth.dispose);
    repo.bootstrap['a'] = Completer<bool>();
    repo.auth.add(_user('a'));
    await _flush();
    repo.auth.add(_user('b'));
    await _flush();
    repo.bootstrap['a']!.complete(true);
    await _flush();
    expect(auth.state.user?.id, 'b');
    expect(repo.profiles.profile('a').hasListener, isFalse);
    expect(game.called, ['b']);
    repo.auth.add(null);
    await _flush();
    expect(auth.state.isUnauthenticated, isTrue);
    expect(repo.profiles.profile('b').hasListener, isFalse);
  });
  test('a failed activity is not treated as permanently recorded after login', () async {
    final repo = _Repo();
    final game = _Gamification();
    final auth = AuthNotifier(repo, gamification: game);
    addTearDown(auth.dispose);
    repo.auth.add(_user('b'));
    await _flush();
    expect(game.called, ['b']);
    repo.auth.add(null);
    await _flush();
    repo.auth.add(_user('b'));
    await _flush();
    expect(game.called, ['b', 'b']);
  });

  test('foreground activity is bounded, retries unavailable results and ignores background', () async {
    final repo = _Repo();
    final game = _ControlledGamification();
    var now = DateTime.utc(2027, 1, 2);
    final auth = AuthNotifier(repo, gamification: game, activityClock: () => now);
    addTearDown(auth.dispose);
    auth.setAppForeground(false);
    repo.auth.add(_user('b'));
    await _flush();
    expect(game.called, isEmpty);
    auth.setAppForeground(true);
    expect(game.called, ['b']);
    auth
      ..setAppForeground(false)
      ..setAppForeground(true);
    expect(game.called, ['b']); // single in-flight request
    game.pending[0].complete(null);
    await _flush();
    now = now.add(const Duration(seconds: 31));
    auth
      ..setAppForeground(false)
      ..setAppForeground(true);
    expect(game.called, ['b', 'b']);
    game.pending[1].complete({'userId': 'b'});
    await _flush();
    now = now.add(const Duration(minutes: 10));
    auth
      ..setAppForeground(false)
      ..setAppForeground(true);
    expect(game.called, hasLength(2));
    now = now.add(const Duration(minutes: 6));
    auth
      ..setAppForeground(false)
      ..setAppForeground(true);
    expect(game.called, hasLength(3));
    game.pending[2].complete(null);
    await _flush();
  });

  test('the confirmed server local-day boundary overrides the foreground cooldown', () async {
    final repo = _Repo();
    final game = _ControlledGamification();
    var now = DateTime.utc(2027, 1, 2, 4, 59, 50);
    final auth = AuthNotifier(repo, gamification: game, activityClock: () => now);
    addTearDown(auth.dispose);
    repo.auth.add(_user('b'));
    await _flush();
    game.pending[0].complete({
      'userId': 'b',
      'next_activity_check_at': '2027-01-02T05:00:00+00:00',
    });
    await _flush();
    now = now.add(const Duration(seconds: 20));
    auth
      ..setAppForeground(false)
      ..setAppForeground(true);
    expect(game.called, ['b', 'b']);
    game.pending[1].complete(null);
    await _flush();
    auth
      ..setAppForeground(false)
      ..setAppForeground(true);
    expect(game.called, hasLength(2));
    now = now.add(const Duration(seconds: 31));
    auth
      ..setAppForeground(false)
      ..setAppForeground(true);
    expect(game.called, hasLength(3));
    game.pending[2].complete(null);
    await _flush();
  });

  test('late activity acknowledgement cannot throttle a new account', () async {
    final repo = _Repo();
    final game = _ControlledGamification();
    var now = DateTime.utc(2027, 1, 2);
    final auth = AuthNotifier(repo, gamification: game, activityClock: () => now);
    addTearDown(auth.dispose);
    repo.auth.add(_user('a'));
    await _flush();
    repo.auth.add(_user('b'));
    await _flush();
    expect(game.called, ['a', 'b']);
    repo.profiles.cancelBarrier.complete();
    game.pending[0].complete({'userId': 'a'});
    game.pending[1].complete(null);
    await _flush();
    now = now.add(const Duration(seconds: 31));
    auth
      ..setAppForeground(false)
      ..setAppForeground(true);
    expect(game.called, ['a', 'b', 'b']);
    game.pending[2].complete(null);
    await _flush();
  });

  test('activity response must explicitly confirm the current owner', () async {
    final api = _ActivityApi();
    final engine = GamificationEngine(api: api);
    api.data = {'userId': 'a', 'current_streak': 1, 'counted_today': false};
    expect(await engine.onAppOpened(_user('b')), isNull);
    api.data = {'userId': 'b', 'current_streak': '1', 'counted_today': false};
    expect(await engine.onAppOpened(_user('b')), isNull);
    api.data = {'userId': 'b', 'current_streak': 1, 'counted_today': false};
    expect(await engine.onAppOpened(_user('b')), api.data);
    api.data = {'userId': 'b', 'new_streak': 1, 'counted_today': true};
    expect(await engine.onAppOpened(_user('b')), api.data);
    api.data = {'userId': 'b', 'current_streak': 2, 'new_streak': 1, 'counted_today': true};
    expect(await engine.onAppOpened(_user('b')), isNull);
  });

  test('dispose cancels both authentication and profile subscriptions',
      () async {
    final repo = _Repo();
    final auth = AuthNotifier(repo, gamification: _Gamification());
    repo.auth.add(_user('b'));
    await _flush();
    expect(repo.auth.hasListener, isTrue);
    expect(repo.profiles.profile('b').hasListener, isTrue);
    auth.dispose();
    await _flush();
    expect(repo.auth.hasListener, isFalse);
    expect(repo.profiles.profile('b').hasListener, isFalse);
    repo.auth.add(_user('late'));
    await _flush();
  });
  test('auth stream error invalidates profile and account state', () async {
    final repo = _Repo();
    final auth = AuthNotifier(repo, gamification: _Gamification());
    addTearDown(auth.dispose);
    repo.auth.add(_user('b'));
    await _flush();
    expect(repo.profiles.profile('b').hasListener, isTrue);
    repo.auth.addError(StateError('synthetic disconnect'));
    await _flush();
    expect(auth.state.isUnauthenticated, isTrue);
    expect(repo.profiles.profile('b').hasListener, isFalse);
  });
}
