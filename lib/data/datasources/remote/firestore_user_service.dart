import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:logger/logger.dart';

/// Client access to the user's profile document.
///
/// Gamification, counters, badges, and premium state are server-authoritative
/// and must never be mutated through this client service.
class FirestoreUserService {
  FirestoreUserService({
    FirebaseFirestore? firestore,
    Logger? logger,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _logger = logger ?? Logger();

  final FirebaseFirestore _firestore;
  final Logger _logger;

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  /// Live stream of the user document (snapshot).
  /// Emits `null` if the doc is missing.
  Stream<Map<String, dynamic>?> userDocStream(String uid) {
    return _users.doc(uid).snapshots().map((snap) => snap.data());
  }

  /// Read the user document once.
  Future<Map<String, dynamic>?> getUserDoc(String uid) async {
    final snap = await _users.doc(uid).get();
    return snap.data();
  }

  /// Make sure the document exists. If missing, create it with sensible
  /// defaults derived from the Firebase user. Idempotent.
  Future<void> ensureUserDoc(User firebaseUser) async {
    final ref = _users.doc(firebaseUser.uid);
    final snap = await ref.get();
    if (snap.exists) {
      // Refresh lastLoginAt without overwriting anything else.
      await ref.update({
        'lastLoginAt': FieldValue.serverTimestamp(),
        // Keep auth-side fields in sync if user edited them on another device.
        if (firebaseUser.email != null) 'email': firebaseUser.email,
        if (firebaseUser.displayName != null)
          'displayName': firebaseUser.displayName,
        if (firebaseUser.photoURL != null) 'photoUrl': firebaseUser.photoURL,
      });
      _logger.d('[Firestore] users/${firebaseUser.uid} touched');
      return;
    }
    final data = <String, dynamic>{
      'id': firebaseUser.uid,
      'email': firebaseUser.email ?? '',
      'displayName': firebaseUser.displayName,
      'photoUrl': firebaseUser.photoURL,
      'createdAt': FieldValue.serverTimestamp(),
      'lastLoginAt': FieldValue.serverTimestamp(),
      // Gamification defaults
      'totalXp': 0,
      'currentLevel': 1,
      'levelTitle': 'Beginner Watcher',
      'currentStreak': 0,
      'longestStreak': 0,
      // Stats
      'totalMovies': 0,
      'totalSeries': 0,
      'totalAnime': 0,
      'totalManga': 0,
      'totalComics': 0,
      'totalWatchTimeMinutes': 0,
      // Preferences
      'favoriteGenres': <String>[],
      'isPremium': false,
      'preferences': <String, dynamic>{},
    };
    await ref.set(data);
    _logger.i('[Firestore] users/${firebaseUser.uid} created');
  }

  /// Patch only profile fields permitted by the Firestore client rules.
  Future<void> updateUserDoc(String uid, Map<String, dynamic> patch) async {
    const allowedFields = {
      'email',
      'displayName',
      'photoUrl',
      'lastLoginAt',
      'favoriteGenres',
      'preferences',
    };
    final forbiddenFields =
        patch.keys.where((key) => !allowedFields.contains(key)).toList();
    if (forbiddenFields.isNotEmpty) {
      throw ArgumentError(
        'Client profile update contains forbidden fields: $forbiddenFields',
      );
    }
    if (patch.isEmpty) return;
    await _users.doc(uid).set(patch, SetOptions(merge: true));
    _logger.d('[Firestore] users/$uid profile patched: ${patch.keys.toList()}');
  }

  /// Hard-delete the user document. The Firebase Auth account itself is
  /// deleted by `AuthRepositoryImpl.deleteAccount` (which also calls this).
  Future<void> deleteUserDoc(String uid) async {
    await _users.doc(uid).delete();
    _logger.w('[Firestore] users/$uid deleted');
  }

}
