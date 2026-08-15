import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:logger/logger.dart';

import '../../../core/services/firestore_instance.dart';

/// Centralized read/write access to the `users/{uid}` Firestore document.
///
/// This is the **single source of truth** for everything that is NOT in
/// Firebase Auth: XP, level, badges, streak, per-type stats, premium status,
/// preferences, etc.
///
/// `AuthRepositoryImpl` ensures a doc exists at sign-in and merges its
/// content into the [UserEntity] streamed to the rest of the app.
class FirestoreUserService {
  FirestoreUserService({
    FirebaseFirestore? firestore,
    Logger? logger,
  })  : _firestore = firestore ?? firestoreInstance,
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

  /// Patch fields on the user document. Server timestamps preserved.
  Future<void> updateUserDoc(String uid, Map<String, dynamic> patch) async {
    if (patch.isEmpty) return;
    await _users.doc(uid).set(patch, SetOptions(merge: true));
    _logger.d('[Firestore] users/$uid patched: ${patch.keys.toList()}');
  }

  /// Hard-delete the user document. The Firebase Auth account itself is
  /// deleted by `AuthRepositoryImpl.deleteAccount` (which also calls this).
  Future<void> deleteUserDoc(String uid) async {
    await _users.doc(uid).delete();
    _logger.w('[Firestore] users/$uid deleted');
  }

  // ───────────────────────────────────────────────────────────────────────
  // Gamification mutations (P3)
  // ───────────────────────────────────────────────────────────────────────

  /// XP curve used by the app: `XP(n) = 100 × n × 1.5`.
  /// Mirrors `UserEntity.xpForNextLevel` and the backend formula.
  static int xpForLevel(int level) => (100 * level * 1.5).round();

  /// Compute the level reached at a given total XP.
  static int levelForXp(int totalXp) {
    var level = 1;
    while (xpForLevel(level + 1) <= totalXp) {
      level++;
    }
    return level;
  }

  static const Map<int, String> _levelTitles = {
    1: 'Beginner Watcher',
    5: 'Cinema Explorer',
    10: 'Movie Archivist',
    15: 'Series Master',
    20: 'Master Collector',
    25: 'Cinema Legend',
    30: 'Ultimate Collector',
    50: 'Immortel du Cinéma',
  };

  static String titleForLevel(int level) {
    var current = _levelTitles[1]!;
    for (final entry in _levelTitles.entries) {
      if (level >= entry.key) current = entry.value;
    }
    return current;
  }

