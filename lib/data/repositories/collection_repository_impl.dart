import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dartz/dartz.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:logger/logger.dart';

import '../../core/constants/env_config.dart';
import '../../core/errors/failures.dart';
import '../../domain/entities/collection_item_entity.dart';
import '../../domain/repositories/collection_repository.dart';
import '../datasources/remote/backend_api_service.dart';
import '../models/collection_item_model.dart';

/// Implementation of [CollectionRepository] using Firestore
class CollectionRepositoryImpl implements CollectionRepository {
  CollectionRepositoryImpl({
    FirebaseFirestore? firestore,
    Logger? logger,
    BackendApiService? backendApi,
  })  : _firestore = firestore ??
            FirebaseFirestore.instanceFor(
              app: Firebase.app(),
              databaseId: EnvConfig.firestoreDatabaseId,
            ),
        _api = backendApi ?? BackendApiService(),
        _logger = logger ?? Logger();
  final FirebaseFirestore _firestore;
  final BackendApiService _api;
  final Logger _logger;

  /// Get the collection reference for a user
  CollectionReference<Map<String, dynamic>> _getCollectionRef(String userId) {
    return _firestore.collection('users').doc(userId).collection('collection');
  }

  @override
  Future<Either<Failure, List<CollectionItemEntity>>> getCollection() async {
    try {
      final userId = _getCurrentUserId();
      if (userId == null) {
        return const Left(
          AuthenticationFailure(message: 'User not authenticated'),
        );
      }

      final snapshot = await _getCollectionRef(userId)
          .orderBy('addedAt', descending: true)
          .get();

      final items = snapshot.docs
          .map((doc) => CollectionItemModel.fromJson(doc.data()))
          .toList();

      _logger.i('Fetched ${items.length} collection items');
      return Right(items);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(ServerFailure(message: 'Failed to fetch collection'));
    } catch (e) {
      _logger.e('Error fetching collection: $e');
      return const Left(
        UnknownFailure(message: 'An unexpected error occurred'),
      );
    }
  }

  @override
  Future<Either<Failure, CollectionItemEntity?>> getCollectionItem(
    String collectionItemId,
  ) async {
    try {
      final userId = _getCurrentUserId();
      if (userId == null) {
        return const Left(
          AuthenticationFailure(message: 'User not authenticated'),
        );
      }

      final doc = await _getCollectionRef(userId).doc(collectionItemId).get();

      if (!doc.exists) {
        return const Right(null);
      }

      final item = CollectionItemModel.fromJson(doc.data()!);
      return Right(item);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(
        ServerFailure(message: 'Failed to fetch collection item'),
      );
    } catch (e) {
      _logger.e('Error fetching collection item: $e');
      return const Left(
        UnknownFailure(message: 'An unexpected error occurred'),
      );
    }
  }

  @override
  Future<Either<Failure, CollectionItemEntity>> addToCollection({
    required String contentId,
    required String contentType,
    DateTime? watchedDate,
    String? memoryTag,
    String? rating,
    List<String>? recommendations,
    String? review,
    bool isFavorite = false,
  }) async {
    try {
      final userId = _getCurrentUserId();
      if (userId == null) {
        return const Left(
          AuthenticationFailure(message: 'User not authenticated'),
        );
      }

      final id = '${contentType}_$contentId';
      final model = CollectionItemModel(
        id: id,
        userId: userId,
        contentId: contentId,
        contentType: contentType,
        watchedDate: watchedDate,
        memoryTag: memoryTag,
        rating: rating,
        recommendations: recommendations ?? [],
        review: review,
        isFavorite: isFavorite,
        addedAt: DateTime.now(),
      );

      final response = await _api.addToCollection(model.toJson());
      final saved = CollectionItemModel.fromJson(response.data ?? model.toJson());
      _logger.i('Added item through backend: $id');
      return Right(saved);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(ServerFailure(message: 'Failed to add to collection'));
    } catch (e) {
      _logger.e('Error adding to collection: $e');
      return const Left(
        UnknownFailure(message: 'An unexpected error occurred'),
      );
    }
  }

