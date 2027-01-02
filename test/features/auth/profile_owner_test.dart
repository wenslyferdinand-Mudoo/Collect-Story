import 'dart:async';

import 'package:collect_story/core/errors/failures.dart';
import 'package:collect_story/core/services/token_manager.dart';
import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/datasources/remote/firestore_user_service.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/data/services/gamification_engine.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:collect_story/features/profile/presentation/screens/edit_profile_screen.dart';
import 'package:dartz/dartz.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';

class _Repo extends Fake implements AuthRepositoryImpl {
  final events = StreamController<UserEntity?>();
  String? uid = 'a';
  Completer<Either<Failure, UserEntity>>? result;
  int updates = 0;
  @override
  Stream<UserEntity?> get authStateChanges => events.stream;
  @override
  String? get currentFirebaseUid => uid;
  @override
  Future<bool> ensureCurrentUserDoc(String uid) async => false;
  @override
  Future<Either<Failure, UserEntity>> updateProfile({
    required String expectedUid,
    String? displayName,
    String? photoUrl,
  }) async {
    updates++;
    if (result != null) return result!.future;
    return Right(_entity(expectedUid, name: displayName, xp: 0));
  }
}

class _Game extends Fake implements GamificationEngine {}

class _SeededAuth extends AuthNotifier {
  _SeededAuth(_Repo super.repo) : super(gamification: _Game()) {
    state = AuthState.authenticated(_entity('a', name: 'A'));
  }
}

UserEntity _entity(String id, {String? name, String? photoUrl, int xp = 123}) =>
    UserEntity(
      id: id,
      email: 'qa@example.invalid',
      createdAt: DateTime.utc(2027),
      displayName: name,
      photoUrl: photoUrl,
      totalXp: xp,
      currentLevel: 3,
      isPremium: true,
    );

class _User extends Fake implements User {
  _User(this.uid);
  @override
  final String uid;
  final pending = Completer<void>();
  String? photo = 'https://synthetic.invalid/avatar.png';
  bool ignorePhotoUpdate = false;
  final photoUpdates = <String?>[];
  @override
  String? get photoURL => photo;
  @override
  String? get displayName => 'QA';
  @override
  String? get email => 'qa@example.invalid';
  @override
  UserMetadata get metadata => UserMetadata(null, null);
  @override
  Future<void> updatePhotoURL(String? value) async {
    photoUpdates.add(value);
    if (!ignorePhotoUpdate) photo = value;
  }

  @override
  Future<void> updateDisplayName(String? displayName) => pending.future;
  @override
  Future<void> reload() async {}
}

class _Firebase extends Fake implements FirebaseAuth {
  @override
  User? currentUser;
}

class _Google extends Fake implements GoogleSignIn {}

class _Tokens extends Fake implements TokenManager {}

class _Backend extends Fake implements BackendApiService {}

class _Firestore extends Fake implements FirestoreUserService {
  final targets = <String>[];
  final patches = <Map<String, dynamic>>[];
  bool fail = false;
  @override
  Future<void> updateUserDoc(String uid, Map<String, dynamic> patch) async {
    targets.add(uid);
    patches.add(patch);
    if (fail) throw StateError('synthetic mirror failure');
  }
}

