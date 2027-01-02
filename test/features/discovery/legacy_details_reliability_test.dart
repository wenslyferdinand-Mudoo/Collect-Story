import 'dart:async';

import 'package:collect_story/core/errors/failures.dart';
import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/domain/entities/content_entity.dart';
import 'package:collect_story/domain/repositories/content_repository.dart';
import 'package:collect_story/features/discovery/presentation/providers/content_details_provider.dart';
import 'package:collect_story/features/discovery/presentation/screens/details_screen.dart';
import 'package:collect_story/presentation/providers/discovery_provider.dart';
import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _media = ContentEntity(id: '42', type: 'movie', title: 'Synthetic title');

class _Repo extends Fake implements ContentRepository {
  @override
  Future<Either<Failure, ContentEntity>> getContentDetails(
          {required String id, required String type,}) async =>
      Right(_media.copyWith(id: id, type: type));
  @override
  Future<Either<Failure, List<ContentEntity>>> getSimilar(
          {required String id, required String type,}) async =>
      const Right([]);
}

Response<Map<String, dynamic>> _response(Map<String, dynamic> data) => Response(
    requestOptions: RequestOptions(path: '/catalog'),
    statusCode: 200,
    data: data,);

class _Api extends Fake implements BackendApiService {
  bool failCredits = false;
  bool failVideos = false;
  List<Map<String, dynamic>> results = [];
  Completer<Response<Map<String, dynamic>>>? pending;
  final videoCalls = <String>[];
  @override
  Future<Response<Map<String, dynamic>>> getContentCredits(
      String id, String type,) async {
    if (failCredits) throw StateError('synthetic unavailable');
    return _response({'cast': []});
  }

  @override
  Future<Response<Map<String, dynamic>>> getYouTubeByCategory(
      String title, String category,
      {String language = 'fr', int maxResults = 5,}) async {
    videoCalls.add(category);
    if (failVideos) throw StateError('synthetic unavailable');
    final waiting = pending;
    if (waiting != null) return waiting.future;
    return _response({'results': results});
  }
}

void main() {
  test('optional credits failure does not discard confirmed title', () async {
    final api = _Api()..failCredits = true;
    final notifier = ContentDetailsNotifier(_Repo(), api);
    addTearDown(notifier.dispose);
    await notifier.loadDetails('42', 'movie');
    expect(notifier.state.details?.title, 'Synthetic title');
    expect(notifier.state.error, isNull);
  });
  test(
      'video category is on demand, deduplicated, and ignores stale title results',
      () async {
    final api = _Api();
    final notifier = ContentDetailsNotifier(_Repo(), api);
    addTearDown(notifier.dispose);
    await notifier.loadDetails('42', 'movie');
    api.pending = Completer<Response<Map<String, dynamic>>>();
    final first = notifier.loadVideoCategory('trailer');
    await notifier.loadVideoCategory('trailer');
    expect(api.videoCalls, ['trailer']);
    await notifier.loadDetails('43', 'movie');
    api.pending!.complete(_response({
      'results': [
        {'videoId': 'QaVideo1234', 'title': 'Old'},
      ],
    }),);
    await first;
    expect(notifier.state.details?.id, '43');
    expect(notifier.state.videoCategories, isEmpty);
    api.pending = null;
    api.failVideos = true;
    await notifier.loadVideoCategory('fan');
    expect(notifier.state.videoCategories['fan']?.hasError, isTrue);
    api.failVideos = false;
    await notifier.loadVideoCategory('fan');
    expect(notifier.state.videoCategories['fan']?.valueOrNull, isEmpty);
    await notifier.loadVideoCategory('fan');
    expect(api.videoCalls, ['trailer', 'fan', 'fan']);
  });
  testWidgets(
      'video section waits for user selection and keeps other tabs available',
      (tester) async {
    final api = _Api();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contentRepositoryProvider.overrideWithValue(_Repo()),
          backendApiServiceProvider.overrideWithValue(api),
        ],
        child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const DetailsScreen(contentId: '42', contentType: 'movie'),),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.videoCalls, isEmpty);
    expect(find.text('Interviews'), findsOneWidget);
    final cta = find.text('Charger les vidéos');
    await tester.ensureVisible(cta);
    await tester.tap(cta);
    await tester.pumpAndSettle();
    expect(api.videoCalls, ['trailer']);
    expect(find.text('Aucune vidéo disponible'), findsOneWidget);
    await tester.ensureVisible(find.text('Interviews'));
    await tester.tap(find.text('Interviews'));
    await tester.pumpAndSettle();
    expect(api.videoCalls, ['trailer', 'interview']);
    await tester.pumpWidget(const SizedBox());
  });
  test('video identity and thumbnail host are constrained', () async {
    final api = _Api();
    final notifier = ContentDetailsNotifier(_Repo(), api);
    addTearDown(notifier.dispose);
    await notifier.loadDetails('42', 'movie');
    api.results = [
      {'videoId': 'invalid/path', 'title': 'Invalid'},
    ];
    await notifier.loadVideoCategory('trailer');
    expect(notifier.state.videoCategories['trailer']?.hasError, isTrue);
    api.results = [
      {
        'videoId': 'QaVideo1234',
        'title': 'Valid',
        'thumbnails': {
          'high': 'https://untrusted.invalid/vi/QaVideo1234/hq.jpg',
        },
      }
    ];
    await notifier.loadVideoCategory('trailer');
    final video =
        notifier.state.videoCategories['trailer']!.valueOrNull!.single;
    expect(video.thumbnailUrl,
        'https://img.youtube.com/vi/QaVideo1234/hqdefault.jpg',);
    expect(video.youtubeUrl, 'https://www.youtube.com/watch?v=QaVideo1234');
  });
  test('legacy details do not spend four video searches automatically',
      () async {
    final api = _Api();
    final notifier = ContentDetailsNotifier(_Repo(), api);
    addTearDown(notifier.dispose);
    await notifier.loadDetails('42', 'movie');
    expect(api.videoCalls, isEmpty);
  });
}
