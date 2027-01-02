import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../../core/services/confirmed_string_preference.dart';
import '../../../../../core/theme/app_theme.dart';

const _kPrefLanguage = 'app_language';

/// Available UI languages.
///
/// Full app translation comes with `flutter_localizations` and is tracked
/// for P5. This screen persists the user's preference so that wiring is
/// already in place.
const Map<String, String> kSupportedLanguages = {
  'fr': 'Français',
  'en': 'English',
  'es': 'Español',
  'de': 'Deutsch',
  'pt': 'Português',
  'ja': '日本語',
};

class LanguageNotifier extends StateNotifier<String> {
  LanguageNotifier() : super('fr') {
    _ready = _restore();
  }

  final _queue = ConfirmedStringPreference();
  late final Future<void> _ready;

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (!mounted) return;
      final raw = p.getString(_kPrefLanguage);
      if (raw != null && kSupportedLanguages.containsKey(raw)) state = raw;
    } catch (_) {
      // Preserve the default when storage cannot be read.
    }
  }

  Future<bool> set(String code) {
    if (!kSupportedLanguages.containsKey(code)) return Future.value(false);
    return _queue.write(
      ready: _ready,
      key: _kPrefLanguage,
      value: code,
      active: () => mounted,
      onSaved: () => state = code,
    );
  }
}

final languageProvider = StateNotifierProvider<LanguageNotifier, String>(
  (ref) => LanguageNotifier(),
);

class LanguageSettingsScreen extends ConsumerWidget {
  const LanguageSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(languageProvider);
    final n = ref.read(languageProvider.notifier);

    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: AppBar(
        backgroundColor: context.palette.background,
        title: Text(
          'Langue',
          style: TextStyle(color: context.palette.textPrimary),
        ),
        iconTheme: IconThemeData(color: context.palette.textPrimary),
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              "Choisis ta préférence de langue",
              style:
                  TextStyle(color: context.palette.textTertiary, fontSize: 13),
            ),
          ),
          ...kSupportedLanguages.entries.map(
            (e) => RadioListTile<String>(
              activeColor: context.palette.primary,
              value: e.key,
              groupValue: selected, // ignore: deprecated_member_use
              onChanged: (v) async {
                // ignore: deprecated_member_use
                if (v != null && !await n.set(v) && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Préférence de langue non enregistrée. Réessayez.',
                      ),
                    ),
                  );
                }
              },
              title: Text(
                e.value,
                style: TextStyle(color: context.palette.textPrimary),
              ),
              subtitle: Text(
                e.key.toUpperCase(),
                style: TextStyle(
                  color: context.palette.textTertiary,
                  fontSize: 11,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              "Note : la traduction complète de l'interface arrivera avec une "
              'mise à jour future. La préférence est locale ; elle ne traduit pas encore l’interface.',
              style:
                  TextStyle(color: context.palette.textTertiary, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