void main() {
  test('auth-only save must preserve hydrated progression', () async {
    final repo = _Repo();
    final auth = AuthNotifier(repo, gamification: _Game());
    addTearDown(auth.dispose);
    repo.events.add(_entity('a', name: 'Old'));
    await Future<void>.delayed(Duration.zero);
    expect(
      await auth.updateProfile(expectedUid: 'a', displayName: 'New Name'),
      isTrue,
    );
    expect(auth.state.user?.totalXp, 123);
    expect(auth.state.user?.currentLevel, 3);
    expect(auth.state.user?.isPremium, isTrue);
    expect(auth.state.user?.displayName, 'New Name');
  });
  test('switch to B during profile update never publishes A or overwrites B',
      () async {
    final repo = _Repo()..result = Completer();
    final auth = AuthNotifier(repo, gamification: _Game());
    addTearDown(auth.dispose);
    repo.events.add(_entity('a'));
    await Future<void>.delayed(Duration.zero);
    final pending =
        auth.updateProfile(expectedUid: 'a', displayName: 'Changed');
    repo.uid = 'b';
    repo.events.add(_entity('b', name: 'B'));
    await Future<void>.delayed(Duration.zero);
    repo.result!.complete(Right(_entity('a', name: 'Changed', xp: 0)));
    expect(await pending, isFalse);
    expect(auth.state.user?.id, 'b');
    expect(auth.state.user?.displayName, 'B');
    expect(
      await auth.updateProfile(expectedUid: 'a', displayName: 'Stale'),
      isFalse,
    );
    expect(repo.updates, 1);
  });
  test('failed update preserves authenticated account and error feedback',
      () async {
    final repo = _Repo()..result = Completer();
    final auth = AuthNotifier(repo, gamification: _Game());
    addTearDown(auth.dispose);
    repo.events.add(_entity('a'));
    await Future<void>.delayed(Duration.zero);
    final pending =
        auth.updateProfile(expectedUid: 'a', displayName: 'Changed');
    repo.result!
        .complete(const Left(AuthenticationFailure(message: 'Unavailable')));
    expect(await pending, isFalse);
    expect(auth.state.isAuthenticated, isTrue);
    expect(auth.state.user?.totalXp, 123);
    expect(auth.state.error, 'Unavailable');
  });
  test('repo never mirrors or returns B after A update suspension', () async {
    final a = _User('a');
    final firebase = _Firebase()..currentUser = a;
    final fs = _Firestore();
    final repo = AuthRepositoryImpl(
      firebaseAuth: firebase,
      googleSignIn: _Google(),
      tokenManager: _Tokens(),
      backendApi: _Backend(),
      firestoreUserService: fs,
    );
    final pending =
        repo.updateProfile(expectedUid: 'a', displayName: 'Changed');
    firebase.currentUser = _User('b');
    a.pending.complete();
    expect((await pending).isLeft(), isTrue);
    expect(fs.targets, isEmpty);
    expect(firebase.currentUser?.uid, 'b');
  });
  test('Firestore mirror failure is not announced as complete', () async {
    final a = _User('a');
    a.pending.complete();
    final firebase = _Firebase()..currentUser = a;
    final fs = _Firestore()..fail = true;
    final repo = AuthRepositoryImpl(
      firebaseAuth: firebase,
      googleSignIn: _Google(),
      tokenManager: _Tokens(),
      backendApi: _Backend(),
      firestoreUserService: fs,
    );
    final result =
        await repo.updateProfile(expectedUid: 'a', displayName: 'Changed');
    expect(fs.targets, ['a']);
    expect(result.isLeft(), isTrue);
    expect(
      result.fold((failure) => failure.message, (_) => ''),
      contains('synchronisation Firestore non confirmée'),
    );
  });
  test('invalid photo URL is refused without profile writes', () async {
    final a = _User('a');
    final firebase = _Firebase()..currentUser = a;
    final fs = _Firestore();
    final repo = AuthRepositoryImpl(
      firebaseAuth: firebase,
      googleSignIn: _Google(),
      tokenManager: _Tokens(),
      backendApi: _Backend(),
      firestoreUserService: fs,
    );
    expect(
      (await repo.updateProfile(
        expectedUid: 'a',
        photoUrl: 'http://example.invalid/a',
      ))
          .isLeft(),
      isTrue,
    );
    expect(fs.targets, isEmpty);
  });
  testWidgets('stale editor hides fields after account switch', (tester) async {
    final repo = _Repo();
    final auth = _SeededAuth(repo);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith((ref) => auth)],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const EditProfileScreen(),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(TextFormField), findsNWidgets(2));
    repo.uid = 'b';
    repo.events.add(_entity('b', name: 'B'));
    await tester.pump();
    await tester.pump();
    expect(auth.state.user?.id, 'b');
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('Le compte a changé. Rouvrez le profil.'), findsOneWidget);
    expect(repo.updates, 0);
  });
  test(
      'explicit avatar removal clears Firebase and Firestore, not other fields',
      () async {
    final a = _User('a');
    final firebase = _Firebase()..currentUser = a;
    final fs = _Firestore();
    final repo = AuthRepositoryImpl(
        firebaseAuth: firebase,
        googleSignIn: _Google(),
        tokenManager: _Tokens(),
        backendApi: _Backend(),
        firestoreUserService: fs,);
    final result = await repo.updateProfile(expectedUid: 'a', photoUrl: '');
    expect(result.isRight(), isTrue);
    expect(a.photoUpdates, [null]);
    expect(fs.patches.single, {'photoUrl': null});
    expect(
        result.getOrElse(() => throw StateError('failure')).photoUrl, isNull,);
  });

  test(
      'confirmed avatar removal is reflected in hydrated profile without losing XP',
      () async {
    final repo = _Repo();
    final auth = AuthNotifier(repo, gamification: _Game());
    addTearDown(auth.dispose);
    repo.events
        .add(_entity('a', photoUrl: 'https://synthetic.invalid/avatar.png'));
    await Future<void>.delayed(Duration.zero);
    expect(await auth.updateProfile(expectedUid: 'a', photoUrl: ''), true);
    expect(auth.state.user?.photoUrl, isNull);
    expect(auth.state.user?.totalXp, 123);
    expect(auth.state.user?.isPremium, true);
  });

  test(
      'explicit null Firestore photo clears old identity, absent field preserves it',
      () {
    final repo = AuthRepositoryImpl(
        firebaseAuth: _Firebase(),
        googleSignIn: _Google(),
        tokenManager: _Tokens(),
        backendApi: _Backend(),
        firestoreUserService: _Firestore(),);
    final base = _entity('a', photoUrl: 'https://synthetic.invalid/avatar.png');
    expect(
        repo.mergeWithFirestoreData(base, {'photoUrl': null}).photoUrl, isNull,);
    expect(repo.mergeWithFirestoreData(base, {'totalXP': 1}).photoUrl,
        base.photoUrl,);
  });
  test(
      'unconfirmed photo removal does not publish a false Firestore confirmation',
      () async {
    final a = _User('a')..ignorePhotoUpdate = true;
    final fs = _Firestore();
    final repo = AuthRepositoryImpl(
        firebaseAuth: _Firebase()..currentUser = a,
        googleSignIn: _Google(),
        tokenManager: _Tokens(),
        backendApi: _Backend(),
        firestoreUserService: fs,);
    final result = await repo.updateProfile(expectedUid: 'a', photoUrl: '');
    expect(result.isLeft(), true);
    expect(fs.patches, isEmpty);
    expect(a.photo, isNotNull);
  });
}