  @override
  Future<Either<Failure, CollectionItemEntity>> updateCollectionItem({
    required String id,
    DateTime? watchedDate,
    String? memoryTag,
    String? rating,
    List<String>? recommendations,
    String? review,
    bool? isFavorite,
    bool? isRewatched,
    int? rewatchCount,
  }) async {
    try {
      final userId = _getCurrentUserId();
      if (userId == null) {
        return const Left(
          AuthenticationFailure(message: 'User not authenticated'),
        );
      }

      final updates = <String, dynamic>{
        'updatedAt': DateTime.now().toIso8601String(),
      };

      if (watchedDate != null) {
        updates['watchedDate'] = watchedDate.toIso8601String();
      }
      if (memoryTag != null) updates['memoryTag'] = memoryTag;
      if (rating != null) updates['rating'] = rating;
      if (recommendations != null) updates['recommendations'] = recommendations;
      if (review != null) updates['review'] = review;
      if (isFavorite != null) updates['isFavorite'] = isFavorite;
      if (isRewatched != null) updates['isRewatched'] = isRewatched;
      if (rewatchCount != null) updates['rewatchCount'] = rewatchCount;

      final response = await _api.updateCollection(id, updates);
      final model = CollectionItemModel.fromJson(response.data ?? updates);

      _logger.i('Updated collection item: $id');
      return Right(model);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(
        ServerFailure(message: 'Failed to update collection item'),
      );
    } catch (e) {
      _logger.e('Error updating collection item: $e');
      return const Left(
        UnknownFailure(message: 'An unexpected error occurred'),
      );
    }
  }

  @override
  Future<Either<Failure, void>> removeFromCollection(
    String collectionItemId,
  ) async {
    try {
      final userId = _getCurrentUserId();
      if (userId == null) {
        return const Left(
          AuthenticationFailure(message: 'User not authenticated'),
        );
      }

      await _api.removeFromCollection(collectionItemId);

      _logger.i('Removed item from collection: $collectionItemId');
      return const Right(null);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(
        ServerFailure(message: 'Failed to remove from collection'),
      );
    } catch (e) {
      _logger.e('Error removing from collection: $e');
      return const Left(
        UnknownFailure(message: 'An unexpected error occurred'),
      );
    }
  }

  @override
  Future<Either<Failure, CollectionItemEntity>> toggleFavorite(
    String collectionItemId,
  ) async {
    try {
      final userId = _getCurrentUserId();
      if (userId == null) {
        return const Left(
          AuthenticationFailure(message: 'User not authenticated'),
        );
      }

      final docRef = _getCollectionRef(userId).doc(collectionItemId);
      final doc = await docRef.get();

      if (!doc.exists) {
        return const Left(
          NotFoundFailure(message: 'Collection item not found'),
        );
      }

      final currentData = doc.data()!;
      final currentFavorite = (currentData['isFavorite'] as bool?) ?? false;

      final response = await _api.updateCollection(
        collectionItemId,
        {'isFavorite': !currentFavorite},
      );
      final item = CollectionItemModel.fromJson(response.data ?? {
        ...currentData,
        'isFavorite': !currentFavorite,
      });

      _logger.i('Toggled favorite for item: $collectionItemId');
      return Right(item);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(ServerFailure(message: 'Failed to toggle favorite'));
    } catch (e) {
      _logger.e('Error toggling favorite: $e');
      return const Left(
        UnknownFailure(message: 'An unexpected error occurred'),
      );
    }
  }

