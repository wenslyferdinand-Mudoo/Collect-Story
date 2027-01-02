import 'dart:async';

import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/features/discovery/presentation/providers/search_history_provider.dart';
import 'package:collect_story/features/profile/presentation/screens/sub/privacy_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Test-only fake for the real SharedPreferences platform persistence boundary.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _Store extends InMemorySharedPreferencesStore {
  _Store() : super.withData({'flutter.privacy_analytics_enabled': false});
  bool fail = false;
  final started = <bool>[];
  Completer<void>? first;
  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == 'flutter.privacy_analytics_enabled') {
      started.add(value as bool);
      if (started.length == 1 && first != null) await first!.future;
      if (fail) return false;
    }
    return super.setValue(valueType, key, value);
  }
}

class _UiPrivacy extends PrivacyNotifier {
  _UiPrivacy() {
    state = const PrivacyState(ready: true);
  }
  int calls = 0;
  @override
  Future<bool> setAnalytics(bool v) async {
    calls++;
    return false;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'failed local privacy persistence does not display unconfirmed preference',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = _Store()..fail = true;
    SharedPreferencesStorePlatform.instance = store;
    final notifier = PrivacyNotifier();
    addTearDown(notifier.dispose);
    await notifier.ready;
    expect(await notifier.setAnalytics(true), isFalse);
    expect(notifier.state.analytics, isFalse);
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(prefs.getBool('privacy_analytics_enabled'), isFalse);
  });

  test(
      'rapid changes are persisted in request order rather than completion order',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = _Store()..first = Completer<void>();
    SharedPreferencesStorePlatform.instance = store;
    final notifier = PrivacyNotifier();
    addTearDown(notifier.dispose);
    await notifier.ready;
    final enable = notifier.setAnalytics(true);
    final disable = notifier.setAnalytics(false);
    await Future<void>.delayed(Duration.zero);
    final startedBeforeRelease = List<bool>.of(store.started);
    store.first!.complete();
    await Future.wait([enable, disable]);
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(startedBeforeRelease, [true]);
    expect(notifier.state.analytics, isFalse);
    expect(prefs.getBool('privacy_analytics_enabled'), isFalse);
  });
  test(
      'a change requested during restore preserves unrelated saved preferences',
      () async {
    SharedPreferences.setMockInitialValues({
      'privacy_private_profile': true,
      'privacy_personalization_enabled': true,
      'privacy_analytics_enabled': false,
    });
    final notifier = PrivacyNotifier();
    addTearDown(notifier.dispose);
    final result = await notifier.setAnalytics(true);
    expect(result, isTrue);
    expect(notifier.state.ready, isTrue);
    expect(notifier.state.privateProfile, isTrue);
    expect(notifier.state.personalization, isTrue);
    expect(notifier.state.analytics, isTrue);
  });

  test('failed persistence does not poison later confirmed operations',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = _Store()..fail = true;
    SharedPreferencesStorePlatform.instance = store;
    final notifier = PrivacyNotifier();
    addTearDown(notifier.dispose);
    await notifier.ready;
    expect(await notifier.setAnalytics(true), isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('privacy_analytics_enabled'), isFalse);
    store.fail = false;
    expect(await notifier.setAnalytics(true), isTrue);
    expect(notifier.state.analytics, isTrue);
  });

  test('disposed notifier rejects preference change queued during restore',
      () async {
    SharedPreferences.setMockInitialValues(
      {'privacy_analytics_enabled': false},
    );
    final notifier = PrivacyNotifier();
    final pending = notifier.setAnalytics(true);
    notifier.dispose();
    expect(await pending, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('privacy_analytics_enabled'), isFalse);
  });
  testWidgets('failed preference shows French feedback and switch stays off',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final notifier = _UiPrivacy();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 850);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          privacyProvider.overrideWith((ref) => notifier),
          searchHistoryProvider
              .overrideWith((ref) => SearchHistoryNotifier(ownerId: null)),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const PrivacySettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tile = find.widgetWithText(SwitchListTile, "Mesures d'amélioration");
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).onChanged, isNotNull);
    await tester.tap(tile);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(notifier.calls, 1);
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
    expect(find.text('Préférence non enregistrée. Réessayez.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
