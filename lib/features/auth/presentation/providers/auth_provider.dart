import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';

import '../../../../data/repositories/auth_repository_impl.dart';
import '../../../../data/services/gamification_engine.dart';
import '../../../../domain/entities/user_entity.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Auth State Machine
// ─────────────────────────────────────────────────────────────────────────────

/// Explicit lifecycle states for the authentication flow.
///
/// - [initial]:        App just started, Firebase has not yet emitted a value.
///                     Router stays on splash.
/// - [loading]:        An auth operation is in flight (sign in/up/out).
/// - [authenticated]:  A valid user is signed in.
/// - [unauthenticated]: Firebase confirmed no user is signed in.
/// - [error]:          The last operation failed; UI should surface
///                     `state.error`. The user is still treated as
///                     unauthenticated for routing purposes.
enum AuthStatus {
  initial,
  loading,
  authenticated,
  unauthenticated,
  error,
}

class AuthState {
  const AuthState._({
    required this.status,
    this.user,
    this.error,
  });

  factory AuthState.initial() => const AuthState._(status: AuthStatus.initial);

  factory AuthState.loading() => const AuthState._(status: AuthStatus.loading);

  factory AuthState.authenticated(UserEntity user) =>
      AuthState._(status: AuthStatus.authenticated, user: user);

  factory AuthState.unauthenticated() =>
      const AuthState._(status: AuthStatus.unauthenticated);

  factory AuthState.error(String message) =>
      AuthState._(status: AuthStatus.error, error: message);

  final AuthStatus status;
  final UserEntity? user;
  final String? error;

  bool get isInitial => status == AuthStatus.initial;
  bool get isLoading => status == AuthStatus.loading;
  bool get isAuthenticated =>
      status == AuthStatus.authenticated && user != null;
  bool get isUnauthenticated => status == AuthStatus.unauthenticated;
  bool get hasError => status == AuthStatus.error;

  /// True while we are still waiting for Firebase to emit its first event.
  /// The router uses this to keep the user on splash and avoid race
  /// conditions that would otherwise redirect to login prematurely.
  bool get isResolving => isInitial || isLoading;

  @override
  String toString() =>
      'AuthState(status: $status, user: ${user?.id}, error: $error)';
}

