import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';

import '../../../../data/datasources/remote/backend_api_service.dart';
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

  factory AuthState.authenticated(UserEntity user, {String? error}) =>
      AuthState._(status: AuthStatus.authenticated, user: user, error: error);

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
  bool get hasError => error != null;

  /// True while we are still waiting for Firebase to emit its first event.
  /// The router uses this to keep the user on splash and avoid race
  /// conditions that would otherwise redirect to login prematurely.
  bool get isResolving => isInitial || isLoading;

  @override
  String toString() =>
      'AuthState(status: $status, authenticated: $isAuthenticated, hasError: $hasError)';
}

// ─────────────────────────────────────────────────────────────────────────────
// AuthNotifier
// ─────────────────────────────────────────────────────────────────────────────

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(
    this._authRepository, {
    GamificationEngine? gamification,
    DateTime Function()? activityClock,
  })  : _gamificationOverride = gamification,
        _activityClock = activityClock ?? DateTime.now,
        super(AuthState.initial()) {
    _logger.d('[Auth] Notifier created — waiting for Firebase first event');
    _bind();
  }

  final AuthRepositoryImpl _authRepository;
  final Logger _logger = Logger();
  final GamificationEngine? _gamificationOverride;

  // Only the server determines the local calendar day. Limit foreground
  // retries without treating an unavailable acknowledgement as recorded.
  final DateTime Function() _activityClock;
  bool _appForeground = true;
  int? _activityEligibleEpoch;
  String? _activityOwner;
  Object? _activityInFlight;
  DateTime? _lastActivityAttempt;
  DateTime? _lastActivityConfirmed;
  DateTime? _nextActivityCheckAt;

  StreamSubscription<UserEntity?>? _authSub;
  StreamSubscription<Map<String, dynamic>?>? _firestoreSub;
  int _profileEpoch = 0;
  int _operationEpoch = 0;
  bool _deletionInProgress = false;
  bool _profileUpdateInProgress = false;

  bool _ownsProfile(int epoch, String uid) =>
      mounted &&
      _profileEpoch == epoch &&
      state.isAuthenticated &&
      state.user?.id == uid;

  void _invalidateProfile() {
    _profileEpoch++;
    _activityEligibleEpoch = null;
    // Detach synchronously before an awaited cancellation. Overlapping
    // stream events must never share a cancellation or reinstall stale listeners.
    final subscription = _firestoreSub;
    _firestoreSub = null;
    if (subscription != null) {
      unawaited(
        subscription.cancel().catchError((Object _) {
          _logger.w('[Auth] profile subscription cancellation failed');
        }),
      );
    }
  }

  void _bind() {
    _authSub = _authRepository.authStateChanges.listen(
      (user) {
        if (!mounted) return;
        _invalidateProfile();
        if (user == null) {
          _clearActivity();
          // Preserve the sign-in operation's initial null-event behavior.
          if (state.status != AuthStatus.loading) {
            state = AuthState.unauthenticated();
          }
          return;
        }
        state = AuthState.authenticated(user);
        unawaited(_attachProfile(user, _profileEpoch));
      },
      onError: (Object error, StackTrace stack) {
        if (!mounted) return;
        _invalidateProfile();
        _clearActivity();
        _logger.w('[Auth] auth state stream failed');
        state = AuthState.unauthenticated();
      },
    );
  }

  Future<void> _attachProfile(UserEntity user, int epoch) async {
    if (!_ownsProfile(epoch, user.id)) return;
    try {
      final current = await _authRepository.ensureCurrentUserDoc(user.id);
      if (!current) return;
    } catch (_) {
      // A transient profile read/write failure must not block authentication.
      _logger.w('[Auth] profile bootstrap unavailable');
    }
    if (!_ownsProfile(epoch, user.id)) return;

    _activityEligibleEpoch = epoch;
    unawaited(_recordForegroundActivity());
    if (!_ownsProfile(epoch, user.id)) return;
    try {
      _firestoreSub =
          _authRepository.firestoreUser.userDocStream(user.id).listen(
        (data) {
          if (!_ownsProfile(epoch, user.id)) return;
          // The stream is already bound to users/{uid}; reject contradictory
          // explicit owners too, rather than merge another profile's fields.
          if (data != null &&
              ((data['id'] != null && data['id'] != user.id) ||
                  (data['userId'] != null && data['userId'] != user.id))) {
            return;
          }
          try {
            state = AuthState.authenticated(
              _authRepository.mergeWithFirestoreData(state.user!, data),
              error: state.error,
            );
          } catch (_) {
            _logger.w('[Auth] invalid profile data ignored');
          }
        },
        onError: (Object error) {
          if (_ownsProfile(epoch, user.id)) {
            _logger.w('[Auth] profile stream unavailable');
          }
        },
      );
    } catch (_) {
      if (_ownsProfile(epoch, user.id)) {
        _logger.w('[Auth] profile subscription unavailable');
      }
    }
  }

  void _clearActivity() {
    _activityOwner = null;
    _activityInFlight = null;
    _lastActivityAttempt = null;
    _lastActivityConfirmed = null;
    _nextActivityCheckAt = null;
  }

  void setAppForeground(bool foreground) {
    if (_appForeground == foreground) return;
    _appForeground = foreground;
    if (foreground) unawaited(_recordForegroundActivity());
  }

  bool _recentActivity(DateTime now, DateTime? previous, Duration gap) {
    if (previous == null) return false;
    final elapsed = now.difference(previous);
    return !elapsed.isNegative && elapsed < gap;
  }

  Future<void> _recordForegroundActivity() async {
    final user = state.user;
    final epoch = _profileEpoch;
    if (!_appForeground || _deletionInProgress || user == null ||
        _activityEligibleEpoch != epoch || !_ownsProfile(epoch, user.id)) {
      return;
    }
    if (_activityOwner != user.id) {
      _clearActivity();
      _activityOwner = user.id;
    }
    final now = _activityClock();
    final boundary = _nextActivityCheckAt;
    final crossedBoundary = boundary != null && !now.isBefore(boundary);
    final attemptedAfterBoundary = crossedBoundary &&
        _lastActivityAttempt != null && !_lastActivityAttempt!.isBefore(boundary);
    if (_activityInFlight != null ||
        ((!crossedBoundary || attemptedAfterBoundary) &&
            _recentActivity(now, _lastActivityAttempt, const Duration(seconds: 30))) ||
        (!crossedBoundary &&
            _recentActivity(now, _lastActivityConfirmed, const Duration(minutes: 15)))) {
      return;
    }
    final token = Object();
    _activityInFlight = token;
    _lastActivityAttempt = now;
    try {
      final gamification = _gamificationOverride ??
          GamificationEngine(api: BackendApiService(expectedFirebaseUid: user.id));
      final confirmation = await gamification.onAppOpened(user);
      if (identical(_activityInFlight, token) && _ownsProfile(epoch, user.id) &&
          confirmation != null) {
        _lastActivityConfirmed = _activityClock();
        // The server knows the IANA local day. A boundary that happened during
        // the current request is still useful, but a stale/malformed value
        // must not disable ordinary throttling.
        final rawBoundary = confirmation['next_activity_check_at'];
        final next = rawBoundary is String ? DateTime.tryParse(rawBoundary) : null;
        _nextActivityCheckAt = next != null && next.isUtc &&
                next.isAfter(now) && next.difference(now) <= const Duration(hours: 48)
            ? next
            : null;
      }
    } catch (_) {
      _logger.w('[Auth] activity notification unavailable');
    } finally {
      if (identical(_activityInFlight, token)) _activityInFlight = null;
    }
  }

  @override
  void dispose() {
    _operationEpoch++;
    _invalidateProfile();
    _clearActivity();
    final subscription = _authSub;
    _authSub = null;
    if (subscription != null) {
      unawaited(subscription.cancel().catchError((Object _) {}));
    }
    super.dispose();
  }

  // ── Operations ─────────────────────────────────────────────────────────────

  bool _operationCurrent(int epoch) => mounted && _operationEpoch == epoch;

  void _finishLogin(int epoch, UserEntity user) {
    if (!_operationCurrent(epoch)) return;
    if (_authRepository.currentFirebaseUid != user.id) {
      if (state.isLoading) state = AuthState.unauthenticated();
      return;
    }
    if (state.isAuthenticated && state.user?.id == user.id) return;
    state = AuthState.authenticated(user);
  }

  void _operationFailure(int epoch, String message) {
    if (!_operationCurrent(epoch)) return;
    // A competing Firebase event may already have installed a current account.
    if (state.isAuthenticated &&
        state.user?.id == _authRepository.currentFirebaseUid) {
      return;
    }
    state = AuthState.error(message);
  }

  Future<void> signInWithEmail(String email, String password) async {
    _logger.i('[Auth] signInWithEmail');
    final epoch = ++_operationEpoch;
    _invalidateProfile();
    state = AuthState.loading();
    try {
      final result = await _authRepository.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      result.fold(
        (failure) {
          _logger.e('[Auth] signIn failed');
          _operationFailure(epoch, failure.message);
        },
        (user) {
          _logger.i('[Auth] signIn success');
          _finishLogin(epoch, user);
        },
      );
    } catch (_) {
      _logger.e('[Auth] signIn unexpected error');
      _operationFailure(epoch, 'Erreur de connexion.');
    }
  }

  Future<void> signUp(
    String email,
    String password,
    String displayName,
  ) async {
    _logger.i('[Auth] signUp');
    final epoch = ++_operationEpoch;
    _invalidateProfile();
    state = AuthState.loading();
    try {
      final result = await _authRepository.signUpWithEmailAndPassword(
        email: email,
        password: password,
        displayName: displayName,
      );
      result.fold(
        (failure) {
          _logger.e('[Auth] signUp failed');
          _operationFailure(epoch, failure.message);
        },
        (user) {
          _logger.i('[Auth] signUp success');
          _finishLogin(epoch, user);
        },
      );
    } catch (_) {
      _logger.e('[Auth] signUp unexpected error');
      _operationFailure(epoch, "Erreur d'inscription.");
    }
  }

  Future<void> signInWithGoogle() async {
    _logger.i('[Auth] signInWithGoogle');
    final epoch = ++_operationEpoch;
    _invalidateProfile();
    state = AuthState.loading();
    try {
      final result = await _authRepository.signInWithGoogle();
      result.fold(
        (failure) {
          _logger.e('[Auth] Google signIn failed');
          _operationFailure(epoch, failure.message);
        },
        (user) {
          _logger.i('[Auth] Google signIn success');
          _finishLogin(epoch, user);
        },
      );
    } catch (_) {
      _logger.e('[Auth] Google signIn unexpected error');
      _operationFailure(
        epoch,
        'Erreur Google Sign-In. Vérifiez votre connexion puis réessayez.',
      );
    }
  }

  Future<void> signOut() async {
    _logger.i('[Auth] signOut');
    final epoch = ++_operationEpoch;
    _invalidateProfile();
    state = AuthState.loading();
    try {
      final result = await _authRepository.signOut();
      result.fold(
        (failure) {
          _logger.e('[Auth] signOut failed');
          _operationFailure(epoch, failure.message);
        },
        (_) {
          _logger.i('[Auth] signOut success');
          if (_operationCurrent(epoch) &&
              _authRepository.currentFirebaseUid == null) {
            state = AuthState.unauthenticated();
          }
        },
      );
    } catch (_) {
      _logger.e('[Auth] signOut unexpected error');
      _operationFailure(epoch, 'Erreur inattendue.');
    }
  }

  Future<bool> resetPassword(String email) async {
    _logger.i('[Auth] resetPassword');
    final epoch = ++_operationEpoch;
    final previous = state;
    state = AuthState.loading();
    try {
      final result = await _authRepository.sendPasswordResetEmail(email);
      return result.fold(
        (failure) {
          _operationFailure(epoch, failure.message);
          return false;
        },
        (_) {
          if (_operationCurrent(epoch) &&
              _authRepository.currentFirebaseUid == previous.user?.id) {
            state = previous;
            return true;
          }
          return false;
        },
      );
    } catch (_) {
      _operationFailure(epoch, 'Erreur inattendue.');
      return false;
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
    final uid = _authRepository.currentFirebaseUid;
    if (uid != null && state.user?.id == uid) {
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

  /// Update only editable identity fields, preserving server-owned profile data.
  Future<bool> updateProfile({
    required String expectedUid,
    String? displayName,
    String? photoUrl,
  }) async {
    if (_profileUpdateInProgress ||
        _deletionInProgress ||
        !state.isAuthenticated ||
        state.user?.id != expectedUid ||
        _authRepository.currentFirebaseUid != expectedUid) {
      return false;
    }
    _profileUpdateInProgress = true;
    final epoch = _profileEpoch;
    bool current() =>
        _ownsProfile(epoch, expectedUid) &&
        _authRepository.currentFirebaseUid == expectedUid;
    try {
      final result = await _authRepository.updateProfile(
        expectedUid: expectedUid,
        displayName: displayName,
        photoUrl: photoUrl,
      );
      if (!current()) return false;
      return result.fold(
        (failure) {
          state = AuthState.authenticated(state.user!, error: failure.message);
          return false;
        },
        (user) {
          if (user.id != expectedUid) return false;
          final hydrated = state.user!;
          state = AuthState.authenticated(
            hydrated.copyWith(
              displayName: displayName != null ? user.displayName : null,
              photoUrl: photoUrl != null ? user.photoUrl : null,
              clearPhotoUrl: photoUrl != null && user.photoUrl == null,
            ),
          );
          return true;
        },
      );
    } catch (_) {
      if (current()) {
        state = AuthState.authenticated(
          state.user!,
          error: 'Mise à jour du profil impossible.',
        );
      }
      return false;
    } finally {
      _profileUpdateInProgress = false;
    }
  }

  /// Permanently delete the current user account (Firestore doc + Firebase
  /// Auth identity). Required for App Store / Play Store compliance.
  Future<bool> deleteAccount({
    required String expectedUid,
    String? password,
  }) async {
    final previous = state.user;
    if (_deletionInProgress ||
        previous == null ||
        previous.id != expectedUid ||
        _authRepository.currentFirebaseUid != expectedUid) {
      return false;
    }
    _deletionInProgress = true;
    _operationEpoch++;
    _logger.w('[Auth] account deletion initiated');
    _invalidateProfile();
    state = AuthState.loading();
    bool sameAccount() =>
        mounted &&
        _authRepository.currentFirebaseUid == expectedUid &&
        (state.user == null || state.user?.id == expectedUid);
    void failure(String message) {
      if (!sameAccount()) return;
      final latest = state.user?.id == expectedUid ? state.user! : previous;
      _invalidateProfile();
      state = AuthState.authenticated(latest, error: message);
      unawaited(_attachProfile(latest, _profileEpoch));
    }

    try {
      var result =
          await _authRepository.deleteAccount(expectedUid: expectedUid);
      final needsRecentLogin = result.fold(
        (failure) =>
            failure.message.toLowerCase().contains('session trop ancienne') ||
            failure.message.toLowerCase().contains('reconnectez-vous'),
        (_) => false,
      );
      if (needsRecentLogin) {
        if (!sameAccount()) return false;
        final reauth = await _authRepository.reauthenticateForAccountDeletion(
          expectedUid: expectedUid,
          password: password,
        );
        if (!sameAccount()) return false;
        final reauthFailure = reauth.fold((failure) => failure, (_) => null);
        if (reauthFailure != null) {
          failure(reauthFailure.message);
          return false;
        }
        result = await _authRepository.deleteAccount(expectedUid: expectedUid);
      }
      return result.fold(
        (error) {
          failure(error.message);
          return false;
        },
        (_) {
          if (mounted &&
              (state.user == null || state.user?.id == expectedUid) &&
              (_authRepository.currentFirebaseUid == null ||
                  _authRepository.currentFirebaseUid == expectedUid)) {
            _invalidateProfile();
            state = AuthState.unauthenticated();
          }
          return true; // Only a successful backend response reaches this branch.
        },
      );
    } catch (_) {
      failure('Suppression impossible. Réessayez.');
      return false;
    } finally {
      _deletionInProgress = false;
    }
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
