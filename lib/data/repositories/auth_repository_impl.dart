import 'package:dartz/dartz.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:logger/logger.dart';

import '../../core/errors/failures.dart';
import '../../domain/entities/user_entity.dart';
import '../../domain/repositories/auth_repository.dart';

/// Implementation of [AuthRepository] using Firebase Auth
class AuthRepositoryImpl implements AuthRepository {

  AuthRepositoryImpl({
    FirebaseAuth? firebaseAuth,
    GoogleSignIn? googleSignIn,
    Logger? logger,
  })  : _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance,
        _googleSignIn = googleSignIn ?? GoogleSignIn(),
        _logger = logger ?? Logger();
  final FirebaseAuth _firebaseAuth;
  final GoogleSignIn _googleSignIn;
  final Logger _logger;

  @override
  Future<bool> isSignedIn() async {
    try {
      final user = _firebaseAuth.currentUser;
      return user != null;
    } catch (e) {
      _logger.e('Error checking sign in status: $e');
      return false;
    }
  }

  @override
  Stream<UserEntity?> get authStateChanges {
    return _firebaseAuth.authStateChanges().map((user) {
      if (user == null) return null;
      return _mapFirebaseUserToEntity(user);
    });
  }

  @override
  Future<Either<Failure, UserEntity?>> getCurrentUser() async {
    try {
      final user = _firebaseAuth.currentUser;
      if (user == null) {
        return const Right(null);
      }
      return Right(_mapFirebaseUserToEntity(user));
    } catch (e) {
      _logger.e('Error getting current user: $e');
      return const Left(AuthenticationFailure(message: 'Failed to get current user'));
    }
  }

  @override
  Future<Either<Failure, UserEntity>> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _firebaseAuth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (credential.user == null) {
        return const Left(AuthenticationFailure(message: 'Sign in failed'));
      }

