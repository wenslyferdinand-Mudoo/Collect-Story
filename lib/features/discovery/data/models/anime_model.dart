/*
 * Collect Story - Anime Model
 * Simple data model for AniList anime data
 */

class AnimeModel {
  final int id;
  final String title;
  final String? description;
  final String? coverImage;
  final String? bannerImage;
  final int? episodes;
  final int? duration;
  final String? status;
  final String? season;
  final int? seasonYear;
  final String? format;
  final String? source;
  final List<String>? genres;
  final double? averageScore;
  final int? popularity;
  final String? startDate;
  final String? endDate;
  final String type;

  AnimeModel({
    required this.id,
    required this.title,
    this.description,
    this.coverImage,
    this.bannerImage,
    this.episodes,
    this.duration,
    this.status,
    this.season,
    this.seasonYear,
    this.format,
    this.source,
    this.genres,
    this.averageScore,
    this.popularity,
    this.startDate,
    this.endDate,
    this.type = 'ANIME',
  });

  factory AnimeModel.fromJson(Map<String, dynamic> json) {
    return AnimeModel(
      id: json['id'] as int,
      title: json['title'] as String,
      description: json['description'] as String?,
      coverImage: json['coverImage'] as String?,
      bannerImage: json['bannerImage'] as String?,
      episodes: json['episodes'] as int?,
      duration: json['duration'] as int?,
      status: json['status'] as String?,
      season: json['season'] as String?,
      seasonYear: json['seasonYear'] as int?,
      format: json['format'] as String?,
      source: json['source'] as String?,
      genres: (json['genres'] as List<dynamic>?)?.cast<String>(),
      averageScore: json['averageScore'] != null
          ? (json['averageScore'] as num).toDouble()
          : null,
      popularity: json['popularity'] as int?,
      startDate: json['startDate'] as String?,
      endDate: json['endDate'] as String?,
      type: json['type'] as String? ?? 'ANIME',
    );
  }

  factory AnimeModel.fromAnilistJson(Map<String, dynamic> json) {
    final titleData = json['title'] as Map<String, dynamic>?;
    final coverData = json['coverImage'] as Map<String, dynamic>?;
    final startDate = json['startDate'] as Map<String, dynamic>?;
    final endDate = json['endDate'] as Map<String, dynamic>?;

    return AnimeModel(
      id: json['id'] as int,
      title: (titleData?['english'] as String?) ??
          (titleData?['romaji'] as String?) ??
          (titleData?['native'] as String?) ??
          'Unknown',
      description: json['description'] as String?,
      coverImage:
          coverData?['large'] as String? ?? coverData?['medium'] as String?,
      bannerImage: json['bannerImage'] as String?,
      episodes: json['episodes'] as int?,
      duration: json['duration'] as int?,
      status: json['status'] as String?,
      season: json['season'] as String?,
      seasonYear: json['seasonYear'] as int?,
      format: json['format'] as String?,
      source: json['source'] as String?,
      genres: (json['genres'] as List<dynamic>?)?.cast<String>(),
      averageScore: json['averageScore'] != null
          ? (json['averageScore'] as num).toDouble() / 10
          : null,
      popularity: json['popularity'] as int?,
      startDate: startDate != null
          ? '${startDate['year']}-${startDate['month']?.toString().padLeft(2, '0') ?? '01'}-${startDate['day']?.toString().padLeft(2, '0') ?? '01'}'
          : null,
      endDate: endDate != null
          ? '${endDate['year']}-${endDate['month']?.toString().padLeft(2, '0') ?? '01'}-${endDate['day']?.toString().padLeft(2, '0') ?? '01'}'
          : null,
      type: 'ANIME',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'coverImage': coverImage,
        'bannerImage': bannerImage,
        'episodes': episodes,
        'duration': duration,
        'status': status,
        'season': season,
        'seasonYear': seasonYear,
        'format': format,
        'source': source,
        'genres': genres,
        'averageScore': averageScore,
        'popularity': popularity,
        'startDate': startDate,
        'endDate': endDate,
        'type': type,
      };
}
