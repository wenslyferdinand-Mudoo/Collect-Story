/*
 * Collect Story - AniList Repository Interface
 * Defines contract for AniList data operations
 */

import 'package:dartz/dartz.dart';
import '../../../../core/errors/failures.dart';
import '../../data/models/anime_model.dart';
import '../../data/models/manga_model.dart';

abstract class AniListRepository {
  /// Search anime by query string
  Future<Either<Failure, List<AnimeModel>>> searchAnime(String query,
      {int page = 1});

  /// Search manga by query string
  Future<Either<Failure, List<MangaModel>>> searchManga(String query,
      {int page = 1});

  /// Get detailed anime information
  Future<Either<Failure, AnimeModel>> getAnimeDetails(int animeId);

  /// Get detailed manga information
  Future<Either<Failure, MangaModel>> getMangaDetails(int mangaId);

  /// Get trending anime
  Future<Either<Failure, List<AnimeModel>>> getTrendingAnime(
      {int page = 1, int perPage = 20});

  /// Get popular anime
  Future<Either<Failure, List<AnimeModel>>> getPopularAnime(
      {int page = 1, int perPage = 20});

  /// Search both anime and manga
  Future<Either<Failure, Map<String, List<dynamic>>>> searchAll(String query,
      {int page = 1});
}
