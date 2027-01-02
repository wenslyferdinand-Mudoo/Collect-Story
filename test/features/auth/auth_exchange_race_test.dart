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
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Meta extends Fake implements UserMetadata {
  @override
  DateTime? get creationTime => DateTime.utc(2027);
  @override
  DateTime? get lastSignInTime => DateTime.utc(2027);
}

class _User extends Fake implements User {
  _User(this.uid);
  @override
  final String uid;
  @override
  String? get email => 'qa@example.invalid';
  @override
  String? get displayName => 'Synthetic';
  @override
  String? get photoURL => null;
  @override
  UserMetadata get metadata => _Meta();
  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async =>
      'synthetic-$uid';
}

class _Credential extends Fake implements UserCredential {
  _Credential(this.user);
  @override
  final User? user;
}

class _LogCapture extends LogOutput {
  final lines = <String>[];
  @override
  void output(OutputEvent event) => lines.addAll(event.lines);
}

class _Firebase extends Fake implements FirebaseAuth {
  String? signInErrorCode;
  bool resetFails = false;
  String resetCode = 'internal-error';
  @override
  Future<void> sendPasswordResetEmail({required String email, ActionCodeSettings? actionCodeSettings}) async {
    if (resetFails) throw FirebaseAuthException(code: resetCode, message: 'SYNTHETIC_PRIVATE_MARKER');
  }

  @override
  User? currentUser;
  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    if (signInErrorCode != null) {
      throw FirebaseAuthException(code: signInErrorCode!, message: 'SYNTHETIC_PRIVATE_MARKER');
    }
    currentUser = _User(email);
    return _Credential(currentUser);
  }

  @override
  Future<void> signOut() async {
    currentUser = null;
  }
}

class _Google extends Fake implements GoogleSignIn {
  @override
  Future<GoogleSignInAccount?> signOut() async => null;
}

class _Firestore extends Fake implements FirestoreUserService {}

class _Api extends Fake implements BackendApiService {
  final started = Completer<void>();
  final response = Completer<Response<Map<String, dynamic>>>();
  final logoutStarted = Completer<void>();
  final logoutBarrier = Completer<void>();
  @override
  Future<Response<void>> logout(
    String refreshToken, {
    required String expectedAccessToken,
  }) async {
    logoutStarted.complete();
    await logoutBarrier.future;
    return Response(
      requestOptions: RequestOptions(path: '/api/v1/auth/logout'),
      statusCode: 200,
    );
  }

  @override
  Future<Response<Map<String, dynamic>>> loginWithFirebase(String token) {
    started.complete();
    return response.future;
  }
}

Response<Map<String, dynamic>> _tokens(String uid) => Response(
      requestOptions: RequestOptions(path: '/api/v1/auth/firebase'),
      statusCode: 200,
      data: {
        'user_id': uid,
        'token_type': 'bearer',
        'access_token': 'fake-access-$uid',
        'refresh_token': 'fake-refresh-$uid',
        'expires_in': 1800,
      },
    );

class _NotifierRepo extends Fake implements AuthRepositoryImpl {
  String? uid;
  final states = StreamController<UserEntity?>();
  final login = Completer<Either<Failure, UserEntity>>();
  @override
  String? get currentFirebaseUid => uid;
  @override
  Stream<UserEntity?> get authStateChanges => states.stream;
  @override
  Future<bool> ensureCurrentUserDoc(String uid) async => false;
  @override
  Future<Either<Failure, UserEntity>> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) =>
      login.future;
  @override
  Future<Either<Failure, void>> signOut() async {
    uid = null;
    states.add(null);
    return const Right(null);
  }
}

class _Game extends Fake implements GamificationEngine {}
class _GoogleErrorRepo extends _NotifierRepo {
  @override
  Future<Either<Failure, UserEntity>> signInWithGoogle() async =>
      throw StateError('SYNTHETIC_PRIVATE_GOOGLE_ERROR');
}


