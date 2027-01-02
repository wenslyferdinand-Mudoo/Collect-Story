import 'dart:async';

import 'package:collect_story/core/errors/failures.dart';
import 'package:collect_story/core/services/token_manager.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/datasources/remote/firestore_user_service.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/data/services/gamification_engine.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';

class _User extends Fake implements User {
  _User(this.uid);
  @override
  final String uid;
  final token = Completer<String?>();
  @override
  Future<String?> getIdToken([bool forceRefresh = false]) => token.future;
}

class _Firebase extends Fake implements FirebaseAuth {
  @override
  User? currentUser;
  int signOuts = 0;
  @override
  Future<void> signOut() async {
    signOuts++;
    currentUser = null;
  }
}

class _Google extends Fake implements GoogleSignIn {
  int signOuts = 0;
  @override
  Future<GoogleSignInAccount?> signOut() async {
    signOuts++;
    return null;
  }
}

class _Firestore extends Fake implements FirestoreUserService {
  @override
  Stream<Map<String, dynamic>?> userDocStream(String uid) =>
      const Stream.empty();
}

class _Tokens extends Fake implements TokenManager {
  @override
  int beginAuthAttempt() => 1;
  int clears = 0;
  String? refresh = 'synthetic-refresh-a';
  @override
  Future<String?> getRefreshToken() async => refresh;
  @override
  Future<bool> clearTokensIfRefreshMatches(String expectedRefresh) async {
    if (refresh != expectedRefresh) return false;
    clears++;
    refresh = null;
    return true;
  }
}

class _Api extends Fake implements BackendApiService {
  _Api(this.firebase);
  final _Firebase firebase;
  final targets = <String?>[];
  final expected = <String>[];
  final started = Completer<void>();
  Completer<void>? barrier;
  bool confirmed = true;
  @override
  Future<Response<Map<String, dynamic>>> deleteMyAccount({
    required String expectedFirebaseUid,
  }) async {
    targets.add(firebase.currentUser?.uid);
    expected.add(expectedFirebaseUid);
    started.complete();
    await barrier?.future;
    return Response(
      requestOptions: RequestOptions(path: '/api/v1/users/me'),
      statusCode: 200,
      data: {'deleted': confirmed},
    );
  }
}

class _Game extends Fake implements GamificationEngine {
  @override
  Future<Map<String, dynamic>?> onAppOpened(UserEntity user) async => null;
}

class _NotifierRepo extends Fake implements AuthRepositoryImpl {
  final auth = StreamController<UserEntity?>();
  String? uid = 'a';
  final calls = <String>[];
  final reauthStarted = Completer<void>();
  final reauth = Completer<Either<Failure, void>>();
  @override
  String? get currentFirebaseUid => uid;
  @override
  Stream<UserEntity?> get authStateChanges => auth.stream;
  @override
  FirestoreUserService get firestoreUser => _Firestore();
  @override
  Future<bool> ensureCurrentUserDoc(String id) async => uid == id;
  @override
  Future<Either<Failure, void>> deleteAccount({
    required String expectedUid,
  }) async {
    calls.add(expectedUid);
    return const Left(AuthenticationFailure(message: 'Session trop ancienne.'));
  }

  @override
  Future<Either<Failure, void>> reauthenticateForAccountDeletion({
    required String expectedUid,
    String? password,
  }) {
    reauthStarted.complete();
    return reauth.future;
  }
}

UserEntity _entity(String id) => UserEntity(
      id: id,
      email: 'qa@example.invalid',
      createdAt: DateTime.utc(2027),
    );
AuthRepositoryImpl _repo(
  _Firebase firebase,
  _Api api,
  _Tokens tokens, {
  _Google? google,
}) =>
    AuthRepositoryImpl(
      firebaseAuth: firebase,
      googleSignIn: google ?? _Google(),
      backendApi: api,
      tokenManager: tokens,
      firestoreUserService: _Firestore(),
    );
