import '../../../../domain/entities/collection_item_entity.dart';

/// Parité Kotlin `SmartCollectionFilter` (CollectionModels.kt).
enum SmartFilter {
  all('Tout'),
  masterpiece('Chef-d\'œuvre'),
  topRated('Mieux notés'),
  watchlist('À voir'),
  watched('Visionnés'),
  unknown('À préciser'),
  custom('Personnalisés'),
  abandoned('Abandonnés'),
  favorites('Favoris'),
  rewatch('Rewatches');

  const SmartFilter(this.label);
  final String label;

  bool matches(CollectionItemEntity item) {
    switch (this) {
      case SmartFilter.all:
        return true;
      case SmartFilter.masterpiece:
        return (numericRating(item) ?? 0) >= 8.8 ||
            item.rating?.toLowerCase() == 'adoré';
      case SmartFilter.topRated:
        return (numericRating(item) ?? 0) >= 8.0;
      case SmartFilter.watchlist:
        return isToWatch(item);
      case SmartFilter.watched:
        return isWatched(item);
      case SmartFilter.unknown:
        return !item.watchStateKnown;
      case SmartFilter.custom:
        return item.hasMemoryTag || item.hasReview;
      case SmartFilter.abandoned:
        return isAbandoned(item);
      case SmartFilter.favorites:
        return item.isFavorite;
      case SmartFilter.rewatch:
        return item.isRewatched || (item.rewatchCount ?? 0) > 0;
    }
  }
}

enum CollectionSort {
  recent('Récents'),
  rating('Note'),
  title('A-Z'),
  year('Année');

  const CollectionSort(this.label);
  final String label;
}

/// Kotlin `CollectionItem.isAbandoned` : rating « détesté » ou review
/// contenant « aband ».
bool isAbandoned(CollectionItemEntity item) =>
    item.rating?.toLowerCase() == 'détesté' ||
    (item.review?.toLowerCase().contains('aband') ?? false);

/// État « À voir » explicitement renseigné et non abandonné.
bool isToWatch(CollectionItemEntity item) =>
    item.isDeclaredWatchlist && !isAbandoned(item);

/// Visionnage déclaré ; une ancienne ligne sans état reste inconnue.
bool isWatched(CollectionItemEntity item) =>
    item.isDeclaredWatched && !isAbandoned(item);

/// Kotlin `CollectionItem.userNumericRating`.
double? userNumericRating(CollectionItemEntity item) {
  switch (item.rating?.toLowerCase().trim()) {
    case 'adoré':
    case 'adore':
    case 'loved':
      return 9.2;
    case 'aimé':
    case 'aime':
    case 'liked':
      return 7.8;
    case 'bof':
    case 'neutre':
    case 'ok':
      return 5.4;
    case 'détesté':
    case 'deteste':
    case 'disliked':
      return 3.0;
    default:
      return null;
  }
}

/// Kotlin `numericRating` : la note utilisateur prime sur la note catalogue.
double? numericRating(CollectionItemEntity item) {
  final user = userNumericRating(item);
  if (user != null) return user;
  final catalog = item.content?.rating;
  return (catalog != null && catalog > 0) ? catalog : null;
}

String itemTitle(CollectionItemEntity item) =>
    item.title.isNotEmpty ? item.title : item.content?.title ?? 'Sans titre';

/// Kotlin `filterAndSortCollection` : recherche, filtre type/tag/genre,
/// filtre intelligent puis tri.
List<CollectionItemEntity> applyCollectionView(
  List<CollectionItemEntity> items, {
  String query = '',
  SmartFilter filter = SmartFilter.all,
  CollectionSort sort = CollectionSort.recent,
  String? genre,
  String? memoryTag,
}) {
  final q = query.trim().toLowerCase();
  bool contains(String? value) => value?.toLowerCase().contains(q) ?? false;

  final epoch = DateTime.fromMillisecondsSinceEpoch(0);
  return items
      .where(
        (item) =>
            filter.matches(item) &&
            (memoryTag == null ||
                item.memoryTag?.toLowerCase() == memoryTag.toLowerCase()) &&
            (genre == null ||
                (item.content?.genres.any(
                      (g) => g.toLowerCase() == genre.toLowerCase(),
                    ) ??
                    false)) &&
            (q.isEmpty ||
                contains(itemTitle(item)) ||
                contains(item.memoryTag) ||
                contains(item.review) ||
                (item.content?.genres.any(contains) ?? false)),
      )
      .toList()
    ..sort((a, b) {
      switch (sort) {
        case CollectionSort.recent:
          final ta = a.updatedAt ?? a.addedAt ?? epoch;
          final tb = b.updatedAt ?? b.addedAt ?? epoch;
          return tb.compareTo(ta);
        case CollectionSort.rating:
          return (numericRating(b) ?? 0).compareTo(numericRating(a) ?? 0);
        case CollectionSort.title:
          return itemTitle(a)
              .toLowerCase()
              .compareTo(itemTitle(b).toLowerCase());
        case CollectionSort.year:
          return (b.content?.releaseYear ?? 0)
              .compareTo(a.content?.releaseYear ?? 0);
      }
    });
}
