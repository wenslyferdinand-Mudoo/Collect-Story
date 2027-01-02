import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/confirmed_string_preference.dart';

const String _kThemePrefKey = 'app_theme_mode';

/// User-selectable theme mode persisted across app launches.
///
/// Read by [CollectStoryApp] (`presentation/app.dart`) and exposed in the
/// Settings screen so the user can switch between light, dark and system.
class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier() : super(ThemeMode.dark) {
    _ready = _restore();
  }

  final _queue = ConfirmedStringPreference();
  late final Future<void> _ready;

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final raw = prefs.getString(_kThemePrefKey);
      switch (raw) {
        case 'light':
          state = ThemeMode.light;
          break;
        case 'dark':
          state = ThemeMode.dark;
          break;
        case 'system':
          state = ThemeMode.system;
          break;
      }
    } catch (_) {
      // Keep default if SharedPreferences fails (e.g. early test envs).
    }
  }

  Future<bool> setMode(ThemeMode mode) => _queue.write(
        ready: _ready,
        key: _kThemePrefKey,
        value: mode.name,
        active: () => mounted,
        onSaved: () => state = mode,
      );
}

final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  return ThemeModeNotifier();
});
