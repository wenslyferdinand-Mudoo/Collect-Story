import '../../domain/entities/content_entity.dart';

class ContentModel extends ContentEntity {

  factory ContentModel.fromJson(Map<String, dynamic> json) {
    return ContentModel(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'Unknown',
      originalTitle: json['originalTitle'] as String?,
      overview: json['overview'] as String?,
      posterPath: json['posterPath'] as String?,
      backdropPath: json['backdropPath'] as String?,
      type: (json['type'] as String?) ?? 'movie',
      genres: (json['genres'] as List<dynamic>?)?.cast<String>() ?? [],
      rating: (json['rating'] as num?)?.toDouble(),
      releaseYear: json['releaseYear'] as int?,
      releaseDate: json['releaseDate'] as String?,
      runtime: json['runtime'] as int?,
      status: json['status'] as String?,
      originalLanguage: json['originalLanguage'] as String?,
      productionCountries:
          (json['productionCountries'] as List<dynamic>?)?.cast<String>(),
      studio: json['studio'] as String?,
      episodeCount: json['episodeCount'] as int?,
      seasonCount: json['seasonCount'] as int?,
      platforms: (json['platforms'] as List<dynamic>?)?.cast<String>(),
      isAdult: (json['isAdult'] as bool?) ?? false,
      popularity: (json['popularity'] as num?)?.toDouble() ?? 0.0,
      voteCount: json['voteCount'] as int?,
    );
  }
  const ContentModel({
    required super.id,
    required super.title,
    super.originalTitle,
    super.overview,
    super.posterPath,
    super.backdropPath,
    required super.type,
    super.genres = const [],
    super.rating,
    super.releaseYear,
    super.releaseDate,
    super.runtime,
    super.status,
    super.originalLanguage,
    super.productionCountries,
    super.studio,
    super.episodeCount,
    super.seasonCount,
    super.platforms,
    super.isAdult = false,
    super.popularity = 0.0,
    super.voteCount,
    super.addedAt,
    super.updatedAt,
  });

  /// Create from ContentEntity
  factory ContentModel.fromEntity(ContentEntity entity) {
    return ContentModel(
      id: entity.id,
      title: entity.title,
      originalTitle: entity.originalTitle,
      overview: entity.overview,
      posterPath: entity.posterPath,
      backdropPath: entity.backdropPath,
      type: entity.type,
      genres: entity.genres,
      rating: entity.rating,
      releaseYear: entity.releaseYear,
      releaseDate: entity.releaseDate,
      runtime: entity.runtime,
      status: entity.status,
      originalLanguage: entity.originalLanguage,
      productionCountries: entity.productionCountries,
      studio: entity.studio,
      episodeCount: entity.episodeCount,
      seasonCount: entity.seasonCount,
      platforms: entity.platforms,
      isAdult: entity.isAdult,
      popularity: entity.popularity,
      voteCount: entity.voteCount,
    );
  }

  factory ContentModel.fromTmdbMovie(Map<String, dynamic> json) {
    final releaseDate = json['release_date'] as String?;
    final year = releaseDate != null && releaseDate.isNotEmpty
        ? int.tryParse(releaseDate.split('-')[0])
        : null;

    return ContentModel(
      id: (json['id'] as num?)?.toString() ?? '',
      title:
          (json['title'] as String?) ?? (json['name'] as String?) ?? 'Unknown',
      originalTitle: (json['original_title'] as String?) ??
          json['original_name'] as String?,
      overview: json['overview'] as String?,
      posterPath: json['poster_path'] != null
          ? 'https://image.tmdb.org/t/p/w500${json['poster_path']}'
          : null,
      backdropPath: json['backdrop_path'] != null
          ? 'https://image.tmdb.org/t/p/original${json['backdrop_path']}'
          : null,
      type: 'movie',
      genres: _parseGenres(json['genres']) ?? [],
      rating: (json['vote_average'] as num?)?.toDouble(),
      releaseYear: year,
      releaseDate: releaseDate,
      runtime: json['runtime'] as int?,
      status: json['status'] as String?,
      originalLanguage: json['original_language'] as String?,
      productionCountries: _parseCountries(json['production_countries']),
      studio: _parseStudio(json['production_companies']),
      isAdult: (json['adult'] as bool?) ?? false,
      popularity: (json['popularity'] as num?)?.toDouble() ?? 0.0,
      voteCount: json['vote_count'] as int?,
    );
  }

