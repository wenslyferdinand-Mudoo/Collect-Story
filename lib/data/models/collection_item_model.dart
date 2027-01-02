import '../../domain/entities/collection_item_entity.dart';
import 'content_model.dart';

class CollectionItemModel extends CollectionItemEntity {
  const CollectionItemModel({
    required super.id,
    required super.userId,
    required super.contentId,
    required super.contentType,
    super.title = '',
    super.posterPath,
    super.content,
    super.watchedDate,
    super.memoryTag,
    super.rating,
    super.recommendations = const [],
    super.review,
    super.isFavorite = false,
    super.watchlist = false,
    super.watchStateKnown = true,
    super.isRewatched = false,
    super.rewatchCount = 0,
    super.rewatchPendingIndex,
    super.xpEarned = 0,
    super.addedAt,
    super.updatedAt,
    super.quizCompleted = false,
    super.quizScore,
    super.source,
  });

  /// Create from entity
  factory CollectionItemModel.fromEntity(CollectionItemEntity entity) {
    return CollectionItemModel(
      id: entity.id,
      userId: entity.userId,
      contentId: entity.contentId,
      contentType: entity.contentType,
      title:
          entity.title.isNotEmpty ? entity.title : entity.content?.title ?? '',
      posterPath: entity.posterPath ?? entity.content?.posterPath,
      content: entity.content != null
          ? ContentModel.fromEntity(entity.content!)
          : null,
      watchedDate: entity.watchedDate,
      memoryTag: entity.memoryTag,
      rating: entity.rating,
      recommendations: entity.recommendations,
      review: entity.review,
      isFavorite: entity.isFavorite,
      watchlist: entity.watchlist,
      watchStateKnown: entity.watchStateKnown,
      isRewatched: entity.isRewatched,
      rewatchCount: entity.rewatchCount,
      rewatchPendingIndex: entity.rewatchPendingIndex,
      xpEarned: entity.xpEarned,
      addedAt: entity.addedAt,
      updatedAt: entity.updatedAt,
      quizCompleted: entity.quizCompleted,
      quizScore: entity.quizScore,
      source: entity.source,
    );
  }

  factory CollectionItemModel.fromFirestore(
    Map<String, dynamic> json,
    String id,
  ) {
    return CollectionItemModel(
      id: id,
      userId: (json['userId'] as String?) ?? '',
      contentId: (json['contentId'] as String?) ?? '',
      contentType: (json['contentType'] as String?) ?? 'movie',
      title: (json['title'] as String?) ??
          (json['content'] as Map<String, dynamic>?)?['title'] as String? ??
          '',
      posterPath: (json['posterPath'] as String?) ??
          (json['posterUrl'] as String?) ??
          (json['content'] as Map<String, dynamic>?)?['posterPath'] as String?,
      content: json['content'] != null
          ? ContentModel.fromJson(json['content'] as Map<String, dynamic>)
          : null,
      watchedDate: json['watchedDate'] != null
          ? DateTime.parse(json['watchedDate'] as String)
          : null,
      memoryTag: json['memoryTag'] as String?,
      rating: json['rating'] as String?,
      recommendations:
          (json['recommendations'] as List<dynamic>?)?.cast<String>() ?? [],
      review: json['review'] as String?,
      isFavorite: (json['isFavorite'] as bool?) ?? false,
      watchlist: json['watchlist'] is bool ? json['watchlist'] as bool : false,
      watchStateKnown: json['watchlist'] is bool,
      isRewatched: (json['isRewatched'] as bool?) ?? false,
      rewatchCount: (json['rewatchCount'] as int?) ?? 0,
      rewatchPendingIndex: json['rewatchPendingIndex'] is int
          ? json['rewatchPendingIndex'] as int
          : null,
      xpEarned: (json['xpEarned'] as int?) ?? 0,
      addedAt: json['addedAt'] != null
          ? DateTime.parse(json['addedAt'] as String)
          : null,
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'] as String)
          : null,
      quizCompleted: (json['quizCompleted'] as bool?) ?? false,
      quizScore: json['quizScore'] as int?,
      source: json['source'] as String?,
    );
  }

