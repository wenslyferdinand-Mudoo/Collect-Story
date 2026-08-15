import 'package:dartz/dartz.dart';
import 'package:logger/logger.dart';

import '../../core/errors/failures.dart';
import '../../domain/entities/collection_item_entity.dart';
import '../../domain/repositories/collection_repository.dart';
import '../datasources/remote/backend_api_service.dart';
import '../models/collection_item_model.dart';

/// Implementation of [CollectionRepository] backed by the FastAPI backend
/// (`/api/v1/collections/*`).
///
/// This is the *only* place in the app allowed to call [BackendApiService]
/// for collection data. [CollectionNotifier] must depend on
/// [CollectionRepository], never on [BackendApiService] directly.
class CollectionRepositoryImpl implements CollectionRepository {
  CollectionRepositoryImpl({
    BackendApiService? api,
    Logger? logger,
  })  : _api = api ?? BackendApiService(),
        _logger = logger ?? Logger();

  final BackendApiService _api;
  final Logger _logger;

  @override
  Future<Either<Failure, CollectionPage>> getPage({
    String? cursor,
    int limit = 100,
  }) async {
    try {
      final response = await _api.getUserCollections(
        limit: limit,
        cursor: cursor,
      );
      final data = response.data ?? const {};
      final raw = _extractCollectionList(data);
      final items =
          raw.map(CollectionItemModel.fromJson).toList(growable: false);
      return Right(
        CollectionPage(
          items: items,
          nextCursor: data['next_cursor'] as String?,
          hasMore: (data['has_more'] as bool?) ?? false,
        ),
      );
    } catch (e) {
      _logger.e('CollectionRepository.getPage failed: $e');
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<CollectionItemEntity>>> getCollection({
    int hardCap = 2000,
  }) async {
    final items = <CollectionItemEntity>[];
    String? cursor;
    try {
      while (items.length < hardCap) {
        final result = await getPage(cursor: cursor, limit: 200);
        final failure = result.fold((f) => f, (_) => null);
        if (failure != null) {
          // If we already fetched some pages, return what we have rather
          // than losing everything to a transient failure mid-pagination.
          return items.isNotEmpty ? Right(items) : Left(failure);
        }
        final page = result.getOrElse(
          () => const CollectionPage(items: []),
        );
        items.addAll(page.items);
        if (!page.hasMore || page.nextCursor == null) break;
        cursor = page.nextCursor;
      }
      return Right(items.take(hardCap).toList(growable: false));
    } catch (e) {
      _logger.e('CollectionRepository.getCollection failed: $e');
      return items.isNotEmpty
          ? Right(items)
          : Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, CollectionItemEntity>> getCollectionItem(
    String id,
  ) async {
    try {
      final response = await _api.getCollectionItem(id);
      final data = response.data;
      if (data == null) {
        return const Left(NotFoundFailure(message: 'Collection item not found'));
      }
      return Right(CollectionItemModel.fromJson(data));
    } catch (e) {
      _logger.e('CollectionRepository.getCollectionItem failed: $e');
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, CollectionItemEntity>> addToCollection(
    CollectionItemEntity item,
  ) async {
    try {
      final body = CollectionItemModel.fromEntity(item).toJson();
      final response = await _api.addToCollection(body);
      final created = CollectionItemModel.fromJson(response.data ?? body);
      return Right(created);
    } catch (e) {
      _logger.e('CollectionRepository.addToCollection failed: $e');
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, CollectionItemEntity>> updateItem(
    CollectionItemEntity item,
  ) async {
    try {
      final response = await _api.updateCollection(
        item.id,
        CollectionItemModel.fromEntity(item).toJson(),
      );
      final data = response.data;
      if (data == null) {
        return const Left(ServerFailure(message: 'Empty response on update'));
      }
      return Right(CollectionItemModel.fromJson(data));
    } catch (e) {
      _logger.e('CollectionRepository.updateItem failed: $e');
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> removeFromCollection(String id) async {
    try {
      await _api.removeFromCollection(id);
      return const Right(null);
    } catch (e) {
      _logger.e('CollectionRepository.removeFromCollection failed: $e');
      return Left(ServerFailure(message: e.toString()));
    }
  }

  // ====================
  // Helpers
  // ====================

  List<Map<String, dynamic>> _extractCollectionList(dynamic raw) {
    if (raw is List) {
      return raw.whereType<Map<String, dynamic>>().toList();
    }
    if (raw is Map<String, dynamic>) {
      final nested = raw['collections'];
      if (nested is List) {
        return nested
            .whereType<Map<dynamic, dynamic>>()
            .map(Map<String, dynamic>.from)
            .toList();
      }
    }
    return const [];
  }
}