void main() {
  test(
      'account switch while refreshing deletion token must not send request for B',
      () async {
    final a = _User('a');
    final b = _User('b');
    final firebase = _Firebase()..currentUser = a;
    final api = _Api(firebase);
    final tokens = _Tokens();
    final pending =
        _repo(firebase, api, tokens).deleteAccount(expectedUid: 'a');
    firebase.currentUser = b;
    a.token.complete('synthetic-a');
    final result = await pending;
    expect(api.targets, isEmpty);
    expect(firebase.currentUser?.uid, 'b');
    expect(tokens.clears, 0);
    expect(result.isLeft(), isTrue);
  });
  test('confirmed deletion of A must never clear or sign out newly signed in B',
      () async {
    final a = _User('a');
    a.token.complete('synthetic-a');
    final b = _User('b');
    final firebase = _Firebase()..currentUser = a;
    final api = _Api(firebase)..barrier = Completer<void>();
    final tokens = _Tokens();
    final google = _Google();
    final pending = _repo(firebase, api, tokens, google: google)
        .deleteAccount(expectedUid: 'a');
    await api.started.future;
    expect(api.expected, ['a']);
    expect(api.targets, ['a']);
    firebase.currentUser = b;
    tokens.refresh = 'synthetic-refresh-b';
    api.barrier!.complete();
    expect((await pending).isRight(), isTrue);
    expect(firebase.currentUser?.uid, 'b');
    expect(tokens.refresh, 'synthetic-refresh-b');
    expect(tokens.clears, 0);
    expect(google.signOuts, 0);
    expect(firebase.signOuts, 0);
  });
  test('backend does not confirm deletion: preserve current account and tokens',
      () async {
    final a = _User('a');
    a.token.complete('synthetic-a');
    final firebase = _Firebase()..currentUser = a;
    final api = _Api(firebase)..confirmed = false;
    final tokens = _Tokens();
    expect(
      (await _repo(firebase, api, tokens).deleteAccount(expectedUid: 'a'))
          .isLeft(),
      isTrue,
    );
    expect(firebase.currentUser?.uid, 'a');
    expect(tokens.clears, 0);
  });
  test('verified success only cleans original owner and matching refresh',
      () async {
    final a = _User('a');
    a.token.complete('synthetic-a');
    final firebase = _Firebase()..currentUser = a;
    final api = _Api(firebase);
    final tokens = _Tokens();
    final google = _Google();
    expect(
      (await _repo(firebase, api, tokens, google: google)
              .deleteAccount(expectedUid: 'a'))
          .isRight(),
      isTrue,
    );
    expect(api.expected, ['a']);
    expect(tokens.clears, 1);
    expect(firebase.signOuts, 1);
    expect(google.signOuts, 1);
  });
  test('old reauthentication result cannot retry deletion for new account',
      () async {
    final repo = _NotifierRepo();
    final notifier = AuthNotifier(repo, gamification: _Game());
    addTearDown(notifier.dispose);
    repo.auth.add(_entity('a'));
    await Future<void>.delayed(Duration.zero);
    final pending = notifier.deleteAccount(expectedUid: 'a');
    await repo.reauthStarted.future;
    repo.uid = 'b';
    repo.auth.add(_entity('b'));
    await Future<void>.delayed(Duration.zero);
    repo.reauth.complete(const Right(null));
    expect(await pending, isFalse);
    expect(repo.calls, ['a']);
    expect(notifier.state.user?.id, 'b');
  });
  test(
      'password-needed result preserves current account and allows secure retry UI',
      () async {
    final repo = _NotifierRepo();
    final notifier = AuthNotifier(repo, gamification: _Game());
    addTearDown(notifier.dispose);
    repo.auth.add(_entity('a'));
    await Future<void>.delayed(Duration.zero);
    final pending = notifier.deleteAccount(expectedUid: 'a');
    await repo.reauthStarted.future;
    repo.reauth.complete(
      const Left(AuthenticationFailure(message: 'Mot de passe requis.')),
    );
    expect(await pending, isFalse);
    expect(notifier.state.isAuthenticated, isTrue);
    expect(notifier.state.user?.id, 'a');
    expect(notifier.state.error, 'Mot de passe requis.');
  });
}