  factory ContentModel.fromTmdbSeries(Map<String, dynamic> json) {
    final firstAirDate = json['first_air_date'] as String?;
    final year = firstAirDate != null && firstAirDate.isNotEmpty
        ? int.tryParse(firstAirDate.split('-')[0])
        : null;

    return ContentModel(
      id: (json['id'] as num?)?.toString() ?? '',
      title:
          (json['name'] as String?) ?? (json['title'] as String?) ?? 'Unknown',
      originalTitle: (json['original_name'] as String?) ??
          json['original_title'] as String?,
      overview: json['overview'] as String?,
      posterPath: json['poster_path'] != null
          ? 'https://image.tmdb.org/t/p/w500${json['poster_path']}'
          : null,
      backdropPath: json['backdrop_path'] != null
          ? 'https://image.tmdb.org/t/p/original${json['backdrop_path']}'
          : null,
      type: 'series',
      genres: _parseGenres(json['genres']) ?? [],
      rating: (json['vote_average'] as num?)?.toDouble(),
      releaseYear: year,
      releaseDate: firstAirDate,
      status: json['status'] as String?,
      originalLanguage: json['original_language'] as String?,
      productionCountries: _parseCountries(json['origin_country']),
      episodeCount: json['number_of_episodes'] as int?,
      seasonCount: json['number_of_seasons'] as int?,
      popularity: (json['popularity'] as num?)?.toDouble() ?? 0.0,
      voteCount: json['vote_count'] as int?,
    );
  }

  factory ContentModel.fromAnilistAnime(Map<String, dynamic> json) {
    final media = json['media'] ?? json;
    final titleData = media['title'] ?? {};
    final coverImage = media['coverImage'] ?? {};
    final bannerImage = media['bannerImage'];
    final startDate = media['startDate'] ?? {};
    final year = startDate['year'] as int?;

    return ContentModel(
      id: media['id'].toString(),
      title: (titleData['english'] as String?) ??
          (titleData['romaji'] as String?) ??
          (titleData['native'] as String?) ??
          'Unknown',
      originalTitle: titleData['romaji'] as String?,
      overview: media['description'] as String?,
      posterPath: (coverImage['large'] ?? coverImage['medium']) as String?,
      backdropPath: bannerImage as String?,
      type: 'anime',
      genres: (media['genres'] as List<dynamic>?)?.cast<String>() ?? [],
      rating: media['averageScore'] != null
          ? (media['averageScore'] as num).toDouble() / 10
          : null,
      releaseYear: year,
      status: media['status'] as String?,
      originalLanguage: media['countryOfOrigin'] as String?,
      episodeCount: media['episodes'] as int?,
      seasonCount: media['seasons'] as int?,
      popularity: (media['popularity'] as num?)?.toDouble() ?? 0.0,
      voteCount: media['favourites'] as int?,
    );
  }

