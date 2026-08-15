import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

/// Centralised access to the Firestore instance.
///
/// The Firestore database for this project was created with the ID `default`
/// (without parentheses) instead of the conventional `(default)`. The
/// `cloud_firestore` SDK defaults to `(default)`, so every call-site must
/// use [firestoreInstance] instead of `FirebaseFirestore.instance`.
FirebaseFirestore get firestoreInstance {
  final app = Firebase.app();
  return FirebaseFirestore.instanceFor(app: app, databaseId: 'default');
}
