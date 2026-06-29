/*
 * Collect Story - AniList Repository Implementation
 * Implements AniListRepository using remote data source
 */

import 'package:dartz/dartz.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/errors/exceptions.dart';
import '../../../../core/errors/failures.dart';
import '../../domain/repositories/anilist_repository.dart';
import '../datasources/anilist_remote_source.dart';
import '../models/anime_model.dart';
import '../models/manga_model.dart';

@LazySingleton(as: AniListRepository)
class AniListRepositoryImpl implements AniListRepository {
  AniListRepositoryImpl(this._remoteSource);
  final AniListRemoteSource _remoteSource;

  @override
  Future<Either<Failure, List<AnimeModel>>> searchAnime(
    String query, {
    int page = 1,
  }) async {
    try {
      final result = await _remoteSource.searchAnime(query, page: page);
      return Right(result);
    } on AuthenticationException catch (e) {
      return Left(AuthenticationFailure(message: e.message));
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message));
    } on NetworkException catch (e) {
      return Left(NetworkFailure(message: e.message));
    } catch (e) {
      return Left(UnknownFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<MangaModel>>> searchManga(
    String query, {
    int page = 1,
  }) async {
    try {
      final result = await _remoteSource.searchManga(query, page: page);
      return Right(result);
    } on AuthenticationException catch (e) {
      return Left(AuthenticationFailure(message: e.message));
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message));
    } on NetworkException catch (e) {
      return Left(NetworkFailure(message: e.message));
    } catch (e) {
      return Left(UnknownFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, AnimeModel>> getAnimeDetails(int animeId) async {
    try {
      final result = await _remoteSource.getAnimeDetails(animeId);
      return Right(result);
    } on NotFoundException catch (e) {
      return Left(NotFoundFailure(message: e.message));
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message));
    } catch (e) {
      return Left(UnknownFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, MangaModel>> getMangaDetails(int mangaId) async {
    try {
      final result = await _remoteSource.getMangaDetails(mangaId);
      return Right(result);
    } on NotFoundException catch (e) {
      return Left(NotFoundFailure(message: e.message));
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message));
    } catch (e) {
      return Left(UnknownFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<AnimeModel>>> getTrendingAnime({
    int page = 1,
    int perPage = 20,
  }) async {
    try {
      final result =
          await _remoteSource.getTrendingAnime(page: page, perPage: perPage);
      return Right(result);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message));
    } catch (e) {
      return Left(UnknownFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<AnimeModel>>> getPopularAnime({
    int page = 1,
    int perPage = 20,
  }) async {
    try {
      final result =
          await _remoteSource.getPopularAnime(page: page, perPage: perPage);
      return Right(result);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message));
    } catch (e) {
      return Left(UnknownFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, Map<String, List<dynamic>>>> searchAll(
    String query, {
    int page = 1,
  }) async {
    try {
      final result = await _remoteSource.searchAll(query, page: page);
      return Right(result);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message));
    } catch (e) {
      return Left(UnknownFailure(message: e.toString()));
    }
  }
}
