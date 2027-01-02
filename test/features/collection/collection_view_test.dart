import 'package:collect_story/data/models/collection_item_model.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/features/collection/presentation/models/collection_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CollectionItemEntity item(
    String id,
    String title, {
    String? rating,
    String? memoryTag,
    bool watchlist = false,
    bool favorite = false,
    int day = 1,
  }) =>
      CollectionItemEntity(
        id: id,
        userId: 'u1',
        contentId: id,
        contentType: 'movie',
        title: title,
        rating: rating,
        memoryTag: memoryTag,
        watchlist: watchlist,
        isFavorite: favorite,
        addedAt: DateTime(2026, 1, day),
      );

  final items = [
    item('1', 'Zodiac', rating: 'bof', memoryTag: 'voyage', day: 3),
    item('2', 'Alien', rating: 'adoré', favorite: true, day: 1),
    item('3', 'Heat', watchlist: true, day: 2),
  ];

  List<String> ids(List<CollectionItemEntity> list) =>
      list.map((i) => i.id).toList();

  test('search matches title or memory tag without catalog metadata', () {
    expect(ids(applyCollectionView(items, query: 'ali')), ['2']);
    expect(ids(applyCollectionView(items, query: 'VOYAGE')), ['1']);
  });

  test('smart filters select the expected items', () {
    List<String> only(SmartFilter filter) =>
        ids(applyCollectionView(items, filter: filter));

    expect(only(SmartFilter.masterpiece), ['2']);
    expect(only(SmartFilter.watchlist), ['3']);
    expect(only(SmartFilter.favorites), ['2']);
  });

  test('sorts by date added, rating and title', () {
    List<String> by(CollectionSort sort) =>
        ids(applyCollectionView(items, sort: sort));

    expect(by(CollectionSort.recent), ['1', '3', '2']);
    expect(by(CollectionSort.rating), ['2', '1', '3']);
    expect(by(CollectionSort.title), ['2', '3', '1']);
  });
  test('legacy missing watch state is not silently archived or rewritten', () {
    const raw = {
      'id': 'movie_42',
      'userId': 'qa',
      'contentId': '42',
      'contentType': 'movie',
      'title': 'Synthetic',
    };
    for (final model in [
      CollectionItemModel.fromJson(raw),
      CollectionItemModel.fromFirestore(raw, 'movie_42'),
    ]) {
      expect(isWatched(model), isFalse);
      expect(isToWatch(model), isFalse);
      expect(SmartFilter.unknown.matches(model), isTrue);
      expect(model.toCacheJson().containsKey('watchlist'), isFalse);
      expect(model.toJson().containsKey('watchlist'), isFalse);
      expect(isWatched(CollectionItemModel.fromJson(model.toCacheJson())),
          isFalse,);
    }
  });
}
