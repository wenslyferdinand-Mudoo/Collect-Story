import 'package:equatable/equatable.dart';

class ContentEntity extends Equatable {
  const ContentEntity({
    required this.id,
    required this.title,
    this.originalTitle,
    this.overview,
    this.posterPath,
    this.backdropPath,
    required this.type,
    this.genres = const [],
    this.rating,
    this.releaseYear,
    this.releaseDate,
    this.runtime,
    this.status,
    this.originalLanguage,
    this.productionCountries,
    this.studio,
    this.episodeCount,
    this.seasonCount,
    this.platforms,
    this.isAdult = false,
    this.popularity = 0.0,
    this.voteCount,
    this.addedAt,
    this.updatedAt,
    this.isCatalogFallback = false,
    this.isCatalogPartial = false,
  });
  final String id;
  final String title;
  final String? originalTitle;
  final String? overview;
  final String? posterPath;
  final String? backdropPath;
  final String type; // movie, series, anime, manga, comic
  final List<String> genres;
  final double? rating;
  final int? releaseYear;
  final String? releaseDate;
  final int? runtime; // in minutes
  final String? status;
  final String? originalLanguage;
  final List<String>? productionCountries;
  final String? studio;
  final int? episodeCount;
  final int? seasonCount;
  final List<String>? platforms;
  final bool isAdult;
  final double popularity;
  final int? voteCount;
  final DateTime? addedAt;
  final DateTime? updatedAt;
  final bool isCatalogFallback;

  /// Local presentation metadata, not a verified complete provider result.
  final bool isCatalogPartial;

  @override
  List<Object?> get props => [
        id,
        title,
        type,
        posterPath,
      ];

  ContentEntity copyWith({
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
    bool? isCatalogFallback,
    bool? isCatalogPartial,
  }) {
    return ContentEntity(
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
      isCatalogFallback: isCatalogFallback ?? this.isCatalogFallback,
      isCatalogPartial: isCatalogPartial ?? this.isCatalogPartial,
    );
  }

  bool get isMovie => type == 'movie';
  bool get isSeries => type == 'series' || type == 'tv';
  bool get isAnime => type == 'anime';
  bool get isManga => type == 'manga';
  bool get isComic => type == 'comic';

  String get displayTitle => title;
  String? get posterUrl => posterPath;
  String? get backdropUrl => backdropPath;

  String get formattedRuntime {
    if (runtime == null) return '';
    final hours = runtime! ~/ 60;
    final minutes = runtime! % 60;
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }
    return '${minutes}m';
  }
}