  factory ContentModel.fromAnilistManga(Map<String, dynamic> json) {
    final media = json['media'] ?? json;
    final titleData = media['title'] ?? {};
    final coverImage = media['coverImage'] ?? {};
    final bannerImage = media['bannerImage'];
    final startDate = media['startDate'] ?? {};
    final year = startDate['year'] as int?;

    return ContentModel(
      id: media['id'].toString(),
      title: (titleData['english'] as String?) ??
          (titleData['romaji'] as String?) ??
          (titleData['native'] as String?) ??
          'Unknown',
      originalTitle: titleData['romaji'] as String?,
      overview: media['description'] as String?,
      posterPath: (coverImage['large'] ?? coverImage['medium']) as String?,
      backdropPath: bannerImage as String?,
      type: 'manga',
      genres: (media['genres'] as List<dynamic>?)?.cast<String>() ?? [],
      rating: media['averageScore'] != null
          ? (media['averageScore'] as num).toDouble() / 10
          : null,
      releaseYear: year,
      status: media['status'] as String?,
      originalLanguage: media['countryOfOrigin'] as String?,
      episodeCount: media['chapters'] as int?,
      seasonCount: media['volumes'] as int?,
      popularity: (media['popularity'] as num?)?.toDouble() ?? 0.0,
      voteCount: media['favourites'] as int?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'originalTitle': originalTitle,
      'overview': overview,
      'posterPath': posterPath,
      'backdropPath': backdropPath,
      'type': type,
      'genres': genres,
      'rating': rating,
      'releaseYear': releaseYear,
      'releaseDate': releaseDate,
      'runtime': runtime,
      'status': status,
      'originalLanguage': originalLanguage,
      'productionCountries': productionCountries,
      'studio': studio,
      'episodeCount': episodeCount,
      'seasonCount': seasonCount,
      'platforms': platforms,
      'isAdult': isAdult,
      'popularity': popularity,
      'voteCount': voteCount,
    };
  }

  ContentModel copyWithModel({
    String? id,
    String? title,
    String? originalTitle,
    String? overview,
    String? posterPath,
    String? backdropPath,
    String? type,
    List<String>? genres,
    double? rating,
    int? releaseYear,
    String? releaseDate,
    int? runtime,
    String? status,
    String? originalLanguage,
    List<String>? productionCountries,
    String? studio,
    int? episodeCount,
    int? seasonCount,
    List<String>? platforms,
    bool? isAdult,
    double? popularity,
    int? voteCount,
    DateTime? addedAt,
    DateTime? updatedAt,
  }) {
    return ContentModel(
      id: id ?? this.id,
      title: title ?? this.title,
      originalTitle: originalTitle ?? this.originalTitle,
      overview: overview ?? this.overview,
      posterPath: posterPath ?? this.posterPath,
      backdropPath: backdropPath ?? this.backdropPath,
      type: type ?? this.type,
      genres: genres ?? this.genres,
      rating: rating ?? this.rating,
      releaseYear: releaseYear ?? this.releaseYear,
      releaseDate: releaseDate ?? this.releaseDate,
      runtime: runtime ?? this.runtime,
      status: status ?? this.status,
      originalLanguage: originalLanguage ?? this.originalLanguage,
      productionCountries: productionCountries ?? this.productionCountries,
      studio: studio ?? this.studio,
      episodeCount: episodeCount ?? this.episodeCount,
      seasonCount: seasonCount ?? this.seasonCount,
      platforms: platforms ?? this.platforms,
      isAdult: isAdult ?? this.isAdult,
      popularity: popularity ?? this.popularity,
      voteCount: voteCount ?? this.voteCount,
      addedAt: addedAt ?? this.addedAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  static List<String>? _parseGenres(dynamic genresData) {
    if (genresData == null) return null;
    if (genresData is List) {
      return genresData
          .map((g) => g['name']?.toString() ?? g.toString())
          .toList();
    }
    return null;
  }

  static List<String>? _parseCountries(dynamic countriesData) {
    if (countriesData == null) return null;
    if (countriesData is List) {
      return countriesData
          .map((c) {
            if (c is String) return c;
            return c['iso_3166_1']?.toString() ?? c['name']?.toString();
          })
          .whereType<String>()
          .toList();
    }
    return null;
  }

  static String? _parseStudio(dynamic companiesData) {
    if (companiesData == null ||
        companiesData is! List ||
        companiesData.isEmpty) {
      return null;
    }
    final company = companiesData.first;
    return company['name']?.toString();
  }
}
