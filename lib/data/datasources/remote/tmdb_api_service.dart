import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

import '../../../core/constants/app_constants.dart';

part 'tmdb_api_service.g.dart';

@RestApi(baseUrl: AppConstants.tmdbBaseUrl)
abstract class TmdbApiService {
  factory TmdbApiService(Dio dio, {String baseUrl}) = _TmdbApiService;

  @GET('/search/movie')
  Future<HttpResponse<Map<String, dynamic>>> searchMovies(
    @Query('api_key') String apiKey,
    @Query('query') String query,
    @Query('page') int page,
    @Query('language') String language,
  );

  @GET('/search/tv')
  Future<HttpResponse<Map<String, dynamic>>> searchSeries(
    @Query('api_key') String apiKey,
    @Query('query') String query,
    @Query('page') int page,
    @Query('language') String language,
  );

  @GET('/movie/{movie_id}')
  Future<HttpResponse<Map<String, dynamic>>> getMovieDetails(
    @Path('movie_id') String movieId,
    @Query('api_key') String apiKey,
    @Query('language') String language,
  );

  @GET('/tv/{series_id}')
  Future<HttpResponse<Map<String, dynamic>>> getSeriesDetails(
    @Path('series_id') String seriesId,
    @Query('api_key') String apiKey,
    @Query('language') String language,
  );

  @GET('/trending/movie/{time_window}')
  Future<HttpResponse<Map<String, dynamic>>> getTrendingMovies(
    @Path('time_window') String timeWindow,
    @Query('api_key') String apiKey,
    @Query('page') int page,
    @Query('language') String language,
  );

  @GET('/trending/tv/{time_window}')
  Future<HttpResponse<Map<String, dynamic>>> getTrendingSeries(
    @Path('time_window') String timeWindow,
    @Query('api_key') String apiKey,
    @Query('page') int page,
    @Query('language') String language,
  );

  @GET('/movie/popular')
  Future<HttpResponse<Map<String, dynamic>>> getPopularMovies(
    @Query('api_key') String apiKey,
    @Query('page') int page,
    @Query('language') String language,
  );

  @GET('/tv/popular')
  Future<HttpResponse<Map<String, dynamic>>> getPopularSeries(
    @Query('api_key') String apiKey,
    @Query('page') int page,
    @Query('language') String language,
  );

  @GET('/movie/top_rated')
  Future<HttpResponse<Map<String, dynamic>>> getTopRatedMovies(
    @Query('api_key') String apiKey,
    @Query('page') int page,
    @Query('language') String language,
  );

  @GET('/tv/top_rated')
  Future<HttpResponse<Map<String, dynamic>>> getTopRatedSeries(
    @Query('api_key') String apiKey,
    @Query('page') int page,
    @Query('language') String language,
  );

  @GET('/movie/now_playing')
  Future<HttpResponse<Map<String, dynamic>>> getNowPlayingMovies(
    @Query('api_key') String apiKey,
    @Query('page') int page,
    @Query('language') String language,
  );

  @GET('/movie/upcoming')
  Future<HttpResponse<Map<String, dynamic>>> getUpcomingMovies(
    @Query('api_key') String apiKey,
    @Query('page') int page,
    @Query('language') String language,
  );

  @GET('/genre/movie/list')
  Future<HttpResponse<Map<String, dynamic>>> getMovieGenres(
    @Query('api_key') String apiKey,
    @Query('language') String language,
  );

  @GET('/genre/tv/list')
  Future<HttpResponse<Map<String, dynamic>>> getSeriesGenres(
    @Query('api_key') String apiKey,
    @Query('language') String language,
  );

  @GET('/discover/movie')
  Future<HttpResponse<Map<String, dynamic>>> discoverMovies(
    @Query('api_key') String apiKey,
    @Query('page') int page,
    @Query('language') String language,
    @Query('with_genres') String? genre,
    @Query('primary_release_year') int? year,
    @Query('sort_by') String? sortBy,
  );

  @GET('/discover/tv')
  Future<HttpResponse<Map<String, dynamic>>> discoverSeries(
    @Query('api_key') String apiKey,
    @Query('page') int page,
    @Query('language') String language,
    @Query('with_genres') String? genre,
    @Query('first_air_date_year') int? year,
    @Query('sort_by') String? sortBy,
  );

  @GET('/movie/{movie_id}/similar')
  Future<HttpResponse<Map<String, dynamic>>> getSimilarMovies(
    @Path('movie_id') String movieId,
    @Query('api_key') String apiKey,
    @Query('page') int page,
    @Query('language') String language,
  );

  @GET('/tv/{series_id}/similar')
  Future<HttpResponse<Map<String, dynamic>>> getSimilarSeries(
    @Path('series_id') String seriesId,
    @Query('api_key') String apiKey,
    @Query('page') int page,
    @Query('language') String language,
  );

  @GET('/movie/{movie_id}/recommendations')
  Future<HttpResponse<Map<String, dynamic>>> getMovieRecommendations(
    @Path('movie_id') String movieId,
    @Query('api_key') String apiKey,
    @Query('page') int page,
    @Query('language') String language,
  );

  @GET('/tv/{series_id}/recommendations')
  Future<HttpResponse<Map<String, dynamic>>> getSeriesRecommendations(
    @Path('series_id') String seriesId,
    @Query('api_key') String apiKey,
    @Query('page') int page,
    @Query('language') String language,
  );

  @GET('/movie/{movie_id}/watch/providers')
  Future<HttpResponse<Map<String, dynamic>>> getMovieWatchProviders(
    @Path('movie_id') String movieId,
    @Query('api_key') String apiKey,
  );

  @GET('/tv/{series_id}/watch/providers')
  Future<HttpResponse<Map<String, dynamic>>> getSeriesWatchProviders(
    @Path('series_id') String seriesId,
    @Query('api_key') String apiKey,
  );
}
