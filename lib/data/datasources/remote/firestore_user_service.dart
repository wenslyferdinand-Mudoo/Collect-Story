import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:firebase_core/firebase_core.dart';
import 'package:logger/logger.dart';

import '../../../core/constants/env_config.dart';

/// Client access to the profile document only.
///
/// XP, levels, badges, counters, streaks and account deletion are managed by
/// authenticated backend endpoints. This class intentionally exposes no
/// client-side gamification or delete operations.
class FirestoreUserService {
  FirestoreUserService({
    FirebaseFirestore? firestore,
    Logger? logger,
  })  : _firestore = firestore ??
            FirebaseFirestore.instanceFor(
              app: Firebase.app(),
              databaseId: EnvConfig.firestoreDatabaseId,
            ),
        _logger = logger ?? Logger();

  final FirebaseFirestore _firestore;
  final Logger _logger;

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  Stream<Map<String, dynamic>?> userDocStream(String uid) {
    return _users.doc(uid).snapshots().map((snapshot) => snapshot.data());
  }

  Future<Map<String, dynamic>?> getUserDoc(String uid) async {
    final snapshot = await _users.doc(uid).get();
    return snapshot.data();
  }

  /// Creates the allowed bootstrap profile only; later updates are limited
  /// by firestore.rules to profile and preference fields.
  Future<void> ensureUserDoc(User firebaseUser) async {
    final ref = _users.doc(firebaseUser.uid);
    final created = await _firestore.runTransaction<bool>((transaction) async {
      final snapshot = await transaction.get(ref);
      if (snapshot.exists) {
        transaction.update(ref, {
          'lastLoginAt': FieldValue.serverTimestamp(),
          if (firebaseUser.email != null) 'email': firebaseUser.email,
          if (firebaseUser.displayName != null)
            'displayName': firebaseUser.displayName,
          if (firebaseUser.photoURL != null) 'photoUrl': firebaseUser.photoURL,
        });
        return false;
      }

      transaction.set(ref, {
        'id': firebaseUser.uid,
        'email': firebaseUser.email ?? '',
        'displayName': firebaseUser.displayName,
        'photoUrl': firebaseUser.photoURL,
        'createdAt': FieldValue.serverTimestamp(),
        'lastLoginAt': FieldValue.serverTimestamp(),
        'totalXp': 0,
        'currentLevel': 1,
        'levelTitle': 'Beginner Watcher',
        'currentStreak': 0,
        'longestStreak': 0,
        'totalMovies': 0,
        'totalSeries': 0,
        'totalAnime': 0,
        'totalManga': 0,
        'totalComics': 0,
        'totalWatchTimeMinutes': 0,
        'favoriteGenres': <String>[],
        'isPremium': false,
        'preferences': <String, dynamic>{'timezone': 'UTC'},
      });
      return true;
    });
    if (created) {
      _logger.i('[Firestore] Owner profile created');
    } else {
      _logger.d('[Firestore] Owner profile touched');
    }
  }

  Future<void> updateUserDoc(String uid, Map<String, dynamic> patch) async {
    if (patch.isEmpty) return;
    const editable = {
      'email',
      'displayName',
      'photoUrl',
      'lastLoginAt',
      'favoriteGenres',
      'preferences',
    };
    if (patch.keys.any((key) => !editable.contains(key))) {
      throw ArgumentError('Only editable owner profile fields may be updated.');
    }
    await _users.doc(uid).update(patch);
    _logger.d('[Firestore] Owner profile patched');
  }
}
