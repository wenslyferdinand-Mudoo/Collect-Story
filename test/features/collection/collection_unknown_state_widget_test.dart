import 'dart:async';

import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/models/collection_item_model.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/domain/entities/content_entity.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:collect_story/features/collection/presentation/screens/add_to_collection_screen.dart';
import 'package:collect_story/features/collection/presentation/widgets/collection_item_sheet.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repo extends Fake implements AuthRepositoryImpl {
  @override
  Stream<UserEntity?> get authStateChanges => const Stream.empty();
}

class _Auth extends AuthNotifier {
  _Auth() : super(_Repo()) {
    state = AuthState.authenticated(UserEntity(
      id: 'qa',
      email: 'synthetic@example.invalid',
      createdAt: DateTime.utc(2027),
    ),);
  }
}

class _Api extends Fake implements BackendApiService {}

class _Collection extends CollectionNotifier {
  _Collection() : super(_Api(), ownerId: 'qa', cacheEnabled: false);
}

final legacy = CollectionItemModel.fromJson({
  'id': 'movie_42',
  'userId': 'qa',
  'contentId': '42',
  'contentType': 'movie',
  'title': 'Synthetic film',
});

void _compact(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 720);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Widget _app(Widget home) => ProviderScope(
      overrides: [
        authProvider.overrideWith((ref) => _Auth()),
        collectionProvider.overrideWith((ref) => _Collection()),
      ],
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(2), disableAnimations: true,),
          child: child!,
        ),
        home: home,
      ),
    );

void main() {
  testWidgets(
      'legacy editor exposes an explicit choice without inventing a state',
      (tester) async {
    _compact(tester);
    await tester.pumpWidget(_app(AddToCollectionScreen(
      content:
          const ContentEntity(id: '42', title: 'Synthetic film', type: 'movie'),
      existingItem: legacy,
    ),),);
    await tester.pumpAndSettle();
    final scroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('État non renseigné'), 150,
        scrollable: scroll,);
    expect(find.text('État non renseigné'), findsOneWidget);
    final watched = find.text('Marquer visionné');
    await Scrollable.ensureVisible(tester.element(watched), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(watched);
    await tester.pumpAndSettle();
    expect(find.text('État non renseigné'), findsNothing);
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'unknown item sheet shows explicit actions and no unconfirmed rewatch reward',
      (tester) async {
    _compact(tester);
    var watched = 0;
    var queued = 0;
    await tester.pumpWidget(_app(Scaffold(
      body: Builder(
          builder: (context) => TextButton(
                onPressed: () => showCollectionItemActions(
                    context,
                    legacy,
                    CollectionItemActions(
                      onToggleWatchlist: () => queued++,
                      onConfirmWatched: () => watched++,
                      onLogRewatch: () {},
                      onToggleFavorite: () {},
                      onEdit: () {},
                      onDelete: () {},
                    ),),
                child: const Text('Actions'),
              ),),
    ),),);
    await tester.tap(find.text('Actions'));
    await tester.pumpAndSettle();
    expect(find.textContaining('État à préciser'), findsOneWidget);
    expect(find.text('Enregistrer un rewatch'), findsNothing);
    expect(find.text('Ajouter à « À voir »'), findsOneWidget);
    final action = find.text('Marquer comme visionné');
    await Scrollable.ensureVisible(tester.element(action), alignment: .5);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(watched, 1);
    expect(queued, 0);
  });
}
