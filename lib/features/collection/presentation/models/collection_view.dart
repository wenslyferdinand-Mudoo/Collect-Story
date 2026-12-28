import '../../../../domain/entities/collection_item_entity.dart';

enum SmartFilter {
  all('Tout'),
  masterpiece('Chef-d\'œuvre'),
  topRated('Mieux notés'),
  watchlist('À regarder'),
  favorites('Favoris'),
  rewatch('À revoir');

  const SmartFilter(this.label);
  final String label;

  bool matches(CollectionItemEntity item) {
    switch (this) {
      case SmartFilter.all:
        return true;
      case SmartFilter.masterpiece:
        return (numericRating(item) ?? 0) >= 8.8 || item.rating == 'adoré';
      case SmartFilter.topRated:
        return (numericRating(item) ?? 0) >= 8.0;
      case SmartFilter.watchlist:
        return item.watchlist;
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
  title('A-Z');

  const CollectionSort(this.label);
  final String label;
}

/// Catalog rating when known, otherwise a score derived from the user's mood.
double? numericRating(CollectionItemEntity item) {
  final catalog = item.content?.rating;
  if (catalog != null && catalog > 0) return catalog;
  switch (item.rating) {
    case 'adoré':
      return 9.2;
    case 'aimé':
      return 7.8;
    case 'bof':
      return 5.4;
    case 'détesté':
      return 3.0;
    default:
      return null;
  }
}

String itemTitle(CollectionItemEntity item) =>
    item.title.isNotEmpty ? item.title : item.content?.title ?? 'Sans titre';

/// Applies the inline search, smart selection and sort order to [items].
List<CollectionItemEntity> applyCollectionView(
  List<CollectionItemEntity> items, {
  String query = '',
  SmartFilter filter = SmartFilter.all,
  CollectionSort sort = CollectionSort.recent,
}) {
  final q = query.trim().toLowerCase();
  bool contains(String? value) => value?.toLowerCase().contains(q) ?? false;

  final epoch = DateTime.fromMillisecondsSinceEpoch(0);
  return items
      .where(
        (item) =>
            filter.matches(item) &&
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
          return (b.addedAt ?? epoch).compareTo(a.addedAt ?? epoch);
        case CollectionSort.rating:
          return (numericRating(b) ?? 0).compareTo(numericRating(a) ?? 0);
        case CollectionSort.title:
          return itemTitle(a)
              .toLowerCase()
              .compareTo(itemTitle(b).toLowerCase());
      }
    });
}
