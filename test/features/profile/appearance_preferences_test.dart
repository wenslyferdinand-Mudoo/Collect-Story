import 'dart:async';

import 'package:collect_story/core/theme/theme_provider.dart';
import 'package:collect_story/features/profile/presentation/screens/sub/language_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Test only: fake platform store exercises plugin persistence boundary.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _Store extends InMemorySharedPreferencesStore {
  _Store()
      : super.withData(
          {'flutter.app_theme_mode': 'dark', 'flutter.app_language': 'fr'},
        );
  bool fail = false;
  String? blockKey;
  Completer<void>? first;
  final starts = <Object>[];
  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == blockKey) {
      starts.add(value);
      if (starts.length == 1 && first != null) await first!.future;
    }
    if (fail) return false;
    return super.setValue(valueType, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('failed theme and language writes must not pretend to be saved',
      () async {
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesStorePlatform.instance = _Store()..fail = true;
    final theme = ThemeModeNotifier();
    final language = LanguageNotifier();
    addTearDown(theme.dispose);
    addTearDown(language.dispose);
    await Future<void>.delayed(Duration.zero);
    expect(await theme.setMode(ThemeMode.light), isFalse);
    expect(await language.set('en'), isFalse);
    expect(theme.state, ThemeMode.dark);
    expect(language.state, 'fr');
  });

  test('rapid theme changes must persist in request order', () async {
    SharedPreferences.setMockInitialValues({});
    final store = _Store()
      ..blockKey = 'flutter.app_theme_mode'
      ..first = Completer<void>();
    SharedPreferencesStorePlatform.instance = store;
    final theme = ThemeModeNotifier();
    addTearDown(theme.dispose);
    await Future<void>.delayed(Duration.zero);
    final one = theme.setMode(ThemeMode.light);
    final two = theme.setMode(ThemeMode.system);
    await Future<void>.delayed(Duration.zero);
    final before = List.of(store.starts);
    store.first!.complete();
    await Future.wait([one, two]);
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(before, ['light']);
    expect(theme.state, ThemeMode.system);
    expect(prefs.getString('app_theme_mode'), 'system');
  });

  test('rapid language changes must persist in request order', () async {
    SharedPreferences.setMockInitialValues({});
    final store = _Store()
      ..blockKey = 'flutter.app_language'
      ..first = Completer<void>();
    SharedPreferencesStorePlatform.instance = store;
    final language = LanguageNotifier();
    addTearDown(language.dispose);
    await Future<void>.delayed(Duration.zero);
    final one = language.set('en');
    final two = language.set('fr');
    await Future<void>.delayed(Duration.zero);
    final before = List.of(store.starts);
    store.first!.complete();
    await Future.wait([one, two]);
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(before, ['en']);
    expect(language.state, 'fr');
    expect(prefs.getString('app_language'), 'fr');
  });
  test('immediate change after startup overrides restored appearance choices',
      () async {
    SharedPreferences.setMockInitialValues(
      {'app_theme_mode': 'light', 'app_language': 'en'},
    );
    final theme = ThemeModeNotifier();
    final language = LanguageNotifier();
    addTearDown(theme.dispose);
    addTearDown(language.dispose);
    expect(await theme.setMode(ThemeMode.system), isTrue);
    expect(await language.set('es'), isTrue);
    expect(theme.state, ThemeMode.system);
    expect(language.state, 'es');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_theme_mode'), 'system');
    expect(prefs.getString('app_language'), 'es');
    expect(await language.set('unsupported'), isFalse);
    expect(language.state, 'es');
  });

  test('queued changes after disposal are declined without persistence',
      () async {
    SharedPreferences.setMockInitialValues(
      {'app_theme_mode': 'dark', 'app_language': 'fr'},
    );
    final theme = ThemeModeNotifier();
    final language = LanguageNotifier();
    final t = theme.setMode(ThemeMode.light);
    final l = language.set('en');
    theme.dispose();
    language.dispose();
    expect(await t, isFalse);
    expect(await l, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_theme_mode'), 'dark');
    expect(prefs.getString('app_language'), 'fr');
  });
}