UserEntity _entity(String id) => UserEntity(
      id: id,
      email: 'qa@example.invalid',
      createdAt: DateTime.utc(2027),
    );
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });
  test('unexpected Google auth error is not displayed or logged raw', () async {
    final output = <String>[];
    final repo = _GoogleErrorRepo();
    late AuthNotifier notifier;
    await runZoned(() async {
      notifier = AuthNotifier(repo, gamification: _Game());
      await notifier.signInWithGoogle();
    }, zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) {
      output.add(line);
    },),);
    addTearDown(notifier.dispose);
    addTearDown(repo.states.close);
    expect(notifier.state.error, isNot(contains('SYNTHETIC_PRIVATE_GOOGLE_ERROR')));
    expect(output.join(' '), isNot(contains('SYNTHETIC_PRIVATE_GOOGLE_ERROR')));
  });
  test('password reset never logs email or reveals raw SDK error', () async {
    final firebase = _Firebase();
    final output = _LogCapture();
    final repo = AuthRepositoryImpl(
      firebaseAuth: firebase, googleSignIn: _Google(),
      backendApi: _Api(), tokenManager: TokenManager(),
      firestoreUserService: _Firestore(),
      logger: Logger(printer: SimplePrinter(), output: output),
    );
    expect((await repo.sendPasswordResetEmail('synthetic-private@example.invalid')).isRight(), isTrue);
    expect(output.lines.join(' '), isNot(contains('synthetic-private@example.invalid')));
    firebase.resetFails = true;
    final result = await repo.sendPasswordResetEmail('synthetic-private@example.invalid');
    expect(result.fold((f) => f.message, (_) => ''), isNot(contains('SYNTHETIC_PRIVATE_MARKER')));
    expect(output.lines.join(' '), isNot(contains('SYNTHETIC_PRIVATE_MARKER')));
  });
  test('password recovery treats unknown account without enumeration', () async {
    final firebase = _Firebase()
      ..resetFails = true
      ..resetCode = 'user-not-found';
    final output = _LogCapture();
    final repo = AuthRepositoryImpl(
      firebaseAuth: firebase,
      googleSignIn: _Google(),
      backendApi: _Api(),
      tokenManager: TokenManager(),
      firestoreUserService: _Firestore(),
      logger: Logger(printer: SimplePrinter(), output: output),
    );
    final result = await repo.sendPasswordResetEmail('synthetic-unknown@example.invalid');
    expect(result.isRight(), isTrue);
    expect(output.lines.join(' '), isNot(contains('user-not-found')));
    expect(output.lines.join(' '), isNot(contains('synthetic-unknown@example.invalid')));
  });
  test('login errors do not distinguish account existence or password validity', () async {
    final firebase = _Firebase();
    final output = _LogCapture();
    final repo = AuthRepositoryImpl(
      firebaseAuth: firebase,
      googleSignIn: _Google(),
      backendApi: _Api(),
      tokenManager: TokenManager(),
      firestoreUserService: _Firestore(),
      logger: Logger(printer: SimplePrinter(), output: output),
    );
    final messages = <String>[];
    for (final code in ['user-not-found', 'wrong-password', 'invalid-credential', 'user-disabled']) {
      firebase.signInErrorCode = code;
      final result = await repo.signInWithEmailAndPassword(email: 'synthetic@example.invalid', password: 'synthetic');
      messages.add(result.fold((f) => f.message, (_) => 'UNEXPECTED_SUCCESS'));
    }
    expect(messages.toSet(), {'Connexion impossible. Vérifiez vos identifiants.'});
    final logs = output.lines.join(' ');
    expect(logs, isNot(contains('user-not-found')));
    expect(logs, isNot(contains('wrong-password')));
    expect(logs, isNot(contains('SYNTHETIC_PRIVATE_MARKER')));
  });

  test('late JWT exchange must not restore credentials after Firebase logout',
      () async {
    final firebase = _Firebase();
    final api = _Api();
    final tokens = TokenManager();
    final repo = AuthRepositoryImpl(
      firebaseAuth: firebase,
      googleSignIn: _Google(),
      backendApi: api,
      tokenManager: tokens,
      firestoreUserService: _Firestore(),
    );
    final pending =
        repo.signInWithEmailAndPassword(email: 'a', password: 'synthetic');
    await api.started.future;
    await firebase.signOut();
    await tokens.clearTokens();
    api.response.complete(_tokens('a'));
    final result = await pending;
    expect(await tokens.getRefreshToken(), isNull);
    expect(result.isLeft(), isTrue);
  });
  test('out-of-order initial exchanges cannot overwrite newer login', () async {
    final firebase = _Firebase();
    final apiA = _Api();
    final apiB = _Api();
    final tokens = TokenManager();
    AuthRepositoryImpl repo(_Api api) => AuthRepositoryImpl(
          firebaseAuth: firebase,
          googleSignIn: _Google(),
          backendApi: api,
          tokenManager: TokenManager(),
          firestoreUserService: _Firestore(),
        );
    final pendingA = repo(apiA)
        .signInWithEmailAndPassword(email: 'a', password: 'synthetic');
    await apiA.started.future;
    final pendingB = repo(apiB)
        .signInWithEmailAndPassword(email: 'b', password: 'synthetic');
    await apiB.started.future;
    apiB.response.complete(_tokens('b'));
    expect((await pendingB).isRight(), isTrue);
    apiA.response.complete(_tokens('a'));
    expect((await pendingA).isLeft(), isTrue);
    expect(await tokens.getRefreshToken(), 'fake-refresh-b');
    expect(firebase.currentUser?.uid, 'b');
  });
  test('JWT response for different owner is invalid even if signed in',
      () async {
    final firebase = _Firebase();
    final api = _Api();
    final tokens = TokenManager();
    final repo = AuthRepositoryImpl(
      firebaseAuth: firebase,
      googleSignIn: _Google(),
      backendApi: api,
      tokenManager: tokens,
      firestoreUserService: _Firestore(),
    );
    final pending =
        repo.signInWithEmailAndPassword(email: 'a', password: 'synthetic');
    await api.started.future;
    api.response.complete(_tokens('b'));
    expect((await pending).isLeft(), isTrue);
    expect(await tokens.getRefreshToken(), isNull);
  });
  test('late signout cannot clear or sign out newer Firebase login', () async {
    final firebase = _Firebase()..currentUser = _User('a');
    final apiA = _Api();
    final apiB = _Api();
    final tokens = TokenManager();
    await tokens.saveTokens(
      accessToken: 'fake-access-a',
      refreshToken: 'fake-refresh-a',
    );
    AuthRepositoryImpl repo(_Api api) => AuthRepositoryImpl(
          firebaseAuth: firebase,
          googleSignIn: _Google(),
          backendApi: api,
          tokenManager: TokenManager(),
          firestoreUserService: _Firestore(),
        );
    final logout = repo(apiA).signOut();
    await apiA.logoutStarted.future;
    final login = repo(apiB)
        .signInWithEmailAndPassword(email: 'b', password: 'synthetic');
    await apiB.started.future;
    apiB.response.complete(_tokens('b'));
    expect((await login).isRight(), isTrue);
    apiA.logoutBarrier.complete();
    expect((await logout).isLeft(), isTrue);
    expect(firebase.currentUser?.uid, 'b');
    expect(await tokens.getRefreshToken(), 'fake-refresh-b');
  });
  test('obsolete notifier login success does not resurrect signed-out state',
      () async {
    final repo = _NotifierRepo();
    final notifier = AuthNotifier(repo, gamification: _Game());
    addTearDown(notifier.dispose);
    final login = notifier.signInWithEmail('a', 'qa');
    await notifier.signOut();
    repo.login.complete(Right(_entity('a')));
    await login;
    expect(notifier.state.isUnauthenticated, isTrue);
  });
  test('old notifier login failure preserves a newer Firebase account',
      () async {
    final repo = _NotifierRepo();
    final notifier = AuthNotifier(repo, gamification: _Game());
    addTearDown(notifier.dispose);
    final login = notifier.signInWithEmail('a', 'qa');
    repo.uid = 'b';
    repo.states.add(_entity('b'));
    await Future<void>.delayed(Duration.zero);
    repo.login
        .complete(const Left(AuthenticationFailure(message: 'superseded')));
    await login;
    expect(notifier.state.user?.id, 'b');
    expect(notifier.state.isAuthenticated, isTrue);
  });
}
