import 'package:equatable/equatable.dart';

import 'content_entity.dart';

class CollectionItemEntity extends Equatable { // tmdb, anilist, manual

  const CollectionItemEntity({
    required this.id,
    required this.userId,
    required this.contentId,
    required this.contentType,
    this.title = '',
    this.posterPath,
    this.content,
    this.watchedDate,
    this.memoryTag,
    this.rating,
    this.recommendations = const [],
    this.review,
    this.isFavorite = false,
    this.watchlist = false,
    this.isRewatched = false,
    this.rewatchCount = 0,
    this.xpEarned = 0,
    this.addedAt,
    this.updatedAt,
    this.quizCompleted = false,
    this.quizScore,
    this.source,
  });
  final String id;
  final String userId;
  final String contentId;
  final String contentType;
  final String title;
  final String? posterPath;
  final ContentEntity? content;

  // User data
  final DateTime? watchedDate;
  final String? memoryTag; // enfance, adolescence, adulte, etc.
  final String? rating; // aimé, adoré, détesté
  final List<String> recommendations; // à conseiller, pour amis, etc.
  final String? review;
  final bool isFavorite;
  final bool watchlist;
  final bool isRewatched;
  final int? rewatchCount;
  
  // Gamification data
  final int xpEarned;
  final DateTime? addedAt;
  final DateTime? updatedAt;
  
  // Quiz data
  final bool quizCompleted;
  final int? quizScore;
  
  // Metadata
  final String? source;

  @override
  List<Object?> get props => [
        id,
        userId,
        contentId,
        contentType,
      ];

  CollectionItemEntity copyWith({
    String? id,
    String? userId,
    String? contentId,
    String? contentType,
    String? title,
    String? posterPath,
    ContentEntity? content,
    DateTime? watchedDate,
    String? memoryTag,
    String? rating,
    List<String>? recommendations,
    String? review,
    bool? isFavorite,
    bool? watchlist,
    bool? isRewatched,
    int? rewatchCount,
    int? xpEarned,
    DateTime? addedAt,
    DateTime? updatedAt,
    bool? quizCompleted,
    int? quizScore,
    String? source,
  }) {
    return CollectionItemEntity(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      contentId: contentId ?? this.contentId,
      contentType: contentType ?? this.contentType,
      title: title ?? this.title,
      posterPath: posterPath ?? this.posterPath,
      content: content ?? this.content,
      watchedDate: watchedDate ?? this.watchedDate,
      memoryTag: memoryTag ?? this.memoryTag,
      rating: rating ?? this.rating,
      recommendations: recommendations ?? this.recommendations,
      review: review ?? this.review,
      isFavorite: isFavorite ?? this.isFavorite,
      watchlist: watchlist ?? this.watchlist,
      isRewatched: isRewatched ?? this.isRewatched,
      rewatchCount: rewatchCount ?? this.rewatchCount,
      xpEarned: xpEarned ?? this.xpEarned,
      addedAt: addedAt ?? this.addedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      quizCompleted: quizCompleted ?? this.quizCompleted,
      quizScore: quizScore ?? this.quizScore,
      source: source ?? this.source,
    );
  }

  // Helper getters
  bool get hasMemoryTag => memoryTag != null && memoryTag!.isNotEmpty;
  bool get hasRating => rating != null && rating!.isNotEmpty;
  bool get hasReview => review != null && review!.isNotEmpty;
  bool get isRecommended => recommendations.isNotEmpty;
  
  // Calculate XP for this item
  int get calculatedXp {
    var base = 0;
    switch (contentType) {
      case 'movie':
        base = 10;
        break;
      case 'anime':
      case 'manga':
        base = 12;
        break;
      case 'series':
        base = 10;
        break;
      case 'comic':
        base = 8;
        break;
      default:
        base = 10;
    }
    
    if (hasReview) base += 8;
    if (hasMemoryTag) base += 7;
    if (quizCompleted && (quizScore ?? 0) > 50) base += 5;
    
    return base;
  }
}
