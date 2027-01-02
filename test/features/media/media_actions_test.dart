import 'dart:async';

import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/models/collection_item_model.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:collect_story/features/media/presentation/models/media_details_model.dart';
import 'package:collect_story/features/media/presentation/providers/media_actions_provider.dart';
import 'package:collect_story/features/media/presentation/providers/viewing_history_provider.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends Fake implements BackendApiService {}

class _Repo extends Fake implements AuthRepositoryImpl {
  @override
  Stream<UserEntity?> get authStateChanges => const Stream.empty();
}

class _Auth extends AuthNotifier {
  _Auth() : super(_Repo()) {
    select('a');
  }
  void select(String uid) {
    state = AuthState.authenticated(
      UserEntity(
        id: uid,
        email: 'synthetic@example.invalid',
        createdAt: DateTime.utc(2027),
      ),
    );
  }
}

class _Collection extends CollectionNotifier {
  _Collection() : super(_Api(), ownerId: 'a', cacheEnabled: false);
  CollectionItemEntity? added;
  CollectionItemEntity get current => state.items.single;
  int transitions = 0;
  bool fail = false;
  Completer<void>? pending;
  @override
  Future<void> markWatched(String id, DateTime? watchedAt) async {
    if (fail) throw StateError('offline');
    transitions++;
    await pending?.future;
    state = state.copyWith(
      items: [
        state.items.single.copyWith(watchlist: false, watchedDate: watchedAt),
      ],
    );
  }

  @override
  Future<void> initialize() async {}
  @override
  Future<void> addToCollection(CollectionItemEntity item) async {
    added = item;
    state = state.copyWith(items: [item.copyWith(id: 'movie_42')]);
  }

  @override
  Future<void> markForLater(String id) async {
    transitions++;
    state = state.copyWith(
      items: [
        state.items.single.copyWith(watchlist: true),
      ],
    );
  }

  void emit(List<CollectionItemEntity> items) {
    state = state.copyWith(items: items);
  }
}

class _History extends ViewingHistoryNotifier {
  _History() : super(_Api(), '42', 'movie', ownerId: 'a');
  @override
  Future<void> load() async {}
  int writes = 0;
  bool fail = false;
  @override
  Future<void> addEntry(ViewingHistoryEntryModel entry) async {
    if (fail) throw StateError('offline');
    writes++;
  }
}

const entry = ViewingHistoryEntryModel(
  id: '',
  contentId: '42',
  contentType: 'movie',
  title: 'Example',
  viewingDate: '2026-12-31',
);
const wishlist = CollectionItemEntity(
  id: 'movie_42',
  userId: 'a',
  contentId: '42',
  contentType: 'movie',
  watchlist: true,
);

void main() {
  late ProviderContainer container;
  late _Collection collection;
  late _Auth auth;
  late _History history;
  final provider = mediaActionsProvider('42:movie');
  setUp(() {
    collection = _Collection();
    auth = _Auth();
    history = _History();
    container = ProviderContainer(
      overrides: [
        collectionProvider.overrideWith((ref) => collection),
        authProvider.overrideWith((ref) => auth),
        viewingHistoryProvider('42:movie').overrideWith((ref) => history),
      ],
    );
  });
  tearDown(() => container.dispose());

  test(
      'unknown watch state is not watched and explicit confirmation uses server transition',
      () async {
    collection.emit([
      CollectionItemModel.fromJson({
        'id': 'movie_42',
        'contentId': '42',
        'contentType': 'movie',
        'userId': 'a',
      }),
    ]);
    expect(container.read(provider).isWatched, isFalse);
    await container.read(provider.notifier).markAsWatched(entry);
    expect(collection.transitions, 1);
    expect(history.writes, 1);
    expect(container.read(provider).isWatched, isTrue);
  });

  test('favorite does not claim a viewing or reward', () async {
    await container.read(provider.notifier).toggleFavorite(title: 'Example');
    expect(collection.added?.watchlist, isTrue);
    expect(collection.added?.watchedDate, isNull);
    expect(collection.added?.isFavorite, isTrue);
  });
  test('Ma liste creates an unwatched item', () async {
    await container.read(provider.notifier).addToCollection(title: 'Example');
    expect(collection.added?.watchlist, isTrue);
  });
  test('collection changes and account switch cannot leave stale media flags',
      () async {
    expect(container.read(provider).isInCollection, isFalse);
    collection.emit([
      const CollectionItemEntity(
        id: 'movie_42',
        userId: 'a',
        contentId: '42',
        contentType: 'movie',
        watchlist: true,
      ),
    ]);
    expect(container.read(provider).isInCollection, isTrue);
    auth.select('b');
    expect(container.read(provider).isInCollection, isFalse);
  });
  test('an active watchlist chip never marks a title watched', () async {
    collection.emit([wishlist]);
    final notifier = container.read(provider.notifier);
    await notifier.addToWatchlist(title: 'Example');
    await notifier.addToCollection(title: 'Example');
    expect(collection.transitions, 0);
    expect(container.read(provider).isWatchlist, isTrue);
    expect(container.read(provider).isWatched, isFalse);
  });
  test('explicit viewing transitions the existing wishlist with the saved date',
      () async {
    collection.emit([wishlist]);
    await container.read(provider.notifier).markAsWatched(entry);
    expect(collection.transitions, 1);
    expect(collection.current.watchedDate, DateTime(2026, 12, 31));
    expect(history.writes, 1);
    expect(container.read(provider).isWatched, isTrue);
  });
  test('failed server transition does not write history', () async {
    collection.emit([wishlist]);
    collection.fail = true;
    await expectLater(
      container.read(provider.notifier).markAsWatched(entry),
      throwsStateError,
    );
    expect(history.writes, 0);
    expect(container.read(provider).isWatchlist, isTrue);
  });
  test('retry after partial failure does not repeat collection transition',
      () async {
    collection.emit([wishlist]);
    final notifier = container.read(provider.notifier);
    history.fail = true;
    await expectLater(notifier.markAsWatched(entry), throwsStateError);
    expect(container.read(provider).isWatched, isTrue);
    history.fail = false;
    await notifier.markAsWatched(entry);
    expect(collection.transitions, 1);
    expect(history.writes, 1);
  });
  test('switch account during viewing never writes history to the new account',
      () async {
    collection.emit([wishlist]);
    collection.pending = Completer<void>();
    final notifier = container.read(provider.notifier);
    final pending = notifier.markAsWatched(entry);
    final result = expectLater(pending, throwsStateError);
    auth.select('b');
    expect(container.read(provider).isInCollection, isFalse);
    collection.pending!.complete();
    await result;
    expect(history.writes, 0);
    expect(container.read(provider).isInCollection, isFalse);
  });

  test('unknown viewing period does not invent an exact date', () async {
    await container
        .read(provider.notifier)
        .markAsWatched(entry.copyWith(viewingDate: 'childhood'));
    expect(collection.added?.watchlist, isFalse);
    expect(collection.added?.watchedDate, isNull);
    expect(history.writes, 1);
  });
}
