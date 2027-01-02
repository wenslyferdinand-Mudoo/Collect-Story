import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:logger/logger.dart';

import '../../core/errors/failures.dart';
import '../../core/services/token_manager.dart';
import '../../core/utils/profile_photo.dart';
import '../../domain/entities/badge_entity.dart';
import '../../domain/entities/user_entity.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/remote/backend_api_service.dart';
import '../datasources/remote/firestore_user_service.dart';

/// Implementation of [AuthRepository] using Firebase Auth + Backend JWT
class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({
    FirebaseAuth? firebaseAuth,
    GoogleSignIn? googleSignIn,
    Logger? logger,
    BackendApiService? backendApi,
    TokenManager? tokenManager,
    FirestoreUserService? firestoreUserService,
  })  : _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance,
        _googleSignIn = googleSignIn ?? GoogleSignIn(),
        _logger = logger ?? Logger(),
        _backendApi = backendApi ?? BackendApiService(),
        _tokenManager = tokenManager ?? TokenManager(),
        _firestoreUserService = firestoreUserService ?? FirestoreUserService();
  final FirebaseAuth _firebaseAuth;
  final GoogleSignIn _googleSignIn;
  final Logger _logger;
  final BackendApiService _backendApi;
  final TokenManager _tokenManager;
  final FirestoreUserService _firestoreUserService;

  /// Exposed so [AuthNotifier] can subscribe to live user-doc updates.
  FirestoreUserService get firestoreUser => _firestoreUserService;
  String? get currentFirebaseUid => _firebaseAuth.currentUser?.uid;

  bool _ownsAttempt(int attempt, String? uid) =>
      _tokenManager.isAuthAttemptCurrent(attempt) && currentFirebaseUid == uid;
  static const _changedAccount =
      AuthenticationFailure(message: 'La session a changé. Réessayez.');

  /// Bootstrap only the exact Firebase identity represented by an auth event.
  Future<bool> ensureCurrentUserDoc(String uid) async {
    final user = _firebaseAuth.currentUser;
    if (user == null || user.uid != uid) return false;
    await _firestoreUserService.ensureUserDoc(user);
    return _firebaseAuth.currentUser?.uid == uid;
  }

  @override
  Future<bool> isSignedIn() async {
    try {
      final user = _firebaseAuth.currentUser;
      return user != null;
    } catch (_) {
      _logger.e('Error checking sign in status');
      return false;
    }
  }

  @override
  Stream<UserEntity?> get authStateChanges {
    return _firebaseAuth.authStateChanges().map((user) {
      if (user == null) return null;
      return _mapFirebaseUserToEntity(user);
    }); // Propagate stream errors to AuthNotifier, which invalidates account state.
  }

  @override
  Future<Either<Failure, UserEntity?>> getCurrentUser() async {
    try {
      final user = _firebaseAuth.currentUser;
      if (user == null) {
        return const Right(null);
      }
      return Right(_mapFirebaseUserToEntity(user));
    } catch (_) {
      _logger.e('Error getting current user');
      return const Left(
        AuthenticationFailure(message: 'Failed to get current user'),
      );
    }
  }

  @override
  Future<Either<Failure, UserEntity>> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final attempt = _tokenManager.beginAuthAttempt();
    try {
      final credential = await _firebaseAuth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (credential.user == null) {
        return const Left(AuthenticationFailure(message: 'Sign in failed'));
      }

      final user = credential.user!;
      if (!_ownsAttempt(attempt, user.uid)) return const Left(_changedAccount);
      final backendResult = await _exchangeFirebaseTokenForJWT(user, attempt);
      if (!_ownsAttempt(attempt, user.uid)) return const Left(_changedAccount);
      if (backendResult.isLeft()) {
        return await backendResult.fold(
          (failure) async => Left(failure),
          (_) async => Right(_mapFirebaseUserToEntity(credential.user!)),
        );
      }

      return Right(_mapFirebaseUserToEntity(credential.user!));
    } on FirebaseAuthException catch (e) {
      _logger.e('Firebase Auth Error: ${_safeFirebaseCode(e.code)}');
      return Left(_mapFirebaseAuthError(e));
    } catch (_) {
      _logger.e('Error signing in');
      return Left(
        AuthenticationFailure(
          message:
              'Connexion impossible. Vérifiez votre connexion.',
        ),
      );
    }
  }

  @override
  Future<Either<Failure, UserEntity>> signUpWithEmailAndPassword({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final attempt = _tokenManager.beginAuthAttempt();
    try {
      final credential = await _firebaseAuth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (credential.user == null) {
        return const Left(AuthenticationFailure(message: 'Sign up failed'));
      }

      final user = credential.user!;
      if (!_ownsAttempt(attempt, user.uid)) return const Left(_changedAccount);
      await user.updateDisplayName(displayName);
      if (!_ownsAttempt(attempt, user.uid)) return const Left(_changedAccount);
      await user.reload();
      if (!_ownsAttempt(attempt, user.uid)) return const Left(_changedAccount);
      // Preserve best-effort exchange for registration; never return a different UID.
      await _exchangeFirebaseTokenForJWT(user, attempt);
      if (!_ownsAttempt(attempt, user.uid)) return const Left(_changedAccount);
      return Right(_mapFirebaseUserToEntity(_firebaseAuth.currentUser!));
    } on FirebaseAuthException catch (e) {
      _logger.e('Firebase Auth Error: ${_safeFirebaseCode(e.code)}');
      return Left(_mapFirebaseAuthError(e));
    } catch (_) {
      _logger.e('Error signing up');
      return Left(
        AuthenticationFailure(
          message:
              'Inscription impossible. Vérifiez votre connexion.',
        ),
      );
    }
  }

  @override
  Future<Either<Failure, UserEntity>> signInWithGoogle() async {
    final attempt = _tokenManager.beginAuthAttempt();
    try {
      _logger.i('[Auth] Google Sign-In started');

      // Make sure no stale session leaks into a new attempt
      try {
        await _googleSignIn.signOut();
      } catch (_) {/* ignore */}

      if (!_tokenManager.isAuthAttemptCurrent(attempt)) {
        return const Left(_changedAccount);
      }
      final googleUser = await _googleSignIn.signIn();

      if (googleUser == null) {
        _logger.w('[Auth] Google Sign-In cancelled by user');
        return const Left(
          AuthenticationFailure(message: 'Google sign in cancelled'),
        );
      }

      _logger.i('[Auth] Google account selected');

      final googleAuth = await googleUser.authentication;
      if (!_tokenManager.isAuthAttemptCurrent(attempt)) {
        return const Left(_changedAccount);
      }

      if (googleAuth.idToken == null || googleAuth.idToken!.isEmpty) {
        _logger.e(
          '[Auth] Google idToken is NULL. This almost always means the '
          'SHA-1/SHA-256 fingerprint of the debug keystore is NOT registered '
          'in Firebase Console for package com.wensly.collectstory, OR the '
          'google-services.json was not regenerated after adding the SHA. '
          'Check the configured Google Sign-In client.',
        );
        return const Left(
          AuthenticationFailure(
            message:
                'Google Sign-In configuration error. The SHA-1 fingerprint is '
                'not registered in Firebase Console. Please contact support.',
          ),
        );
      }

      _logger.i('[Auth] Google credentials received');

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      _logger.i('[Auth] Firebase credential created');

      final userCredential =
          await _firebaseAuth.signInWithCredential(credential);

      if (userCredential.user == null) {
        return const Left(
          AuthenticationFailure(message: 'Google sign in failed'),
        );
      }

      final user = userCredential.user!;
      if (!_ownsAttempt(attempt, user.uid)) return const Left(_changedAccount);
      await _exchangeFirebaseTokenForJWT(user, attempt);
      if (!_ownsAttempt(attempt, user.uid)) return const Left(_changedAccount);
      return Right(_mapFirebaseUserToEntity(user));
    } on FirebaseAuthException catch (e) {
      _logger.e('[Auth] FirebaseAuthException: ${_safeFirebaseCode(e.code)}');
      return Left(_mapFirebaseAuthError(e));
    } on PlatformException catch (e) {
      // This is what google_sign_in throws for ApiException: 10, network, etc.
      _logger.e('[Auth] PlatformException during Google Sign-In');
      return Left(_mapGoogleSignInPlatformError(e));
    } catch (_) {
      _logger.e('[Auth] Unexpected Google Sign-In error');
      return Left(
        const AuthenticationFailure(message: 'Google Sign-In impossible. Réessayez.'),
      );
    }
  }

  @override
  Future<Either<Failure, UserEntity>> signInWithApple() async {
    // Requires Sign in with Apple capability + sign_in_with_apple package setup on iOS
    return const Left(
      AuthenticationFailure(message: 'Apple Sign In not implemented yet'),
    );
  }

  @override
  Future<Either<Failure, void>> signOut() async {
    final uid = currentFirebaseUid;
    final attempt = _tokenManager.beginAuthAttempt();
    try {
      try {
        final refresh = await _tokenManager.getRefreshToken();
        final access = await _tokenManager.getAccessToken();
        if (!_ownsAttempt(attempt, uid)) return const Left(_changedAccount);
        if (refresh != null &&
            refresh.isNotEmpty &&
            access != null &&
            access.isNotEmpty) {
          await _backendApi.logout(refresh, expectedAccessToken: access);
        }
      } catch (_) {
        _logger.w('[Auth] Backend logout unavailable');
      }
      if (!_ownsAttempt(attempt, uid)) return const Left(_changedAccount);
      final cleared = await _tokenManager.clearTokensForAuthAttempt(
        attempt: attempt,
        ownerStillCurrent: () => currentFirebaseUid == uid,
      );
      if (!cleared || !_ownsAttempt(attempt, uid)) {
        return const Left(_changedAccount);
      }
      await Future.wait([_firebaseAuth.signOut(), _googleSignIn.signOut()]);
      if (!_tokenManager.isAuthAttemptCurrent(attempt) ||
          currentFirebaseUid != null) {
        return const Left(_changedAccount);
      }
      return const Right(null);
    } catch (_) {
      return const Left(AuthenticationFailure(message: 'Failed to sign out'));
    }
  }

  @override
  Future<Either<Failure, void>> sendPasswordResetEmail(String email) async {
    try {
      await _firebaseAuth.sendPasswordResetEmail(email: email);
      _logger.i('Password reset request completed');
      return const Right(null);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') {
        // Keep the same acknowledgement for unknown addresses; the screen
        // explicitly states a link is sent only if an account exists.
        _logger.i('Password reset request completed');
        return const Right(null);
      }
      _logger.e('Firebase Auth Error: ${_safeFirebaseCode(e.code)}');
      return Left(_mapFirebaseAuthError(e));
    } catch (_) {
      _logger.e('Error sending password reset');
      return const Left(
        AuthenticationFailure(
          message: 'Failed to send password reset email',
        ),
      );
    }
  }

  @override
  Future<Either<Failure, UserEntity>> updateProfile({
    required String expectedUid,
    String? displayName,
    String? photoUrl,
  }) async {
    try {
      final user = _firebaseAuth.currentUser;
      if (user == null || user.uid != expectedUid) {
        return const Left(_changedAccount);
      }
      final name = displayName?.trim();
      if (name != null && (name.length < 2 || name.length > 32)) {
        return const Left(AuthenticationFailure(message: 'Nom invalide.'));
      }
      // Null means unchanged; an explicitly empty value means remove.
      final requestedPhoto = photoUrl?.trim();
      final clearPhoto = requestedPhoto != null && requestedPhoto.isEmpty;
      if (requestedPhoto != null &&
          !clearPhoto &&
          safeProfilePhotoUrl(requestedPhoto) == null) {
        return const Left(
            AuthenticationFailure(message: 'URL de photo invalide.'),);
      }
      if (name != null) {
        await user.updateDisplayName(name);
        if (currentFirebaseUid != expectedUid) {
          return const Left(_changedAccount);
        }
      }
      if (requestedPhoto != null) {
        await user.updatePhotoURL(clearPhoto ? null : requestedPhoto);
        if (currentFirebaseUid != expectedUid) {
          return const Left(_changedAccount);
        }
      }
      await user.reload();
      if (currentFirebaseUid != expectedUid) return const Left(_changedAccount);
      if (requestedPhoto != null &&
          _firebaseAuth.currentUser?.photoURL !=
              (clearPhoto ? null : requestedPhoto)) {
        return const Left(AuthenticationFailure(
          message: 'Photo Firebase Auth non confirmée. Réessayez.',
        ),);
      }
      // Only allowed profile fields; never modify server-owned progression.
      if (name != null || photoUrl != null) {
        try {
          await _firestoreUserService.updateUserDoc(expectedUid, {
            if (name != null) 'displayName': name,
            if (requestedPhoto != null)
              'photoUrl': clearPhoto ? null : requestedPhoto,
          });
        } catch (_) {
          return const Left(
            AuthenticationFailure(
              message:
                  'Profil Firebase Auth modifié, synchronisation Firestore non confirmée. Réessayez.',
            ),
          );
        }
      }
      if (currentFirebaseUid != expectedUid) return const Left(_changedAccount);
      return Right(_mapFirebaseUserToEntity(_firebaseAuth.currentUser!));
    } on FirebaseAuthException catch (e) {
      return Left(_mapFirebaseAuthError(e));
    } catch (_) {
      return const Left(
        AuthenticationFailure(message: 'Failed to update profile'),
      );
    }
  }

  /// Map a Firebase User to a [UserEntity] with auth-side fields only.
  /// Firestore-side fields (XP, level, badges, stats, premium…) stay at
  /// their default values until [mergeWithFirestoreData] is called.
  UserEntity _mapFirebaseUserToEntity(User user) {
    return UserEntity(
      id: user.uid,
      email: user.email ?? '',
      displayName: user.displayName,
      photoUrl: user.photoURL,
      createdAt: user.metadata.creationTime ?? DateTime.now(),
      lastLoginAt: user.metadata.lastSignInTime,
    );
  }

  /// Merge a `users/{uid}` Firestore document into an existing [UserEntity].
  /// Returns a new entity. Unknown / missing fields keep [base]'s value.
  UserEntity mergeWithFirestoreData(
    UserEntity base,
    Map<String, dynamic>? data,
  ) {
    if (data == null || data.isEmpty) return base;
    DateTime? readTs(dynamic v) {
      if (v is Timestamp) return v.toDate();
      if (v is DateTime) return v;
      if (v is String) return DateTime.tryParse(v);
      return null;
    }

    BadgeRarity readRarity(String? raw) {
      switch (raw) {
        case 'uncommon':
          return BadgeRarity.uncommon;
        case 'rare':
          return BadgeRarity.rare;
        case 'epic':
          return BadgeRarity.epic;
        case 'legendary':
          return BadgeRarity.legendary;
        case 'common':
        default:
          return BadgeRarity.common;
      }
    }

    List<BadgeEntity> readBadges(dynamic v) {
      if (v is! List) return base.badges;
      return v
          .whereType<Map<String, dynamic>>()
          .map(
            (m) => BadgeEntity(
              id: m['id']?.toString() ?? '',
              name: m['name']?.toString() ?? '',
              description: m['description']?.toString() ?? '',
              iconPath: m['iconPath']?.toString() ?? '',
              rarity: readRarity(m['rarity']?.toString()),
              xpBonus: (m['xpBonus'] as num?)?.toInt(),
              criteria: m['criteria'] as Map<String, dynamic>?,
              unlockedAt: readTs(m['unlockedAt']),
              isUnlocked: m['isUnlocked'] == true,
            ),
          )
          .toList(growable: false);
    }

    return base.copyWith(
      displayName: (data['displayName'] as String?) ?? base.displayName,
      photoUrl: data['photoUrl'] is String ? data['photoUrl'] as String : null,
      clearPhotoUrl: data.containsKey('photoUrl') && data['photoUrl'] == null,
      lastLoginAt: readTs(data['lastLoginAt']) ?? base.lastLoginAt,
      totalXp: (data['totalXp'] as num?)?.toInt() ?? base.totalXp,
      currentLevel:
          (data['currentLevel'] as num?)?.toInt() ?? base.currentLevel,
      levelTitle: (data['levelTitle'] as String?) ?? base.levelTitle,
      badges: readBadges(data['badges']),
      currentStreak:
          (data['currentStreak'] as num?)?.toInt() ?? base.currentStreak,
      longestStreak:
          (data['longestStreak'] as num?)?.toInt() ?? base.longestStreak,
      lastActivityDate:
          readTs(data['lastActivityDate']) ?? base.lastActivityDate,
      totalMovies: (data['totalMovies'] as num?)?.toInt() ?? base.totalMovies,
      totalSeries: (data['totalSeries'] as num?)?.toInt() ?? base.totalSeries,
      totalAnime: (data['totalAnime'] as num?)?.toInt() ?? base.totalAnime,
      totalManga: (data['totalManga'] as num?)?.toInt() ?? base.totalManga,
      totalComics: (data['totalComics'] as num?)?.toInt() ?? base.totalComics,
      totalWatchTimeMinutes: (data['totalWatchTimeMinutes'] as num?)?.toInt() ??
          base.totalWatchTimeMinutes,
      favoriteGenres: ((data['favoriteGenres'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      isPremium: (data['isPremium'] as bool?) ?? base.isPremium,
      premiumExpiryDate:
          readTs(data['premiumExpiryDate']) ?? base.premiumExpiryDate,
      preferences:
          (data['preferences'] as Map<String, dynamic>?) ?? base.preferences,
    );
  }

  /// Build a [UserEntity] from the current Firebase user.
  /// Used by AuthNotifier when subscribing to firestore live updates.
  UserEntity? buildEntityFromCurrentUser() {
    final u = _firebaseAuth.currentUser;
    if (u == null) return null;
    return _mapFirebaseUserToEntity(u);
  }

  /// Reauthenticate with the provider that owns the current Firebase session.
  Future<Either<Failure, void>> reauthenticateForAccountDeletion({
    required String expectedUid,
    String? password,
  }) async {
    final user = _firebaseAuth.currentUser;
    if (user == null || user.uid != expectedUid) {
      return const Left(
        AuthenticationFailure(
          message: 'Le compte a changé. Confirmez de nouveau.',
        ),
      );
    }
    try {
      final providers = user.providerData.map((p) => p.providerId).toSet();
      if (providers.contains('password')) {
        if (password == null || password.isEmpty || user.email == null) {
          return const Left(
            AuthenticationFailure(message: 'Mot de passe requis.'),
          );
        }
        final credential = EmailAuthProvider.credential(
          email: user.email!,
          password: password,
        );
        await user.reauthenticateWithCredential(credential);
      } else if (providers.contains('google.com')) {
        final googleUser = await _googleSignIn.signIn();
        if (googleUser == null) {
          return const Left(
            AuthenticationFailure(
              message: 'Réauthentification Google annulée.',
            ),
          );
        }
        if (currentFirebaseUid != expectedUid) {
          return const Left(
            AuthenticationFailure(
              message: 'Le compte a changé. Confirmez de nouveau.',
            ),
          );
        }
        final googleAuth = await googleUser.authentication;
        if (currentFirebaseUid != expectedUid) {
          return const Left(
            AuthenticationFailure(
              message: 'Le compte a changé. Confirmez de nouveau.',
            ),
          );
        }
        final credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );
        await user.reauthenticateWithCredential(credential);
      } else {
        return const Left(
          AuthenticationFailure(
            message:
                'Fournisseur de connexion non pris en charge pour la réauthentification.',
          ),
        );
      }
      if (currentFirebaseUid != expectedUid) {
        return const Left(
          AuthenticationFailure(
            message: 'Le compte a changé. Confirmez de nouveau.',
          ),
        );
      }
      await user.getIdToken(true);
      if (currentFirebaseUid != expectedUid) {
        return const Left(
          AuthenticationFailure(
            message: 'Le compte a changé. Confirmez de nouveau.',
          ),
        );
      }
      return const Right(null);
    } on FirebaseAuthException catch (e) {
      return Left(_mapFirebaseAuthError(e));
    } catch (_) {
      return Left(
        const AuthenticationFailure(message: 'Réauthentification impossible. Réessayez.'),
      );
    }
  }

  /// Delete the account through the trusted backend cascade.
  /// Firestore documents are never deleted directly by the client.
  Future<Either<Failure, void>> deleteAccount({
    required String expectedUid,
  }) async {
    try {
      final user = _firebaseAuth.currentUser;
      if (user == null || user.uid != expectedUid) {
        return const Left(
          AuthenticationFailure(
            message: 'Le compte a changé. Confirmez de nouveau.',
          ),
        );
      }
      final uid = user.uid;
      _tokenManager.beginAuthAttempt(); // Fence any outstanding login exchange.

      // Ensure the request uses the current Firebase ID token. The backend
      // checks auth_time and returns requires-recent-login when needed.
      final idToken = await user.getIdToken(true);
      if (idToken == null || idToken.isEmpty) {
        return const Left(
          AuthenticationFailure(message: 'Session Firebase invalide.'),
        );
      }
      if (currentFirebaseUid != uid) {
        return const Left(
          AuthenticationFailure(
            message: 'Le compte a changé. Confirmez de nouveau.',
          ),
        );
      }
      final previousRefresh = await _tokenManager.getRefreshToken();
      if (currentFirebaseUid != uid) {
        return const Left(
          AuthenticationFailure(
            message: 'Le compte a changé. Confirmez de nouveau.',
          ),
        );
      }
      final response =
          await _backendApi.deleteMyAccount(expectedFirebaseUid: uid);
      if (response.statusCode != 200 || response.data?['deleted'] != true) {
        return const Left(
          ServerFailure(
            message: 'Suppression non confirmée par le serveur.',
          ),
        );
      }

      // The backend has deleted Firestore ownership data and Firebase Auth.
      // Clear local state only after it confirms success.
      if (currentFirebaseUid != null && currentFirebaseUid != uid) {
        return const Right(null); // A confirmed deleted; do not sign out B.
      }
      try {
        if (previousRefresh != null) {
          await _tokenManager.clearTokensIfRefreshMatches(previousRefresh);
        }
        if (currentFirebaseUid == uid) {
          try {
            await _googleSignIn.signOut();
          } catch (_) {
            _logger.w(
              'Google Sign-In local cleanup failed after account deletion',
            );
          }
          if (currentFirebaseUid == uid) await _firebaseAuth.signOut();
        }
      } catch (_) {
        _logger.w('[Auth] remote deletion confirmed; local cleanup incomplete');
      }
      _logger.w('[Auth] Account deletion confirmed by backend');
      return const Right(null);
    } on FirebaseAuthException catch (e) {
      _logger.e('deleteAccount FirebaseAuthException: ${_safeFirebaseCode(e.code)}');
      if (e.code == 'requires-recent-login') {
        return const Left(
          AuthenticationFailure(
            message:
                'Pour supprimer votre compte, reconnectez-vous puis réessayez.',
          ),
        );
      }
      return Left(_mapFirebaseAuthError(e));
    } on DioException catch (e) {
      final responseData = e.response?.data;
      final detail = responseData is Map
          ? (responseData['detail'] ?? responseData['error'])?.toString()
          : null;
      if (detail == 'requires-recent-login') {
        return const Left(
          AuthenticationFailure(
            message:
                'Session trop ancienne. Reconnectez-vous avant de supprimer votre compte.',
          ),
        );
      }
      _logger.e('Backend account deletion failed: HTTP ${e.response?.statusCode}');
      return Left(
        ServerFailure(
          message: detail == 'User data deleted but Firebase Auth deletion failed; retry the request.'
              ? 'Les données ont été supprimées, mais la suppression du compte reste à confirmer. Réessayez.'
              : 'Le serveur n’a pas pu terminer la suppression. Réessayez.',
        ),
      );
    } catch (_) {
      _logger.e('deleteAccount error');
      return Left(
        const AuthenticationFailure(message: 'Suppression impossible. Réessayez.'),
      );
    }
  }

  static String _safeFirebaseCode(String code) => const {
    'invalid-email', 'user-disabled', 'user-not-found', 'wrong-password',
    'email-already-in-use', 'weak-password', 'invalid-credential',
    'too-many-requests', 'operation-not-allowed', 'network-request-failed',
    'requires-recent-login', 'internal-error',
  }.contains(code) ? code : 'unknown';

  /// Map Firebase Auth Exception to Failure
  Failure _mapFirebaseAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return const ValidationFailure(
          message: 'Invalid email address',
          errors: {},
        );
      case 'user-disabled':
        return const AuthenticationFailure(
          message: 'This account has been disabled',
        );
      case 'user-not-found':
        return const NotFoundFailure(
          message: 'No account found with this email',
        );
      case 'wrong-password':
        return const AuthenticationFailure(message: 'Incorrect password');
      case 'email-already-in-use':
        return const ValidationFailure(
          message: 'An account already exists with this email',
          errors: {},
        );
      case 'weak-password':
        return const ValidationFailure(
          message: 'Password is too weak',
          errors: {},
        );
      case 'invalid-credential':
        return const AuthenticationFailure(message: 'Invalid credentials');
      case 'too-many-requests':
        return const RateLimitFailure(
          message: 'Too many attempts. Please try again later',
        );
      case 'operation-not-allowed':
        return const AuthenticationFailure(
          message: 'This operation is not allowed',
        );
      case 'network-request-failed':
        return const NetworkFailure(message: 'Connexion indisponible. Vérifiez votre réseau.');
      case 'requires-recent-login':
        return const AuthenticationFailure(message: 'Reconnectez-vous avant de réessayer.');
      default:
        return const AuthenticationFailure(message: 'Authentification impossible. Réessayez.');
    }
  }

  /// Map a `PlatformException` thrown by `google_sign_in` to a clear Failure.
  ///
  /// Common cases:
  /// - `sign_in_failed` with status code 10 = ApiException: 10 = DEVELOPER_ERROR
  ///   (SHA-1 not registered, wrong package, OAuth client missing).
  /// - `network_error` = no internet / Google Play Services unreachable.
  /// - `sign_in_canceled` = user dismissed the sheet.
  Failure _mapGoogleSignInPlatformError(PlatformException e) {
    final raw = '${e.message ?? ''} ${e.details ?? ''}'.toLowerCase();
    final isDeveloperError = e.code == 'sign_in_failed' &&
        (raw.contains('10:') ||
            raw.contains('developer_error') ||
            raw.contains('apiexception: 10'));

    if (isDeveloperError) {
      return const AuthenticationFailure(
        message:
            'Google Sign-In is not configured for this build. The debug SHA-1 '
            'fingerprint is missing in Firebase Console (DEVELOPER_ERROR / '
            'ApiException: 10). Add it to Project Settings → Your Android app, '
            'then download the new google-services.json and rebuild.',
      );
    }

    switch (e.code) {
      case 'sign_in_canceled':
      case 'canceled':
        return const AuthenticationFailure(
          message: 'Google sign in cancelled',
        );
      case 'network_error':
        return const NetworkFailure(
          message:
              'Network error during Google Sign-In. Check your connection.',
        );
      case 'sign_in_required':
        return const AuthenticationFailure(
          message: 'Please sign in to your Google account first.',
        );
      case 'sign_in_failed':
        return const AuthenticationFailure(message: 'Google Sign-In impossible. Réessayez.');
      default:
        return const AuthenticationFailure(message: 'Google Sign-In indisponible. Réessayez.');
    }
  }

  /// Exchange the exact authenticated Firebase identity for a backend session.
  Future<Either<Failure, void>> _exchangeFirebaseTokenForJWT(
    User user,
    int attempt,
  ) async {
    try {
      if (!_ownsAttempt(attempt, user.uid)) return const Left(_changedAccount);
      // A successful Firebase sign-in has a new authority; an old backend
      // session from another login must never survive the new exchange.
      final cleared = await _tokenManager.clearTokensForAuthAttempt(
        attempt: attempt,
        ownerStillCurrent: () => currentFirebaseUid == user.uid,
      );
      if (!cleared || !_ownsAttempt(attempt, user.uid)) {
        return const Left(_changedAccount);
      }
      final firebaseToken = await user.getIdToken(true);
      if (!_ownsAttempt(attempt, user.uid)) return const Left(_changedAccount);
      if (firebaseToken == null || firebaseToken.isEmpty) {
        return const Left(
          AuthenticationFailure(message: 'Failed to get Firebase token'),
        );
      }
      final response = await _backendApi.loginWithFirebase(firebaseToken);
      if (!_ownsAttempt(attempt, user.uid)) return const Left(_changedAccount);
      final data = response.data;
      final access = data?['access_token'];
      final refresh = data?['refresh_token'];
      final expiresIn = data?['expires_in'];
      if (response.statusCode != 200 ||
          data?['user_id'] != user.uid ||
          data?['token_type'] != 'bearer' ||
          access is! String ||
          access.isEmpty ||
          refresh is! String ||
          refresh.isEmpty ||
          expiresIn is! int ||
          expiresIn <= 0) {
        return const Left(
          AuthenticationFailure(message: 'Invalid backend response'),
        );
      }
      final stored = await _tokenManager.saveTokensForAuthAttempt(
        attempt: attempt,
        ownerStillCurrent: () => currentFirebaseUid == user.uid,
        accessToken: access,
        refreshToken: refresh,
        expiry: DateTime.now().add(Duration(seconds: expiresIn)),
      );
      return stored && _ownsAttempt(attempt, user.uid)
          ? const Right(null)
          : const Left(_changedAccount);
    } catch (_) {
      return const Left(
        AuthenticationFailure(message: 'Backend connection failed'),
      );
    }
  }
}
