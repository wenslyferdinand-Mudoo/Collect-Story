import 'package:dartz/dartz.dart';

import '../../core/errors/failures.dart';
import '../entities/content_entity.dart';

/// Abstraction over content discovery data sources (FastAPI backend, with a
/// direct-to-TMDB fallback for resilience).
///
/// [DiscoveryNotifier] (`lib/presentation/providers/discovery_provider.dart`)
/// depends only on this interface — never on `BackendApiService` or
/// `TmdbDirectService` directly.
abstract class ContentRepository {
  /// Trending content (movies + TV) for the home screen hero/rail.
  Future<Either<Failure, List<ContentEntity>>> getTrending();

  /// Popular content.
  Future<Either<Failure, List<ContentEntity>>> getPopular();

  /// Top rated content.
  Future<Either<Failure, List<ContentEntity>>> getTopRated();

  /// Simple search (single content type).
  Future<Either<Failure, List<ContentEntity>>> search(
    String query, {
    String type = 'movie',
  });

  /// Unified search across all content types with optional filters.
  Future<Either<Failure, List<ContentEntity>>> unifiedSearch(
    String query, {
    String type = 'all',
    String? genre,
    int? year,
    double? minRating,
    int page = 1,
  });
}
