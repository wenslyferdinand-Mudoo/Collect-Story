import 'package:dartz/dartz.dart';

import '../../core/errors/failures.dart';
import '../entities/collection_item_entity.dart';

abstract class CollectionRepository {
  /// Get all collection items for current user
  Future<Either<Failure, List<CollectionItemEntity>>> getCollection();

  /// Get collection items by type
  Future<Either<Failure, List<CollectionItemEntity>>> getCollectionByType(
    String type,
  );

  /// Get collection items by memory tag
  Future<Either<Failure, List<CollectionItemEntity>>> getByMemoryTag(
    String tag,
  );

  /// Get favorites
  Future<Either<Failure, List<CollectionItemEntity>>> getFavorites();

  /// Get collection item by ID
  Future<Either<Failure, CollectionItemEntity?>> getCollectionItem(String id);

  /// Check if content is in collection
  Future<Either<Failure, bool>> isInCollection({
    required String contentId,
    required String contentType,
  });

  /// Add item to collection
  Future<Either<Failure, CollectionItemEntity>> addToCollection({
    required String contentId,
    required String contentType,
    DateTime? watchedDate,
    String? memoryTag,
    String? rating,
    List<String>? recommendations,
    String? review,
    bool isFavorite = false,
  });

  /// Update collection item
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
  });

  /// Remove from collection
  Future<Either<Failure, void>> removeFromCollection(String id);

  /// Toggle favorite status
  Future<Either<Failure, CollectionItemEntity>> toggleFavorite(String id);

  /// Get collection stats
  Future<Either<Failure, Map<String, dynamic>>> getCollectionStats();

  /// Get timeline data
  Future<Either<Failure, Map<String, List<CollectionItemEntity>>>>
      getTimelineByPeriod();

  /// Stream of collection changes
  Stream<List<CollectionItemEntity>> watchCollection();

  /// Get total count
  Future<Either<Failure, int>> getCollectionCount();

  /// Search in collection
  Future<Either<Failure, List<CollectionItemEntity>>> searchInCollection(
    String query,
  );
}
