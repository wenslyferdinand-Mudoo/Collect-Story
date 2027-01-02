import 'dart:convert';

import '../../../../core/constants/app_constants.dart';
import '../../../../domain/entities/user_entity.dart';
import '../../../../presentation/providers/collection_provider.dart';

class CollectionBackupException implements Exception {
  const CollectionBackupException(this.message);
  final String message;
}

void validateCollectionBackup({
  required String? expectedUid,
  required UserEntity? user,
  required CollectionState collection,
}) {
  if (expectedUid == null ||
      expectedUid.isEmpty ||
      user?.id != expectedUid ||
      collection.items.any((item) => item.userId != expectedUid)) {
    throw const CollectionBackupException(
      'Compte indisponible ou différent. Export interrompu.',
    );
  }
  if (!collection.hasCompleteSnapshot) {
    throw const CollectionBackupException(
      'Synchronisez votre collection avant d’exporter une sauvegarde complète.',
    );
  }
}

/// A private, descriptive snapshot; never an authoritative XP or restore ledger.
String buildCollectionBackupJson({
  required String? expectedUid,
  required UserEntity? user,
  required CollectionState collection,
  required String theme,
  required String language,
  required DateTime now,
}) {
  validateCollectionBackup(
    expectedUid: expectedUid,
    user: user,
    collection: collection,
  );
  final payload = {
    'schemaVersion': 2,
    'app': 'collect-story',
    'version': AppConstants.version,
    'exportedAt': now.toUtc().toIso8601String(),
    'user': {'email': user!.email, 'displayName': user.displayName},
    'snapshot': {
      'complete': true,
      'stale': collection.isStale,
      'count': collection.items.length,
    },
    'authoritativeProgressionIncluded': false,
    'preferences': {'themeMode': theme, 'language': language},
    'collection': [
      for (final i in collection.items)
        {
          'contentId': i.contentId,
          'contentType': i.contentType,
          'title': i.title,
          'posterPath': i.posterPath,
          'rating': i.rating,
          'memoryTag': i.memoryTag,
          'review': i.review,
          'recommendations': i.recommendations,
          'isFavorite': i.isFavorite,
          'watchlist': i.watchStateKnown ? i.watchlist : null,
          'isRewatched': i.isRewatched,
          'rewatchCount': i.rewatchCount,
          'quizCompleted': i.quizCompleted,
          'quizScore': i.quizScore,
          'addedAt': i.addedAt?.toIso8601String(),
          'watchedDate': i.watchedDate?.toIso8601String(),
        },
    ],
  };
  return const JsonEncoder.withIndent('  ').convert(payload);
}
