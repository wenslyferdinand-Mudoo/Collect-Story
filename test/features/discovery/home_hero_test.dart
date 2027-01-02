import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/domain/entities/content_entity.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/domain/repositories/content_repository.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:collect_story/features/discovery/presentation/screens/home_screen.dart';
import 'package:collect_story/features/gamification/presentation/providers/quiz_catalog_provider.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:collect_story/presentation/providers/discovery_provider.dart';
import 'package:collect_story/presentation/providers/gamification_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeApi extends Fake implements BackendApiService {
  @override
  Future<Response<Map<String,dynamic>>> getAvailableQuizzes({int limit = 50, String? cursor}) async =>
      Response(requestOptions: RequestOptions(path:'/quiz/available'),statusCode:200,data:{'userId':'synthetic','quizzes':[], 'has_more':false, 'next_cursor': null});
  @override
  Future<Response<Map<String,dynamic>>> getQuizHistory({int limit = 50, String? cursor}) async =>
      Response(requestOptions: RequestOptions(path:'/quiz/history'),statusCode:200,data:{'userId':'synthetic','attempts':[], 'has_more':false, 'next_cursor':null});
}

class _FakeContent extends Fake implements ContentRepository {}

class _FakeAuthRepo extends Fake implements AuthRepositoryImpl {
  @override
  Stream<UserEntity?> get authStateChanges => const Stream.empty();
}

class _Auth extends AuthNotifier {
  _Auth() : super(_FakeAuthRepo()) {
    state = AuthState.authenticated(UserEntity(
      id: 'synthetic',
      email: 'example@example.invalid',
      createdAt: DateTime.utc(2027),
      displayName: 'Test',
    ),);
  }
}

class _Discovery extends DiscoveryNotifier {
  _Discovery(List<ContentEntity> items) : super(_FakeContent()) {
    state = DiscoveryState(trending: items, popular: items, topRated: items);
  }
  @override
  Future<void> loadHomeData() async {}
}

class _Collection extends CollectionNotifier {
  _Collection(List<CollectionItemEntity> items)
      : super(_FakeApi(), ownerId: 'qa-user', cacheEnabled: false) {
    state = CollectionState(items: items);
  }
  int added = 0;
  CollectionItemEntity? lastAdded;
  Completer<void>? pending;
  @override
  Future<void> initialize() async {}
  @override
  Future<void> addToCollection(CollectionItemEntity item) async {
    added++;
    lastAdded = item;
    await pending?.future;
    state = state.copyWith(items: [...state.items, item]);
  }
}

const series = ContentEntity(
  id: '42',
  title: 'Une histoire cinématographique',
  type: 'series',
  rating: 8.7,
  releaseYear: 2027,
);

CollectionItemEntity item(String type) => CollectionItemEntity(
      id: '${type}_42',
      userId: 'synthetic',
      contentId: '42',
      contentType: type,
      title: 'Test',
      watchlist: true,
      addedAt: DateTime.utc(2027),
    );

Future<_Collection> pumpHome(
  WidgetTester tester, {
  required double width,
  double scale = 1,
  required List<CollectionItemEntity> items,
  bool light = false,
  bool reducedMotion = false,
  String? previewFont,
  List<ContentEntity>? catalogue,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 900);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final collection = _Collection(items);
  var theme = light ? AppTheme.lightTheme : AppTheme.darkTheme;
  if (previewFont != null) {
    theme = theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamily: previewFont),
        primaryTextTheme:
            theme.primaryTextTheme.apply(fontFamily: previewFont),);
  }
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authProvider.overrideWith((ref) => _Auth()),
      quizApiProvider('synthetic').overrideWithValue(_FakeApi()),
      discoveryProvider.overrideWith((ref) => _Discovery(catalogue ?? [series])),
      collectionProvider.overrideWith((ref) => collection),
      gamificationProvider
          .overrideWith((ref) => GamificationNotifier(_FakeApi())),
    ],
    child: MaterialApp(
      theme: theme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: const RepaintBoundary(
          key: ValueKey('home-preview'), child: HomeScreen(),),
    ),
  ),);
  await tester.pump();
  return collection;
}