  /// Atomically add [amount] XP to the user document and recompute level
  /// + level title. Uses a Firestore transaction so concurrent writes
  /// (e.g. quiz finished while a content is being added) don't race.
  ///
  /// Returns a record describing the change so the UI can play
  /// level-up animations.
  Future<XpDelta> incrementXp(String uid, int amount, {String? source}) async {
    if (amount <= 0) return const XpDelta(previousXp: 0, newXp: 0);
    final ref = _users.doc(uid);
    return _firestore.runTransaction<XpDelta>((tx) async {
      final snap = await tx.get(ref);
      final data = snap.data() ?? <String, dynamic>{};
      final prevXp = (data['totalXp'] as num?)?.toInt() ?? 0;
      final prevLevel = (data['currentLevel'] as num?)?.toInt() ?? 1;
      final newXp = prevXp + amount;
      final newLevel = levelForXp(newXp);
      tx.set(
        ref,
        {
          'totalXp': newXp,
          'currentLevel': newLevel,
          'levelTitle': titleForLevel(newLevel),
          'lastActivityDate': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      return XpDelta(
        previousXp: prevXp,
        newXp: newXp,
        previousLevel: prevLevel,
        newLevel: newLevel,
        source: source,
      );
    }).then((delta) {
      _logger.i(
        '[Firestore] xp +$amount (${source ?? "?"}) → ${delta.newXp} '
        '(level ${delta.newLevel})',
      );
      return delta;
    });
  }

  /// Atomically update the daily streak based on `lastActivityDate`.
  /// Rules:
  /// - same day  → no change.
  /// - yesterday → streak += 1, longestStreak = max(longest, streak).
  /// - older     → streak resets to 1.
  Future<StreakDelta> recordActivity(String uid) async {
    final ref = _users.doc(uid);
    return _firestore.runTransaction<StreakDelta>((tx) async {
      final snap = await tx.get(ref);
      final data = snap.data() ?? <String, dynamic>{};
      final raw = data['lastActivityDate'];
      DateTime? last;
      if (raw is Timestamp) last = raw.toDate();
      final prevStreak = (data['currentStreak'] as num?)?.toInt() ?? 0;
      final prevLongest = (data['longestStreak'] as num?)?.toInt() ?? 0;

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      int newStreak;
      if (last != null) {
        final lastDay = DateTime(last.year, last.month, last.day);
        final diff = today.difference(lastDay).inDays;
        if (diff == 0) {
          // already counted today → no-op besides timestamp refresh.
          tx.set(
            ref,
            {
              'lastActivityDate': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
          return StreakDelta(
            previousStreak: prevStreak,
            newStreak: prevStreak,
            longestStreak: prevLongest,
            countedToday: true,
          );
        } else if (diff == 1) {
          newStreak = prevStreak + 1;
        } else {
          newStreak = 1; // reset
        }
      } else {
        newStreak = 1;
      }
      final newLongest = newStreak > prevLongest ? newStreak : prevLongest;
      tx.set(
        ref,
        {
          'currentStreak': newStreak,
          'longestStreak': newLongest,
          'lastActivityDate': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      return StreakDelta(
        previousStreak: prevStreak,
        newStreak: newStreak,
        longestStreak: newLongest,
        countedToday: false,
      );
    }).then((d) {
      _logger.d(
        '[Firestore] streak: ${d.previousStreak} → ${d.newStreak} '
        '(longest ${d.longestStreak})',
      );
      return d;
    });
  }

  /// Unlock a badge by id if not already in the user's badge array.
  /// Idempotent. Returns `true` if the badge was actually added.
  Future<bool> unlockBadge(String uid, Map<String, dynamic> badge) async {
    final ref = _users.doc(uid);
    return _firestore.runTransaction<bool>((tx) async {
      final snap = await tx.get(ref);
      final data = snap.data() ?? <String, dynamic>{};
      final badges = (data['badges'] as List?) ?? const [];
      final exists = badges.any(
        (b) => b is Map && b['id'] == badge['id'],
      );
      if (exists) return false;
      tx.set(
        ref,
        {
          'badges': FieldValue.arrayUnion([
            {
              ...badge,
              'isUnlocked': true,
              'unlockedAt': DateTime.now().toIso8601String(),
            },
          ]),
        },
        SetOptions(merge: true),
      );
      return true;
    }).then((added) {
      if (added) _logger.i('[Firestore] badge unlocked: ${badge['id']}');
      return added;
    });
  }

  /// Increment per-content-type counters (totalMovies, totalSeries,…)
  /// and the global activity timestamp.
  Future<void> incrementContentCount(String uid, String contentType) async {
    final field = switch (contentType) {
      'movie' => 'totalMovies',
      'tv' || 'series' => 'totalSeries',
      'anime' => 'totalAnime',
      'manga' => 'totalManga',
      'comic' || 'comics' => 'totalComics',
      _ => null,
    };
    if (field == null) return;
    await _users.doc(uid).set(
      {
        field: FieldValue.increment(1),
        'lastActivityDate': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }
}

/// Result of an XP increment transaction.
class XpDelta {
  const XpDelta({
    required this.previousXp,
    required this.newXp,
    this.previousLevel = 1,
    this.newLevel = 1,
    this.source,
  });
  final int previousXp;
  final int newXp;
  final int previousLevel;
  final int newLevel;
  final String? source;
  bool get leveledUp => newLevel > previousLevel;
  int get gained => newXp - previousXp;
}

/// Result of a streak update transaction.
class StreakDelta {
  const StreakDelta({
    required this.previousStreak,
    required this.newStreak,
    required this.longestStreak,
    required this.countedToday,
  });
  final int previousStreak;
  final int newStreak;
  final int longestStreak;

  /// `true` if today was already counted (no streak change).
  final bool countedToday;
  bool get extended => newStreak > previousStreak && !countedToday;
  bool get reset => newStreak == 1 && previousStreak > 1;
}
