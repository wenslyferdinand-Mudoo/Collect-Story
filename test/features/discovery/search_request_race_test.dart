import 'dart:async';

import 'package:collect_story/core/errors/failures.dart';
import 'package:collect_story/domain/entities/content_entity.dart';
import 'package:collect_story/domain/repositories/content_repository.dart';
import 'package:collect_story/presentation/providers/discovery_provider.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repository extends Fake implements ContentRepository {
  final requests = <Completer<Either<Failure, List<ContentEntity>>>>[];
  final types = <String?>[];

  @override
  Future<Either<Failure, List<ContentEntity>>> searchContent({
    required String query,
    String? type,
    int page = 1,
  }) {
    types.add(type);
    final pending = Completer<Either<Failure, List<ContentEntity>>>();
    requests.add(pending);
    return pending.future;
  }
}

ContentEntity _content(String id) =>
    ContentEntity(id: id, title: id, type: 'movie');

void main() {
  late ProviderContainer container;
  late DiscoveryNotifier notifier;
  late _Repository repository;
  setUp(() {
    repository = _Repository();
    container = ProviderContainer(overrides: [
      discoveryProvider.overrideWith((ref) => DiscoveryNotifier(repository)),
    ],);
    notifier = container.read(discoveryProvider.notifier);
  });
  tearDown(() => container.dispose());
  test('a stale query cannot overwrite the newest search', () async {
    final stale = notifier.search('old');
    final latest = notifier.search('new', type: 'anime');
    expect(container.read(discoveryProvider).isLoading, isFalse);
    expect(container.read(discoveryProvider).isSearching, isTrue);
    repository.requests[1].complete(Right([_content('new')]));
    await latest;
    repository.requests[0].complete(Right([_content('old')]));
    await stale;
    expect(container.read(discoveryProvider).searchResults.single.id, 'new');
  });
  test('clearing a query invalidates a delayed response', () async {
    final pending = notifier.search('private');
    await notifier.search('');
    repository.requests.single.complete(Right([_content('old')]));
    await pending;
    expect(container.read(discoveryProvider).searchResults, isEmpty);
    expect(container.read(discoveryProvider).searchQuery, isEmpty);
  });
  test('failure is not a successful empty search', () async {
    final pending = notifier.search('test');
    repository.requests.single
        .complete(const Left(NetworkFailure(message: 'offline')));
    await pending;
    expect(container.read(discoveryProvider).searchError, isNotNull);
  });
}
