import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/domain/entities/content_entity.dart';
import 'package:collect_story/features/collection/presentation/screens/collection_screen.dart';
import 'package:collect_story/features/collection/presentation/widgets/collection_item_tiles.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends Fake implements BackendApiService {}

class _Collection extends CollectionNotifier {
  _Collection({
    required bool includeRuntime,
    bool stale = false,
    bool complete = true,
    bool empty = false,
  }) : super(_Api(), ownerId: 'qa', cacheEnabled: false) {
    state = CollectionState(
      hasCompleteSnapshot: complete,
      isStale: stale,
      error: stale
          ? 'Collection indisponible. Dernières données confirmées conservées.'
          : null,
      items: empty
          ? []
          : [
              CollectionItemEntity(
                id: 'movie_1',
                userId: 'qa',
                contentId: '1',
                contentType: 'movie',
                title: 'Le village aux souvenirs perdus',
                addedAt: DateTime.utc(2027),
                content: ContentEntity(
                  id: '1',
                  type: 'movie',
                  title: 'Le village aux souvenirs perdus',
                  runtime: includeRuntime ? 95 : null,
                ),
              ),
              const CollectionItemEntity(
                id: 'series_2',
                userId: 'qa',
                contentId: '2',
                contentType: 'tv',
                title: 'Une très longue série fictive',
                watchlist: true,
                content: ContentEntity(
                  id: '2',
                  type: 'tv',
                  title: 'Une très longue série fictive',
                  runtime: 45,
                ),
              ),
            ],
    );
  }
  @override
  Future<void> initialize() async {}
}

Future<void> _pump(
  WidgetTester tester, {
  bool light = false,
  bool includeRuntime = true,
  bool stale = false,
  bool complete = true,
  bool empty = false,
  double width = 320,
  double scale = 2,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 800);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        collectionProvider.overrideWith(
          (ref) => _Collection(
            includeRuntime: includeRuntime,
            stale: stale,
            complete: complete,
            empty: empty,
          ),
        ),
      ],
      child: MaterialApp(
        theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: const CollectionScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'collection shows only known film duration and honest missing metrics',
      (tester) async {
    await _pump(tester, width: 390, scale: 1, includeRuntime: true);
    final scroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Durée des films'),
      180,
      scrollable: scroll,
    );
    expect(find.text('1h 35m'), findsOneWidget);
    expect(find.text('Temps total'), findsNothing);
    expect(find.text('Jours d’ajout'), findsOneWidget);
    expect(find.text('Note moyenne'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Aucun genre renseigné.'),
      240,
      scrollable: scroll,
    );
    expect(find.text('Aucun genre renseigné.'), findsOneWidget);
  });
  testWidgets(
      'stale collection visibly keeps the last confirmed data and retry',
      (tester) async {
    await _pump(tester, stale: true);
    expect(
      find.text(
        'Collection indisponible. Dernières données confirmées conservées.',
      ),
      findsOneWidget,
    );
    expect(find.text('Actualiser'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'partial collection labels available data rather than a complete total',
      (tester) async {
    await _pump(tester, complete: false);
    expect(
      find.text('Titres disponibles : exhaustivité non confirmée.'),
      findsOneWidget,
    );
    final scroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Vue des titres disponibles'),
      180,
      scrollable: scroll,
    );
    expect(find.text('Vue des titres disponibles'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unconfirmed empty view never announces an empty collection',
      (tester) async {
    await _pump(tester, complete: false, empty: true);
    expect(
      find.text('Collection en attente de synchronisation.'),
      findsOneWidget,
    );
    expect(find.text('Votre collection est vide'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cached complete empty collection still exposes stale status',
      (tester) async {
    await _pump(tester, complete: true, stale: true, empty: true);
    expect(
        find.text(
            'Collection indisponible. Dernières données confirmées conservées.',),
        findsOneWidget,);
    expect(find.text('Actualiser'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final light in [false, true]) {
    testWidgets('collection navigable at 320dp 2x, light=$light',
        (tester) async {
      await _pump(tester, light: light, includeRuntime: false);
      expect(tester.takeException(), isNull);
      final scroll = find.byType(Scrollable).first;
      final search = find.byType(TextField).first;
      await tester.enterText(search, 'souvenirs');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Titres (1)'),
        220,
        scrollable: scroll,
      );
      expect(find.text('Titres (1)'), findsOneWidget);
      tester.state<ScrollableState>(scroll).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Durée des films'),
        180,
        scrollable: scroll,
      );
      expect(find.text('—'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Progression de ma collection'),
        180,
        scrollable: scroll,
      );
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Titres (2)'),
        240,
        scrollable: scroll,
      );
      expect(tester.takeException(), isNull);
      final toggle = find.byTooltip("Changer l'affichage");
      await tester.scrollUntilVisible(toggle, 80, scrollable: scroll);
      await Scrollable.ensureVisible(tester.element(toggle), alignment: .4);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Le village aux souvenirs perdus'),
        160,
        scrollable: scroll,
      );
      expect(find.byType(CollectionItemCard), findsWidgets);
      expect(find.byType(CollectionItemRow), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Aucun genre renseigné.'),
        200,
        scrollable: scroll,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