      _logger.i('User signed in: ${credential.user!.uid}');
      return Right(_mapFirebaseUserToEntity(credential.user!));
    } on FirebaseAuthException catch (e) {
      _logger.e('Firebase Auth Error: ${e.code} - ${e.message}');
      return Left(_mapFirebaseAuthError(e));
    } catch (e) {
      _logger.e('Error signing in: $e');
      return const Left(
          AuthenticationFailure(message: 'An unexpected error occurred'),);
    }
  }

  @override
  Future<Either<Failure, UserEntity>> signUpWithEmailAndPassword({
    required String email,
    required String password,
    required String displayName,
  }) async {
    try {
      final credential = await _firebaseAuth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (credential.user == null) {
        return const Left(AuthenticationFailure(message: 'Sign up failed'));
      }

      // Update display name
      await credential.user!.updateDisplayName(displayName);
      await credential.user!.reload();

      _logger.i('User created: ${credential.user!.uid}');
      return Right(_mapFirebaseUserToEntity(_firebaseAuth.currentUser!));
    } on FirebaseAuthException catch (e) {
      _logger.e('Firebase Auth Error: ${e.code} - ${e.message}');
      return Left(_mapFirebaseAuthError(e));
    } catch (e) {
      _logger.e('Error signing up: $e');
      return const Left(
          AuthenticationFailure(message: 'An unexpected error occurred'),);
    }
  }

  @override
  Future<Either<Failure, UserEntity>> signInWithGoogle() async {
    try {
      final googleUser = await _googleSignIn.signIn();

      if (googleUser == null) {
        return const Left(AuthenticationFailure(message: 'Google sign in cancelled'));
      }

      final googleAuth =
          await googleUser.authentication;

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final userCredential =
          await _firebaseAuth.signInWithCredential(credential);

      if (userCredential.user == null) {
        return const Left(AuthenticationFailure(message: 'Google sign in failed'));
      }

      _logger.i('User signed in with Google: ${userCredential.user!.uid}');
      return Right(_mapFirebaseUserToEntity(userCredential.user!));
    } on FirebaseAuthException catch (e) {
      _logger.e('Firebase Auth Error: ${e.code} - ${e.message}');
      return Left(_mapFirebaseAuthError(e));
    } catch (e) {
      _logger.e('Error signing in with Google: $e');
      return const Left(
          AuthenticationFailure(message: 'An unexpected error occurred'),);
    }
  }

  @override
  Future<Either<Failure, UserEntity>> signInWithApple() async {
    // TODO: Implement Apple Sign In
    // Requires Sign in with Apple capability on iOS
    return const Left(
        AuthenticationFailure(message: 'Apple Sign In not implemented yet'),);
  }

  @override
  Future<Either<Failure, void>> signOut() async {
    try {
      await Future.wait([
        _firebaseAuth.signOut(),
        _googleSignIn.signOut(),
      ]);
      _logger.i('User signed out');
      return const Right(null);
    } catch (e) {
      _logger.e('Error signing out: $e');
      return const Left(AuthenticationFailure(message: 'Failed to sign out'));
    }
  }

  @override
  Future<Either<Failure, void>> sendPasswordResetEmail(String email) async {
    try {
      await _firebaseAuth.sendPasswordResetEmail(email: email);
      _logger.i('Password reset email sent to: $email');
      return const Right(null);
    } on FirebaseAuthException catch (e) {
      _logger.e('Firebase Auth Error: ${e.code} - ${e.message}');
      return Left(_mapFirebaseAuthError(e));
    } catch (e) {
      _logger.e('Error sending password reset: $e');
      return const Left(AuthenticationFailure(
          message: 'Failed to send password reset email',),);
    }
  }

  @override
  Future<Either<Failure, UserEntity>> updateProfile({
    String? displayName,
    String? photoUrl,
  }) async {
    try {
      final user = _firebaseAuth.currentUser;

      if (user == null) {
        return const Left(
            AuthenticationFailure(message: 'No user is currently signed in'),);
      }

      if (displayName != null) {
        await user.updateDisplayName(displayName);
      }

      if (photoUrl != null) {
        await user.updatePhotoURL(photoUrl);
      }

      await user.reload();

      _logger.i('User profile updated: ${user.uid}');
      return Right(_mapFirebaseUserToEntity(_firebaseAuth.currentUser!));
    } on FirebaseAuthException catch (e) {
      _logger.e('Firebase Auth Error: ${e.code} - ${e.message}');
      return Left(_mapFirebaseAuthError(e));
    } catch (e) {
      _logger.e('Error updating profile: $e');
      return const Left(AuthenticationFailure(message: 'Failed to update profile'));
    }
  }

  /// Map Firebase User to UserEntity
  UserEntity _mapFirebaseUserToEntity(User user) {
    return UserEntity(
      id: user.uid,
      email: user.email ?? '',
      displayName: user.displayName,
      photoUrl: user.photoURL,
      createdAt: user.metadata.creationTime ?? DateTime.now(),
    );
  }

  /// Map Firebase Auth Exception to Failure
  Failure _mapFirebaseAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return const ValidationFailure(message: 'Invalid email address', errors: {});
      case 'user-disabled':
        return const AuthenticationFailure(message: 'This account has been disabled');
      case 'user-not-found':
        return const NotFoundFailure(message: 'No account found with this email');
      case 'wrong-password':
        return const AuthenticationFailure(message: 'Incorrect password');
      case 'email-already-in-use':
        return const ValidationFailure(
            message: 'An account already exists with this email', errors: {},);
      case 'weak-password':
        return const ValidationFailure(message: 'Password is too weak', errors: {});
      case 'invalid-credential':
        return const AuthenticationFailure(message: 'Invalid credentials');
      case 'too-many-requests':
        return const RateLimitFailure(
            message: 'Too many attempts. Please try again later',);
      case 'operation-not-allowed':
        return const AuthenticationFailure(message: 'This operation is not allowed');
      default:
        return AuthenticationFailure(
            message: e.message ?? 'Authentication failed',);
    }
  }
}
