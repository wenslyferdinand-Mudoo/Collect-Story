import 'package:dartz/dartz.dart';
import '../../core/errors/failures.dart';
import '../../domain/entities/content_entity.dart';
import '../../domain/repositories/content_repository.dart';
import '../datasources/remote/backend_api_service.dart';

class ContentRepositoryImpl implements ContentRepository {
  ContentRepositoryImpl(this._api);

  final BackendApiService _api;

  @override
  Future<Either<Failure, List<ContentEntity>>> searchContent({
    required String query,
    String? type,
    int page = 1,
  }) async {
    try {
      final response = await _api.searchContent(query, type ?? 'movie', page);
      final results = response.data?['results'] as List? ?? [];
      return Right(
        results
            .map(
                (e) => _mapToEntity(e as Map<String, dynamic>, type ?? 'movie'))
            .toList(),
      );
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getTrending({
    String? type,
    String timeWindow = 'week',
  }) async {
    try {
      final response = await _api.getTrendingContent();
      final results = response.data?['results'] as List? ?? [];
      return Right(
        results
            .map(
              (e) => _mapToEntity(
                e as Map<String, dynamic>,
                e['media_type']?.toString() ?? 'movie',
              ),
            )
            .toList(),
      );
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getPopular({
    String? type,
    int page = 1,
  }) async {
    try {
      final response =
          await _api.getPopularContent(mediaType: type ?? 'movie', page: page);
      final results = response.data?['results'] as List? ?? [];
      return Right(
        results
            .map(
                (e) => _mapToEntity(e as Map<String, dynamic>, type ?? 'movie'))
            .toList(),
      );
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getTopRated({
    String? type,
    int page = 1,
  }) async {
    try {
      final response =
          await _api.getTopRatedContent(mediaType: type ?? 'movie', page: page);
      final results = response.data?['results'] as List? ?? [];
      return Right(
        results
            .map(
                (e) => _mapToEntity(e as Map<String, dynamic>, type ?? 'movie'))
            .toList(),
      );
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getNewReleases({
    String? type,
    int page = 1,
  }) async {
    return getPopular(type: type, page: page);
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getByGenre({
    required String genre,
    String? type,
    int page = 1,
  }) async {
    try {
      final response = await _api.discoverContent(
        mediaType: type ?? 'movie',
        genre: genre,
        page: page,
      );
      final results = response.data?['results'] as List? ?? [];
      return Right(
        results
            .map(
                (e) => _mapToEntity(e as Map<String, dynamic>, type ?? 'movie'))
            .toList(),
      );
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, ContentEntity>> getContentDetails({
    required String id,
    required String type,
  }) async {
    try {
      final response = await _api.getContentDetails(id, type);
      if (response.data == null) {
        return const Left(ServerFailure(message: 'Data not found'));
      }
      return Right(_mapToEntity(response.data!, type));
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getSimilar({
    required String id,
    required String type,
  }) async {
    try {
      final response = await _api.getSimilarContent(id, type);
      final results = response.data?['results'] as List? ?? [];
      return Right(
        results
            .map((e) => _mapToEntity(e as Map<String, dynamic>, type))
            .toList(),
      );
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getRecommendations({
    required String id,
    required String type,
  }) async {
    try {
      final response = await _api.getRecommendations(id, type);
      final results = response.data?['results'] as List? ?? [];
      return Right(
        results
            .map((e) => _mapToEntity(e as Map<String, dynamic>, type))
            .toList(),
      );
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, Map<String, String>>> getGenres(String type) async {
    try {
      final response = type == 'movie'
          ? await _api.getMovieGenres(
              'placeholder_key',
              'fr-FR',
            ) // API Key is handled by BackendApiService/Dio Interceptor
          : await _api.getSeriesGenres('placeholder_key', 'fr-FR');

      final genres = response.data?['genres'] as List? ?? [];
      final map = {
        for (var g in genres)
          (g as Map<String, dynamic>)['id'].toString(): g['name'].toString(),
      };
      return Right(map);
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> discover({
    String? type,
    String? genre,
    int? year,
    String? sortBy,
    int page = 1,
  }) async {
    try {
      final response = await _api.discoverContent(
        mediaType: type ?? 'movie',
        genre: genre,
        year: year,
        page: page,
      );
      final results = response.data?['results'] as List? ?? [];
      return Right(
        results
            .map(
                (e) => _mapToEntity(e as Map<String, dynamic>, type ?? 'movie'))
            .toList(),
      );
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  ContentEntity _mapToEntity(Map<String, dynamic> json, String type) {
    return ContentEntity(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? json['name'] ?? '').toString(),
      originalTitle:
          (json['original_title'] ?? json['original_name'])?.toString(),
      overview: json['overview']?.toString(),
      posterPath: json['poster_path']?.toString(),
      backdropPath: json['backdrop_path']?.toString(),
      type: type,
      rating: (json['vote_average'] as num?)?.toDouble(),
      releaseYear: _extractYear(json['release_date'] ?? json['first_air_date']),
      releaseDate: (json['release_date'] ?? json['first_air_date'])?.toString(),
      runtime: json['runtime'] as int?,
      status: json['status']?.toString(),
      originalLanguage: json['original_language']?.toString(),
      popularity: (json['popularity'] as num?)?.toDouble() ?? 0.0,
      voteCount: (json['vote_count'] as num?)?.toInt(),
    );
  }

  int? _extractYear(dynamic date) {
    if (date == null || date is! String || date.length < 4) return null;
    return int.tryParse(date.substring(0, 4));
  }
}
