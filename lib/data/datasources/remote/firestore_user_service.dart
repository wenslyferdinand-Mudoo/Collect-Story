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
    final snapshot = await ref.get();
    if (snapshot.exists) {
      await ref.update({
        'lastLoginAt': FieldValue.serverTimestamp(),
        if (firebaseUser.email != null) 'email': firebaseUser.email,
        if (firebaseUser.displayName != null)
          'displayName': firebaseUser.displayName,
        if (firebaseUser.photoURL != null) 'photoUrl': firebaseUser.photoURL,
      });
      _logger.d('[Firestore] users/${firebaseUser.uid} touched');
      return;
    }

    await ref.set({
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
    _logger.i('[Firestore] users/${firebaseUser.uid} created');
  }

  Future<void> updateUserDoc(String uid, Map<String, dynamic> patch) async {
    if (patch.isEmpty) return;
    await _users.doc(uid).set(patch, SetOptions(merge: true));
    _logger.d('[Firestore] users/$uid profile patched: ${patch.keys.toList()}');
  }
}
