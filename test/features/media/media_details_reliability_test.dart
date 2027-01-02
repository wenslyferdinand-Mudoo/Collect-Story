import 'dart:async';

import 'package:collect_story/core/errors/failures.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/domain/entities/content_entity.dart';
import 'package:collect_story/domain/repositories/content_repository.dart';
import 'package:collect_story/features/media/presentation/providers/media_details_provider.dart';
import 'package:collect_story/presentation/providers/discovery_provider.dart';
import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const media = ContentEntity(id: '42', type: 'movie', title: 'Example');

class _Repo extends Fake implements ContentRepository {
  final reads = <Completer<Either<Failure, ContentEntity>>>[];
  @override
  Future<Either<Failure, ContentEntity>> getContentDetails(
      {required String id, required String type,}) {
    final c = Completer<Either<Failure, ContentEntity>>();
    reads.add(c);
    return c.future;
  }

  @override
  Future<Either<Failure, List<ContentEntity>>> getRecommendations(
          {required String id, required String type,}) async =>
      const Right([]);
}

Response<Map<String, dynamic>> _response([Map<String, dynamic>? data]) =>
    Response(
      requestOptions: RequestOptions(path: '/catalog'),
      statusCode: 200,
      data: data ?? {},
    );

class _Api extends Fake implements BackendApiService {
  bool failVideos = false;
  Completer<Response<Map<String, dynamic>>>? pendingVideo;
  Map<String, dynamic> providers = {};
  @override
  Future<Response<Map<String, dynamic>>> getContentVideos(
      String contentId, String contentType,) async {
    if (failVideos) throw StateError('offline');
    if (pendingVideo != null) return pendingVideo!.future;
    return _response({'results': []});
  }

  @override
  Future<Response<Map<String, dynamic>>> getContentCredits(
          String contentId, String contentType,) async =>
      _response({'cast': []});
  @override
  Future<Response<Map<String, dynamic>>> getWatchProviders(
          String contentId, String contentType,) async =>
      _response({'results': providers});
}

void main() {
  late _Repo repo;
  late _Api api;
  late ProviderContainer container;
  final provider = mediaDetailsProvider('42:movie');
  setUp(() {
    repo = _Repo();
    api = _Api();
    container = ProviderContainer(overrides: [
      contentRepositoryProvider.overrideWithValue(repo),
      backendApiServiceProvider.overrideWithValue(api),
    ],);
  });
  tearDown(() => container.dispose());

  test('optional endpoint outage does not hide a confirmed title', () async {
    api.failVideos = true;
    final listener = container.listen(provider, (_, __) {});
    addTearDown(listener.close);
    final notifier = container.read(provider.notifier);
    final load = notifier.load();
    repo.reads[0].complete(const Right(media));
    repo.reads[1].complete(const Right(media));
    await load;
    expect(container.read(provider).valueOrNull?.title, 'Example');
  });

  test('no provider from a different region is advertised', () async {
    api.providers = {
      'US': {
        'link': 'https://www.themoviedb.org/movie/42/watch',
        'flatrate': [
          {'provider_id': 1, 'provider_name': 'US only'},
        ],
      },
    };
    final listener = container.listen(provider, (_, __) {});
    addTearDown(listener.close);
    final notifier = container.read(provider.notifier);
    final load = notifier.load();
    repo.reads[0].complete(const Right(media));
    repo.reads[1].complete(const Right(media));
    await load;
    expect(container.read(provider).valueOrNull?.watchProviders, isEmpty);
    expect(container.read(provider).valueOrNull?.content.watchProviderLink,
        isNull,);
  });

  test('older title refresh cannot overwrite newer confirmed result', () async {
    final listener = container.listen(provider, (_, __) {});
    addTearDown(listener.close);
    final notifier = container.read(provider.notifier);
    final fresh = notifier.load();
    repo.reads[1].complete(Right(media.copyWith(title: 'New')));
    await fresh;
    repo.reads[0].complete(Right(media.copyWith(title: 'Stale')));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(provider).valueOrNull?.title, 'New');
  });

  test('base title becomes available before slow optional video request',
      () async {
    api.pendingVideo = Completer();
    final listener = container.listen(provider, (_, __) {});
    addTearDown(listener.close);
    repo.reads[0].complete(const Right(media));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(provider).valueOrNull?.title, 'Example');
    expect(container.read(provider).valueOrNull?.supplementsLoading, isTrue);
    api.pendingVideo!.complete(_response({'results': []}));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(provider).valueOrNull?.supplementsLoading, isFalse);
  });

  test(
      'untrusted provider links are omitted and wrong title identity is rejected',
      () async {
    api.providers = {
      'FR': {
        'link': 'https://www.themoviedb.org.evil.invalid/watch',
        'flatrate': [
          {'provider_id': 1, 'provider_name': 'Synthetic'},
        ],
      },
    };
    final listener = container.listen(provider, (_, __) {});
    addTearDown(listener.close);
    repo.reads[0].complete(const Right(media));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(provider).valueOrNull?.content.watchProviderLink,
        isNull,);
    expect(
        container.read(provider).valueOrNull?.watchProvidersVerified, isTrue,);
    final notifier = container.read(provider.notifier);
    final load = notifier.load();
    repo.reads[1].complete(Right(media.copyWith(id: 'other')));
    await load;
    expect(container.read(provider).hasError, isTrue);
    expect(container.read(provider).valueOrNull, isNull);
  });
}