// ─────────────────────────────────────────────────────────────────────────────
// AuthNotifier
// ─────────────────────────────────────────────────────────────────────────────

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._authRepository) : super(AuthState.initial()) {
    _logger.d('[Auth] Notifier created — waiting for Firebase first event');
    _bind();
  }

  final AuthRepositoryImpl _authRepository;
  final Logger _logger = Logger();
  final GamificationEngine _gamification = GamificationEngine();

  /// Tracks which UIDs have had their daily streak recorded during this
  /// app session, so re-renders or hot reloads don't write multiple times.
  final Set<String> _dailyStreakRecorded = <String>{};

  /// Live subscription to the current user's Firestore document.
  /// Recreated on every auth state change so the listener never targets
  /// a stale uid.
  StreamSubscription<Map<String, dynamic>?>? _firestoreSub;

  void _bind() {
    _authRepository.authStateChanges.listen(
      (user) async {
        _logger.d('[Auth] authStateChanges fired: user=${user?.id}');
        // Always tear down the previous Firestore listener before reacting.
        await _firestoreSub?.cancel();
        _firestoreSub = null;

        if (user != null) {
          // 1) Surface the auth-side entity immediately so the router can
          //    redirect to /home without waiting for Firestore round-trips.
          state = AuthState.authenticated(user);

          // 2) Make sure the Firestore doc exists, then subscribe to live
          //    updates and emit hydrated entities (XP, level, badges…).
          try {
            final fbUser = FirebaseAuth.instance.currentUser;
            if (fbUser != null) {
              await _authRepository.firestoreUser.ensureUserDoc(fbUser);
            }
          } catch (e) {
            _logger.w('[Auth] ensureUserDoc failed: $e');
          }

          // 3) Daily streak: fire-and-forget, once per session per uid.
          //    The Firestore live stream below will pick up the change.
          if (!_dailyStreakRecorded.contains(user.id)) {
            _dailyStreakRecorded.add(user.id);
            unawaited(
              _gamification.onAppOpened(user).then((result) {
                if (result != null && result['countedToday'] == false) {
                  _logger.i(
                    '[Auth] server recorded activity; streak='
                    '${result['currentStreak']}',
                  );
                }
              }),
            );
          }
          _firestoreSub =
              _authRepository.firestoreUser.userDocStream(user.id).listen(
            (data) {
              if (!mounted) return;
              if (state.user == null) return;
              final hydrated = _authRepository.mergeWithFirestoreData(
                state.user!,
                data,
              );
              state = AuthState.authenticated(hydrated);
              _logger.d(
                '[Auth] hydrated user: xp=${hydrated.totalXp} '
                'lvl=${hydrated.currentLevel}',
              );
            },
            onError: (Object e) {
              _logger.w('[Auth] Firestore user stream error: $e');
            },
          );
        } else {
          // Important: if we're currently `loading` (active sign-in)
          // a `null` from Firebase's stream might briefly fire before the
          // success event. Only switch to unauthenticated if we are NOT
          // mid-operation. The success path explicitly sets authenticated.
          if (state.status != AuthStatus.loading) {
            state = AuthState.unauthenticated();
          }
        }
      },
      onError: (error, stack) {
        _logger.e('[Auth] authStateChanges error: $error');
        // Treat stream errors as unauthenticated so router can redirect.
        state = AuthState.unauthenticated();
      },
    );
  }

  @override
  void dispose() {
    _firestoreSub?.cancel();
    super.dispose();
  }

  // ── Operations ─────────────────────────────────────────────────────────────

  Future<void> signInWithEmail(String email, String password) async {
    _logger.i('[Auth] signInWithEmail: $email');
    state = AuthState.loading();
    try {
      final result = await _authRepository.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      result.fold(
        (failure) {
          _logger.e('[Auth] signIn failed: ${failure.message}');
          state = AuthState.error(failure.message);
        },
        (user) {
          _logger.i('[Auth] signIn success: ${user.id}');
          state = AuthState.authenticated(user);
        },
      );
    } catch (e, st) {
      _logger.e('[Auth] signIn unexpected error: $e\n$st');
      state = AuthState.error('Erreur de connexion (${e.runtimeType}): $e');
    }
  }

  Future<void> signUp(
    String email,
    String password,
    String displayName,
  ) async {
    _logger.i('[Auth] signUp: $email');
    state = AuthState.loading();
    try {
      final result = await _authRepository.signUpWithEmailAndPassword(
        email: email,
        password: password,
        displayName: displayName,
      );
      result.fold(
        (failure) {
          _logger.e('[Auth] signUp failed: ${failure.message}');
          state = AuthState.error(failure.message);
        },
        (user) {
          _logger.i('[Auth] signUp success: ${user.id}');
          state = AuthState.authenticated(user);
        },
      );
    } catch (e, st) {
      _logger.e('[Auth] signUp unexpected error: $e\n$st');
      state = AuthState.error("Erreur d'inscription (${e.runtimeType}): $e");
    }
  }

  Future<void> signInWithGoogle() async {
    _logger.i('[Auth] signInWithGoogle');
    state = AuthState.loading();
    try {
      final result = await _authRepository.signInWithGoogle();
      result.fold(
        (failure) {
          _logger.e('[Auth] Google signIn failed: ${failure.message}');
          state = AuthState.error(failure.message);
        },
        (user) {
          _logger.i('[Auth] Google signIn success: ${user.id}');
          state = AuthState.authenticated(user);
        },
      );
    } catch (e, st) {
      _logger.e('[Auth] Google signIn unexpected error: $e\n$st');
      state = AuthState.error(
        'Erreur Google Sign-In (${e.runtimeType}): $e. '
        'Si le problème persiste, vérifiez que le SHA-1 du keystore est '
        'enregistré dans Firebase Console.',
      );
    }
  }

  Future<void> signOut() async {
    _logger.i('[Auth] signOut');
    state = AuthState.loading();
    try {
      final result = await _authRepository.signOut();
      result.fold(
        (failure) {
          _logger.e('[Auth] signOut failed: ${failure.message}');
          state = AuthState.error(failure.message);
        },
        (_) {
          _logger.i('[Auth] signOut success');
          state = AuthState.unauthenticated();
        },
      );
    } catch (e, st) {
      _logger.e('[Auth] signOut unexpected error: $e\n$st');
      state = AuthState.error('Erreur inattendue: $e');
    }
  }

  Future<void> resetPassword(String email) async {
    _logger.i('[Auth] resetPassword: $email');
    final previous = state;
    state = AuthState.loading();
    try {
      final result = await _authRepository.sendPasswordResetEmail(email);
      result.fold(
        (failure) => state = AuthState.error(failure.message),
        (_) => state = previous, // Keep previous (most likely unauthenticated)
      );
    } catch (e) {
      state = AuthState.error('Erreur inattendue: $e');
    }
  }

  /// Clear an error state without changing the underlying auth status.
  ///
  /// Previously this forced [AuthStatus.unauthenticated], which silently
  /// signed-out an already-authenticated user when a secondary operation
  /// failed. Now we keep the actual user state if it exists, and only fall
  /// back to `unauthenticated` when truly no user is signed in.
  void clearError() {
    if (!state.hasError) return;
    final fb = FirebaseAuth.instance.currentUser;
    if (fb != null && state.user != null) {
      state = AuthState.authenticated(state.user!);
    } else {
      state = AuthState.unauthenticated();
    }
  }

  /// Return the current Firebase ID token, refreshing if needed.
  Future<String?> getIdToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    return user.getIdToken();
  }

  /// Update the user's profile (displayName / photoUrl).
  /// Returns `true` on success, sets [AuthState.error] on failure.
  Future<bool> updateProfile({String? displayName, String? photoUrl}) async {
    _logger.i('[Auth] updateProfile name=$displayName photo=$photoUrl');
    final result = await _authRepository.updateProfile(
      displayName: displayName,
      photoUrl: photoUrl,
    );
    return result.fold(
      (failure) {
        state = AuthState.error(failure.message);
        return false;
      },
      (user) {
        state = AuthState.authenticated(user);
        return true;
      },
    );
  }

  /// Permanently delete the current user account (Firestore doc + Firebase
  /// Auth identity). Required for App Store / Play Store compliance.
  Future<bool> deleteAccount({String? password}) async {
    _logger.w('[Auth] deleteAccount initiated');
    state = AuthState.loading();
    var result = await _authRepository.deleteAccount();
    final needsRecentLogin = result.fold(
      (failure) => failure.message.toLowerCase().contains('session trop ancienne') ||
          failure.message.toLowerCase().contains('reconnectez-vous'),
      (_) => false,
    );
    if (needsRecentLogin) {
      final reauth = await _authRepository.reauthenticateForAccountDeletion(
        password: password,
      );
      final reauthFailure = reauth.fold((failure) => failure, (_) => null);
      if (reauthFailure != null) {
        state = AuthState.error(reauthFailure.message);
        return false;
      }
      result = await _authRepository.deleteAccount();
    }
    return result.fold(
      (failure) {
        state = AuthState.error(failure.message);
        return false;
      },
      (_) {
        state = AuthState.unauthenticated();
        return true;
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Providers
// ─────────────────────────────────────────────────────────────────────────────

final authRepositoryProvider = Provider<AuthRepositoryImpl>((ref) {
  return AuthRepositoryImpl();
});

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final repository = ref.watch(authRepositoryProvider);
  return AuthNotifier(repository);
});