  @override
  Future<Either<Failure, List<CollectionItemEntity>>> getFavorites() async {
    try {
      final userId = _getCurrentUserId();
      if (userId == null) {
        return const Left(
          AuthenticationFailure(message: 'User not authenticated'),
        );
      }

      final snapshot = await _getCollectionRef(userId)
          .where('isFavorite', isEqualTo: true)
          .orderBy('addedAt', descending: true)
          .get();

      final items = snapshot.docs
          .map((doc) => CollectionItemModel.fromJson(doc.data()))
          .toList();

      _logger.i('Fetched ${items.length} favorites');
      return Right(items);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(ServerFailure(message: 'Failed to fetch favorites'));
    } catch (e) {
      _logger.e('Error fetching favorites: $e');
      return const Left(
        UnknownFailure(message: 'An unexpected error occurred'),
      );
    }
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> getCollectionStats() async {
    try {
      final userId = _getCurrentUserId();
      if (userId == null) {
        return const Left(
          AuthenticationFailure(message: 'User not authenticated'),
        );
      }

      final snapshot = await _getCollectionRef(userId).get();

      var totalMovies = 0;
      var totalSeries = 0;
      var totalAnime = 0;
      var totalManga = 0;
      var favorites = 0;

      for (final doc in snapshot.docs) {
        final data = doc.data();
        final type = data['contentType'] as String?;
        final isFavorite = data['isFavorite'] as bool? ?? false;

        if (isFavorite) favorites++;

        switch (type) {
          case 'movie':
            totalMovies++;
            break;
          case 'series':
            totalSeries++;
            break;
          case 'anime':
            totalAnime++;
            break;
          case 'manga':
            totalManga++;
            break;
        }
      }

      final stats = {
        'total': snapshot.docs.length,
        'movies': totalMovies,
        'series': totalSeries,
        'anime': totalAnime,
        'manga': totalManga,
        'favorites': favorites,
      };

      _logger.i('Collection stats: $stats');
      return Right(stats);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(
        ServerFailure(message: 'Failed to fetch collection stats'),
      );
    } catch (e) {
      _logger.e('Error fetching collection stats: $e');
      return const Left(
        UnknownFailure(message: 'An unexpected error occurred'),
      );
    }
  }

  Future<Either<Failure, List<Map<String, dynamic>>>> getTimelineData() async {
    try {
      final userId = _getCurrentUserId();
      if (userId == null) {
        return const Left(
          AuthenticationFailure(message: 'User not authenticated'),
        );
      }

      final snapshot = await _getCollectionRef(userId)
          .orderBy('addedAt', descending: true)
          .limit(50)
          .get();

      final timeline = snapshot.docs.map((doc) {
        final data = doc.data();
        return {
          'id': doc.id,
          'title': data['contentTitle'] ?? 'Unknown',
          'type': data['contentType'] ?? 'unknown',
          'date': data['addedAt'],
          'posterUrl': data['contentPosterPath'],
        };
      }).toList();

      return Right(timeline);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(
        ServerFailure(message: 'Failed to fetch timeline data'),
      );
    } catch (e) {
      _logger.e('Error fetching timeline data: $e');
      return const Left(
        UnknownFailure(message: 'An unexpected error occurred'),
      );
    }
  }

  @override
  Future<Either<Failure, List<CollectionItemEntity>>> searchInCollection(
    String query,
  ) async {
    try {
      final userId = _getCurrentUserId();
      if (userId == null) {
        return const Left(
          AuthenticationFailure(message: 'User not authenticated'),
        );
      }

      // Note: Firestore doesn't support native text search
      // For production, consider using Algolia or Elastic Search
      final snapshot = await _getCollectionRef(userId).get();

      final lowerQuery = query.toLowerCase();
      final items = snapshot.docs
          .map((doc) => CollectionItemModel.fromJson(doc.data()))
          .where(
            (item) =>
                (item.content?.title.toLowerCase().contains(lowerQuery) ??
                    false) ||
                item.recommendations
                    .any((tag) => tag.toLowerCase().contains(lowerQuery)),
          )
          .toList();

      _logger.i('Found ${items.length} items matching "$query"');
      return Right(items);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(ServerFailure(message: 'Failed to search collection'));
    } catch (e) {
      _logger.e('Error searching collection: $e');
      return const Left(
        UnknownFailure(message: 'An unexpected error occurred'),
      );
    }
  }

  /// Add the missing methods from CollectionRepository interface

  @override
  Future<Either<Failure, List<CollectionItemEntity>>> getCollectionByType(
    String type,
  ) async {
    try {
      final userId = _getCurrentUserId();
      if (userId == null) {
        return const Left(
          AuthenticationFailure(message: 'User not authenticated'),
        );
      }

      final snapshot = await _getCollectionRef(userId)
          .where('contentType', isEqualTo: type)
          .orderBy('addedAt', descending: true)
          .get();

      final items = snapshot.docs
          .map((doc) => CollectionItemModel.fromJson(doc.data()))
          .toList();

      return Right(items);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(
        ServerFailure(message: 'Failed to fetch collection by type'),
      );
    } catch (e) {
      _logger.e('Error fetching collection by type: $e');
      return const Left(
        UnknownFailure(message: 'An unexpected error occurred'),
      );
    }
  }

  @override
  Future<Either<Failure, List<CollectionItemEntity>>> getByMemoryTag(
    String tag,
  ) async {
    try {
      final userId = _getCurrentUserId();
      if (userId == null) {
        return const Left(
          AuthenticationFailure(message: 'User not authenticated'),
        );
      }

      final snapshot = await _getCollectionRef(userId)
          .where('memoryTag', isEqualTo: tag)
          .orderBy('addedAt', descending: true)
          .get();

      final items = snapshot.docs
          .map((doc) => CollectionItemModel.fromJson(doc.data()))
          .toList();

      return Right(items);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(
        ServerFailure(message: 'Failed to fetch by memory tag'),
      );
    } catch (e) {
      _logger.e('Error fetching by memory tag: $e');
      return const Left(
        UnknownFailure(message: 'An unexpected error occurred'),
      );
    }
  }

  @override
  Future<Either<Failure, bool>> isInCollection({
    required String contentId,
    required String contentType,
  }) async {
    try {
      final userId = _getCurrentUserId();
      if (userId == null) {
        return const Left(
          AuthenticationFailure(message: 'User not authenticated'),
        );
      }

      final id = '${contentType}_$contentId';
      final doc = await _getCollectionRef(userId).doc(id).get();

      return Right(doc.exists);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(ServerFailure(message: 'Failed to check collection'));
    } catch (e) {
      _logger.e('Error checking collection: $e');
      return const Left(
        UnknownFailure(message: 'An unexpected error occurred'),
      );
    }
  }

  @override
  Future<Either<Failure, Map<String, List<CollectionItemEntity>>>>
      getTimelineByPeriod() async {
    try {
      final userId = _getCurrentUserId();
      if (userId == null) {
        return const Left(
          AuthenticationFailure(message: 'User not authenticated'),
        );
      }

      final snapshot = await _getCollectionRef(userId)
          .orderBy('addedAt', descending: true)
          .get();

      final timeline = <String, List<CollectionItemEntity>>{};

      for (final doc in snapshot.docs) {
        final item = CollectionItemModel.fromJson(doc.data());
        final monthKey = item.addedAt != null
            ? '${item.addedAt!.year}-${item.addedAt!.month.toString().padLeft(2, '0')}'
            : 'unknown';

        timeline.putIfAbsent(monthKey, () => []);
        timeline[monthKey]!.add(item);
      }

      return Right(timeline);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(ServerFailure(message: 'Failed to fetch timeline'));
    } catch (e) {
      _logger.e('Error fetching timeline: $e');
      return const Left(
        UnknownFailure(message: 'An unexpected error occurred'),
      );
    }
  }

  @override
  Stream<List<CollectionItemEntity>> watchCollection() {
    final userId = _getCurrentUserId();
    if (userId == null) {
      return Stream.error(
        const AuthenticationFailure(message: 'User not authenticated'),
      );
    }

    return _getCollectionRef(userId)
        .orderBy('addedAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => CollectionItemModel.fromJson(doc.data()))
              .toList(),
        );
  }

  @override
  Future<Either<Failure, int>> getCollectionCount() async {
    try {
      final userId = _getCurrentUserId();
      if (userId == null) {
        return const Left(
          AuthenticationFailure(message: 'User not authenticated'),
        );
      }

      final snapshot = await _getCollectionRef(userId).count().get();
      return Right(snapshot.count ?? 0);
    } on FirebaseException catch (e) {
      _logger.e('Firestore Error: ${e.code} - ${e.message}');
      return const Left(
        ServerFailure(message: 'Failed to get collection count'),
      );
    } catch (e) {
      _logger.e('Error getting collection count: $e');
      return const Left(
        UnknownFailure(message: 'An unexpected error occurred'),
      );
    }
  }

  /// Get current user ID from Firebase Auth
  String? _getCurrentUserId() => FirebaseAuth.instance.currentUser?.uid;
}
