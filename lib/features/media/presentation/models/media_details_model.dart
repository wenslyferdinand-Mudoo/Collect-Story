import '../../../../domain/entities/content_entity.dart';
import '../../../../features/discovery/presentation/providers/content_details_provider.dart';

/// Unified media details model used by the production Media Details screen.
/// Wraps the backend-normalized [ContentDetails] and surfaces every field
/// needed by the UI: actions, viewing history, recommendations, insights.
class MediaDetailsModel {
  const MediaDetailsModel({
    required this.content,
    this.userScore,
    this.userEmotionalTags = const [],
    this.userImpactScore,
    this.lastViewedAt,
    this.isInCollection = false,
    this.isFavorite = false,
    this.isWatchlist = false,
    this.viewingHistoryCount = 0,
    this.supplementsLoading = false,
    this.supplementsUnavailable = false,
    this.watchProvidersVerified = false,
    this.watchRegion,
  });

  final ContentDetails content;
  final double? userScore;
  final List<String> userEmotionalTags;
  final int? userImpactScore;
  final DateTime? lastViewedAt;
  final bool isInCollection;
  final bool isFavorite;
  final bool isWatchlist;
  final int viewingHistoryCount;
  final bool supplementsLoading;
  final bool supplementsUnavailable;
  final bool watchProvidersVerified;
  final String? watchRegion;

  String get id => content.id;
  String get type => content.type;
  String get title => content.title;
  String? get posterPath => content.posterPath;
  String? get backdropPath => content.backdropPath;
  String? get overview => content.overview;
  double? get rating => content.rating;
  int? get releaseYear => content.releaseYear;
  List<String> get genres => content.genres;
  Map<String, List<WatchProvider>> get watchProviders => content.watchProviders;

  ContentEntity toContentEntity() => content.toContentEntity();

  MediaDetailsModel copyWith({
    ContentDetails? content,
    double? userScore,
    List<String>? userEmotionalTags,
    int? userImpactScore,
    DateTime? lastViewedAt,
    bool? isInCollection,
    bool? isFavorite,
    bool? isWatchlist,
    int? viewingHistoryCount,
    bool? supplementsLoading,
    bool? supplementsUnavailable,
    bool? watchProvidersVerified,
    String? watchRegion,
  }) =>
      MediaDetailsModel(
        content: content ?? this.content,
        userScore: userScore ?? this.userScore,
        userEmotionalTags: userEmotionalTags ?? this.userEmotionalTags,
        userImpactScore: userImpactScore ?? this.userImpactScore,
        lastViewedAt: lastViewedAt ?? this.lastViewedAt,
        isInCollection: isInCollection ?? this.isInCollection,
        isFavorite: isFavorite ?? this.isFavorite,
        isWatchlist: isWatchlist ?? this.isWatchlist,
        viewingHistoryCount: viewingHistoryCount ?? this.viewingHistoryCount,
        supplementsLoading: supplementsLoading ?? this.supplementsLoading,
        supplementsUnavailable: supplementsUnavailable ?? this.supplementsUnavailable,
        watchProvidersVerified: watchProvidersVerified ?? this.watchProvidersVerified,
        watchRegion: watchRegion ?? this.watchRegion,
      );
}

/// A single viewing history entry as persisted in Firestore.
class ViewingHistoryEntryModel {
  const ViewingHistoryEntryModel({
    required this.id,
    required this.contentId,
    required this.contentType,
    required this.title,
    this.posterPath,
    this.viewingDate,
    this.viewingContext,
    this.emotionalReactions = const [],
    this.personalNote,
    this.score,
    this.impactScore,
    this.createdAt,
  });

  final String id;
  final String contentId;
  final String contentType;
  final String title;
  final String? posterPath;
  final String? viewingDate;
  final String? viewingContext;
  final List<String> emotionalReactions;
  final String? personalNote;
  final int? score;
  final int? impactScore;
  final DateTime? createdAt;

  factory ViewingHistoryEntryModel.fromJson(Map<String, dynamic> json) {
    final viewedAt = json['viewedAt'];
    final createdAt = json['createdAt'];
    DateTime? parseDate(dynamic value) {
      if (value == null) return null;
      if (value is DateTime) return value;
      if (value is String) return DateTime.tryParse(value);
      return null;
    }

    return ViewingHistoryEntryModel(
      id: json['id'] as String? ?? '',
      contentId: json['contentId'] as String? ?? '',
      contentType: json['contentType'] as String? ?? '',
      title: json['title'] as String? ?? '',
      posterPath: json['posterPath'] as String?,
      viewingDate: json['viewingDate'] as String?,
      viewingContext: json['viewingContext'] as String?,
      emotionalReactions:
          (json['emotionalReactions'] as List? ?? []).cast<String>().toList(),
      personalNote: json['personalNote'] as String?,
      score: (json['score'] as num?)?.toInt(),
      impactScore: (json['impactScore'] as num?)?.toInt(),
      createdAt: parseDate(viewedAt) ?? parseDate(createdAt),
    );
  }

  Map<String, dynamic> toJson() => {
        'contentId': contentId,
        'contentType': contentType,
        'title': title,
        if (posterPath != null) 'posterPath': posterPath,
        if (viewingDate != null) 'viewingDate': viewingDate,
        if (viewingContext != null) 'viewingContext': viewingContext,
        'emotionalReactions': emotionalReactions,
        if (personalNote != null) 'personalNote': personalNote,
        if (score != null) 'score': score,
        if (impactScore != null) 'impactScore': impactScore,
      };

  ViewingHistoryEntryModel copyWith({
    String? id,
    String? contentId,
    String? contentType,
    String? title,
    String? posterPath,
    String? viewingDate,
    String? viewingContext,
    List<String>? emotionalReactions,
    String? personalNote,
    int? score,
    int? impactScore,
    DateTime? createdAt,
  }) =>
      ViewingHistoryEntryModel(
        id: id ?? this.id,
        contentId: contentId ?? this.contentId,
        contentType: contentType ?? this.contentType,
        title: title ?? this.title,
        posterPath: posterPath ?? this.posterPath,
        viewingDate: viewingDate ?? this.viewingDate,
        viewingContext: viewingContext ?? this.viewingContext,
        emotionalReactions: emotionalReactions ?? this.emotionalReactions,
        personalNote: personalNote ?? this.personalNote,
        score: score ?? this.score,
        impactScore: impactScore ?? this.impactScore,
        createdAt: createdAt ?? this.createdAt,
      );
}
