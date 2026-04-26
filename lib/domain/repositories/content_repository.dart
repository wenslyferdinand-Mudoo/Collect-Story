import 'package:dartz/dartz.dart';

import '../../core/errors/failures.dart';
import '../entities/content_entity.dart';

abstract class ContentRepository {
  /// Search content across all types
  Future<Either<Failure, List<ContentEntity>>> searchContent({
    required String query,
    String? type, // movie, series, anime, manga, comic
    int page = 1,
  });
  
  /// Get trending content
  Future<Either<Failure, List<ContentEntity>>> getTrending({
    String? type,
    String timeWindow = 'week', // day, week
  });
  
  /// Get popular content
  Future<Either<Failure, List<ContentEntity>>> getPopular({
    String? type,
    int page = 1,
  });
  
  /// Get top rated content
  Future<Either<Failure, List<ContentEntity>>> getTopRated({
    String? type,
    int page = 1,
  });
  
  /// Get new releases
  Future<Either<Failure, List<ContentEntity>>> getNewReleases({
    String? type,
    int page = 1,
  });
  
  /// Get content by genre
  Future<Either<Failure, List<ContentEntity>>> getByGenre({
    required String genre,
    String? type,
    int page = 1,
  });
  
  /// Get content details by ID
  Future<Either<Failure, ContentEntity>> getContentDetails({
    required String id,
    required String type,
  });
  
  /// Get similar content
  Future<Either<Failure, List<ContentEntity>>> getSimilar({
    required String id,
    required String type,
  });
  
  /// Get recommendations based on content
  Future<Either<Failure, List<ContentEntity>>> getRecommendations({
    required String id,
    required String type,
  });
  
  /// Get genres list
  Future<Either<Failure, Map<String, String>>> getGenres(String type);
  
  /// Discover content with filters
  Future<Either<Failure, List<ContentEntity>>> discover({
    String? type,
    String? genre,
    int? year,
    String? sortBy,
    int page = 1,
  });
}