void main() {
  testWidgets('catalog identity includes type, not just a reused numeric ID',
      (tester) async {
    await pumpHome(tester, width: 390, items: [item('movie')]);
    expect(find.text('Dans ma liste'), findsNothing);
    expect(find.text('Ma liste'), findsOneWidget);
  });

  testWidgets('cinematic hero fits compact width and enlarged text',
      (tester) async {
    await pumpHome(tester, width: 320, scale: 1.5, items: [item('tv')]);
    expect(tester.takeException(), isNull);
    expect(find.text('Dans ma liste'), findsOneWidget);
  });

  testWidgets('one tap chain adds canonical series once despite double touch',
      (tester) async {
    final collection = await pumpHome(tester, width: 390, items: []);
    collection.pending = Completer<void>();
    await tester.tap(find.text('Ma liste'));
    await tester.pump();
    final add = find.text('Ma liste');
    if (add.evaluate().isNotEmpty) await tester.tap(add);
    await tester.pump();
    expect(collection.added, 1);
    expect(collection.lastAdded?.contentType, 'tv');
    collection.pending!.complete();
    await tester.pump();
  });

  testWidgets(
      'hero actions have accessible 48dp targets in light mode at text scale 2',
      (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await pumpHome(tester,
          width: 320,
          scale: 2,
          items: [item('tv')],
          light: true,
          reducedMotion: true,);
      expect(tester.takeException(), isNull);
      final primary = find.widgetWithText(FilledButton, 'Découvrir');
      final secondary = find.widgetWithText(OutlinedButton, 'Dans ma liste');
      expect(tester.getSize(primary).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(secondary).height, greaterThanOrEqualTo(48));
      expect(tester.widget<OutlinedButton>(secondary).onPressed, isNull);
      final primarySemantics = tester.getSemantics(primary).getSemanticsData();
      expect(primarySemantics.label, contains('Découvrir'));
      expect(primarySemantics.hasAction(ui.SemanticsAction.tap), isTrue);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
      'all home rails remain scrollable at compact width and text scale 2',
      (tester) async {
    await pumpHome(tester,
        width: 320, scale: 2, items: [item('tv')], reducedMotion: true,);
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Les mieux notés'), 250,
        scrollable: scrollable,);
    await tester.pumpAndSettle();
    expect(find.text('Les mieux notés'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'partial catalogue does not claim complete ranking, compact accessible',
      (tester) async {
    await pumpHome(tester,
        width: 320,
        scale: 2,
        items: [],
        reducedMotion: true,
        catalogue: [series.copyWith(isCatalogPartial: true)],);
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Tendances disponibles'), 220,
        scrollable: scrollable,);
    await tester.pumpAndSettle();
    expect(find.text('Top tendances'), findsNothing);
    expect(find.text('Tendances disponibles'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  const capturePath = String.fromEnvironment('COLLECT_HERO_CAPTURE_PATH');
  const previewFontDir = String.fromEnvironment('COLLECT_PREVIEW_FONT_DIR');
  const previewIconFont = String.fromEnvironment('COLLECT_PREVIEW_ICON_FONT');
  if (capturePath.isNotEmpty) {
    testWidgets('capture actual synthetic home preview', (tester) async {
      // The default Flutter test Ahem font renders boxes, not actual glyphs.
      // Capture-only fonts supplied from the local environment, never bundled.
      await tester.runAsync(() async {
        final regular = FontLoader('CollectPreviewRoboto');
        for (final weight in ['400Regular', '700Bold']) {
          final bytes =
              File('$previewFontDir/Roboto_$weight.ttf').readAsBytesSync();
          regular.addFont(Future.value(ByteData.sublistView(bytes)));
        }
        await regular.load();
        final icons = FontLoader('MaterialIcons');
        icons.addFont(Future.value(
            ByteData.sublistView(File(previewIconFont).readAsBytesSync()),),);
        await icons.load();
      });
      await pumpHome(tester,
          width: 390,
          items: [item('movie')],
          reducedMotion: true,
          previewFont: 'CollectPreviewRoboto',);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('home-preview')),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(capturePath).writeAsBytes(png!.buffer.asUint8List());
        image.dispose();
      });
    });
  }

  testWidgets('fallback catalog is labelled and is not falsely ranked', (tester) async {
    await pumpHome(tester,
      width: 390,
      items: [],
      catalogue: [series.copyWith(isCatalogFallback: true)],
    );
    expect(find.text('Top tendances'), findsNothing);
    expect(find.text('Catalogue temporaire : certains classements ne sont pas actualisés.'), findsOneWidget);
  });
}
