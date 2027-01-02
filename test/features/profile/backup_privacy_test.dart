import 'dart:async';
import 'dart:convert';

import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/domain/entities/collection_item_entity.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:collect_story/features/profile/presentation/models/collection_backup.dart';
import 'package:collect_story/features/profile/presentation/screens/settings_screen.dart';
import 'package:collect_story/presentation/providers/collection_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    state = AuthState.authenticated(UserEntity(
        id: uid,
        email: 'synthetic@example.invalid',
        displayName: 'QA',
        createdAt: DateTime.utc(2027),),);
  }
}

class _Collection extends CollectionNotifier {
  _Collection({required bool complete, String owner = 'a'})
      : super(_Api(), ownerId: 'a', cacheEnabled: false) {
    state = CollectionState(hasCompleteSnapshot: complete, items: [
      CollectionItemEntity(
          id: 'movie_42',
          userId: owner,
          contentId: '42',
          contentType: 'movie',
          title: 'Synthetic film',
          review: 'Synthetic private note',),
    ],);
  }
  @override
  Future<void> initialize() async {}
}

Future<void> _pump(
  WidgetTester tester,
  _Auth auth, {
  required bool complete,
  required List<String> shares,
  String owner = 'a',
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 800);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith((ref) => auth),
        collectionProvider.overrideWith(
            (ref) => _Collection(complete: complete, owner: owner),),
        backupShareProvider.overrideWithValue((json, filename) async {
          shares.add(json);
          expect(
              filename, matches(RegExp(r'^collect-story-backup-.*Z[.]json$')),);
          return true;
        }),
      ],
      child: MaterialApp(
          theme: AppTheme.darkTheme, home: const SettingsScreen(),),),);
  await tester.pumpAndSettle();
}

Future<void> _export(WidgetTester tester) async {
  final export = find.text('Exporter la sauvegarde (JSON)');
  await tester.scrollUntilVisible(export, 180,
      scrollable: find.byType(Scrollable).first,);
  await Scrollable.ensureVisible(tester.element(export), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(export);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('partial backup must be refused before opening platform share',
      (tester) async {
    final shares = <String>[];
    await _pump(tester, _Auth(), complete: false, shares: shares);
    await _export(tester);
    expect(
        find.text(
            'Synchronisez votre collection avant d’exporter une sauvegarde complète.',),
        findsOneWidget,);
    expect(shares, isEmpty);
  });
  testWidgets('complete backup requires explicit private-file confirmation',
      (tester) async {
    final shares = <String>[];
    await _pump(tester, _Auth(), complete: true, shares: shares);
    await _export(tester);
    expect(find.text('Exporter une copie privée ?'), findsOneWidget);
    expect(shares, isEmpty);
    await tester.tap(find.text('Exporter'));
    await tester.pumpAndSettle();
    expect(shares, hasLength(1));
    final payload = jsonDecode(shares.single) as Map<String, dynamic>;
    expect(payload['snapshot'], {'complete': true, 'stale': false, 'count': 1});
    expect(payload['authoritativeProgressionIncluded'], false);
    expect(payload['collection'][0]['review'], 'Synthetic private note');
  });
  testWidgets('cancel never shares a file', (tester) async {
    final shares = <String>[];
    await _pump(tester, _Auth(), complete: true, shares: shares);
    await _export(tester);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(shares, isEmpty);
  });
  testWidgets('account switch during dialog blocks export', (tester) async {
    final shares = <String>[];
    final auth = _Auth();
    await _pump(tester, auth, complete: true, shares: shares);
    await _export(tester);
    auth.select('b');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exporter'));
    await tester.pumpAndSettle();
    expect(shares, isEmpty);
    expect(find.text('Compte indisponible ou différent. Export interrompu.'),
        findsOneWidget,);
  });
  testWidgets('foreign collection is never shared', (tester) async {
    final shares = <String>[];
    await _pump(tester, _Auth(), complete: true, shares: shares, owner: 'b');
    await _export(tester);
    expect(shares, isEmpty);
    expect(find.text('Compte indisponible ou différent. Export interrompu.'),
        findsOneWidget,);
  });
  test(
      'stale complete snapshot preserves unknown watch state, not XP authority',
      () {
    final user = UserEntity(
        id: 'a', email: 'qa@example.invalid', createdAt: DateTime.utc(2027),);
    const state =
        CollectionState(hasCompleteSnapshot: true, isStale: true, items: [
      CollectionItemEntity(
          id: 'movie_42',
          userId: 'a',
          contentId: '42',
          contentType: 'movie',
          watchStateKnown: false,
          xpEarned: 999,),
    ],);
    final json = buildCollectionBackupJson(
        expectedUid: 'a',
        user: user,
        collection: state,
        theme: 'dark',
        language: 'fr',
        now: DateTime.utc(2027),);
    final payload = jsonDecode(json) as Map<String, dynamic>;
    expect(payload['snapshot'], {'complete': true, 'stale': true, 'count': 1});
    expect(payload['collection'][0]['watchlist'], isNull);
    expect(payload['collection'][0].containsKey('xpEarned'), false);
    expect(payload['authoritativeProgressionIncluded'], false);
    expect(payload['exportedAt'], '2027-01-01T00:00:00.000Z');
  });
}
