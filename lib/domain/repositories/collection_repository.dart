import 'package:dartz/dartz.dart';

import '../../core/errors/failures.dart';
import '../entities/collection_item_entity.dart';

/// One page of the user's collection, ordered by most recently added.
///
/// [nextCursor] is opaque — pass it back to [CollectionRepository.getPage]
/// to fetch the following page. [hasMore] is `false` once the end of the
/// collection has been reached.
class CollectionPage {
  const CollectionPage({
    required this.items,
    this.nextCursor,
    this.hasMore = false,
  });

  final List<CollectionItemEntity> items;
  final String? nextCursor;
  final bool hasMore;
}

/// Abstraction over the data source(s) backing the user's collection.
///
/// [CollectionNotifier] (`lib/presentation/providers/collection_provider.dart`)
/// depends only on this interface — never on [BackendApiService] directly —
/// so the data source (backend API today, potentially Firestore-direct or a
/// local-first store tomorrow) can change without touching UI/state code.
abstract class CollectionRepository {
  /// Get a single page of the collection (cursor-based pagination). The
  /// backend caps a single collection read at a safe size so it never
  /// silently truncates large collections — call this repeatedly with the
  /// returned [CollectionPage.nextCursor] until [CollectionPage.hasMore] is
  /// `false` to reconstruct the full collection.
  Future<Either<Failure, CollectionPage>> getPage({
    String? cursor,
    int limit = 100,
  });

  /// Get the current user's entire collection by walking all pages, bounded
  /// by [hardCap] as a safety net against pathological collections.
  Future<Either<Failure, List<CollectionItemEntity>>> getCollection({
    int hardCap = 2000,
  });

  /// Get a single collection item by ID.
  Future<Either<Failure, CollectionItemEntity>> getCollectionItem(String id);

  /// Add an item to the collection. [item] carries the denormalized
  /// [CollectionItemEntity.content] so the backend can store title/poster
  /// without a second round-trip.
  Future<Either<Failure, CollectionItemEntity>> addToCollection(
    CollectionItemEntity item,
  );

  /// Update an existing collection item (rating, memory tag, favorite, ...).
  Future<Either<Failure, CollectionItemEntity>> updateItem(
    CollectionItemEntity item,
  );

  /// Remove an item from the collection.
  Future<Either<Failure, void>> removeFromCollection(String id);
}