  factory CollectionItemModel.fromJson(Map<String, dynamic> json) {
    return CollectionItemModel(
      id: (json['id'] as String?) ?? '',
      userId: (json['userId'] as String?) ?? '',
      contentId: (json['contentId'] as String?) ?? '',
      contentType: (json['contentType'] as String?) ?? 'movie',
      title: (json['title'] as String?) ??
          (json['content'] as Map<String, dynamic>?)?['title'] as String? ??
          '',
      posterPath: (json['posterPath'] as String?) ??
          (json['posterUrl'] as String?) ??
          (json['content'] as Map<String, dynamic>?)?['posterPath'] as String?,
      content: json['content'] != null
          ? ContentModel.fromJson(json['content'] as Map<String, dynamic>)
          : null,
      watchedDate: json['watchedDate'] != null
          ? DateTime.parse(json['watchedDate'] as String)
          : null,
      memoryTag: json['memoryTag'] as String?,
      rating: json['rating'] as String?,
      recommendations:
          (json['recommendations'] as List<dynamic>?)?.cast<String>() ?? [],
      review: json['review'] as String?,
      isFavorite: (json['isFavorite'] as bool?) ?? false,
      watchlist: json['watchlist'] is bool ? json['watchlist'] as bool : false,
      watchStateKnown: json['watchlist'] is bool,
      isRewatched: (json['isRewatched'] as bool?) ?? false,
      rewatchCount: (json['rewatchCount'] as int?) ?? 0,
      rewatchPendingIndex: json['rewatchPendingIndex'] is int
          ? json['rewatchPendingIndex'] as int
          : null,
      xpEarned: (json['xpEarned'] as int?) ?? 0,
      addedAt: json['addedAt'] != null
          ? DateTime.parse(json['addedAt'] as String)
          : null,
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'] as String)
          : null,
      quizCompleted: (json['quizCompleted'] as bool?) ?? false,
      quizScore: json['quizScore'] as int?,
      source: json['source'] as String?,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'userId': userId,
      'contentId': contentId,
      'contentType': contentType,
      'title': title.isNotEmpty ? title : content?.title ?? '',
      'posterPath': posterPath ?? content?.posterPath,
      'content':
          content is ContentModel ? (content as ContentModel).toJson() : null,
      'watchedDate': watchedDate?.toIso8601String(),
      'memoryTag': memoryTag,
      'rating': rating,
      'recommendations': recommendations,
      'review': review,
      'isFavorite': isFavorite,
      if (watchStateKnown) 'watchlist': watchlist,
      'isRewatched': isRewatched,
      'rewatchCount': rewatchCount,
      'addedAt': addedAt?.toIso8601String(),
      'updatedAt':
          updatedAt?.toIso8601String() ?? DateTime.now().toIso8601String(),
    };
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'contentId': contentId,
      'contentType': contentType,
      'title': title.isNotEmpty ? title : content?.title ?? '',
      'posterPath': posterPath ?? content?.posterPath,
      'content':
          content is ContentModel ? (content as ContentModel).toJson() : null,
      'watchedDate': watchedDate?.toIso8601String(),
      'memoryTag': memoryTag,
      'rating': rating,
      'recommendations': recommendations,
      'review': review,
      'isFavorite': isFavorite,
      if (watchStateKnown) 'watchlist': watchlist,
      'isRewatched': isRewatched,
      'rewatchCount': rewatchCount,
      'addedAt': addedAt?.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
    };
  }

  /// Local snapshot of server-confirmed values only. Keep read-only fields
  /// out of request serialization but preserve them across offline restarts.
  Map<String, dynamic> toCacheJson() => {
        ...toJson(),
        if (rewatchPendingIndex != null)
          'rewatchPendingIndex': rewatchPendingIndex,
        'xpEarned': xpEarned,
        'quizCompleted': quizCompleted,
        'quizScore': quizScore,
        'source': source,
      };

  CollectionItemModel copyWithModel({
    String? id,
    String? userId,
    String? contentId,
    String? contentType,
    String? title,
    String? posterPath,
    ContentModel? content,
    DateTime? watchedDate,
    String? memoryTag,
    String? rating,
    List<String>? recommendations,
    String? review,
    bool? isFavorite,
    bool? watchlist,
    bool? watchStateKnown,
    bool? isRewatched,
    int? rewatchCount,
    int? rewatchPendingIndex,
    int? xpEarned,
    DateTime? addedAt,
    DateTime? updatedAt,
    bool? quizCompleted,
    int? quizScore,
    String? source,
  }) {
    return CollectionItemModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      contentId: contentId ?? this.contentId,
      contentType: contentType ?? this.contentType,
      title: title ?? this.title,
      posterPath: posterPath ?? this.posterPath,
      content: content ?? this.content as ContentModel?,
      watchedDate: watchedDate ?? this.watchedDate,
      memoryTag: memoryTag ?? this.memoryTag,
      rating: rating ?? this.rating,
      recommendations: recommendations ?? this.recommendations,
      review: review ?? this.review,
      isFavorite: isFavorite ?? this.isFavorite,
      watchlist: watchlist ?? this.watchlist,
      watchStateKnown:
          watchStateKnown ?? (watchlist != null ? true : this.watchStateKnown),
      isRewatched: isRewatched ?? this.isRewatched,
      rewatchCount: rewatchCount ?? this.rewatchCount,
      rewatchPendingIndex: rewatchPendingIndex ?? this.rewatchPendingIndex,
      xpEarned: xpEarned ?? this.xpEarned,
      addedAt: addedAt ?? this.addedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      quizCompleted: quizCompleted ?? this.quizCompleted,
      quizScore: quizScore ?? this.quizScore,
      source: source ?? this.source,
    );
  }
}
