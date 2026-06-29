import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    _restore();
  }

  Future<void> _restore() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kPrefLanguage);
    if (raw != null && kSupportedLanguages.containsKey(raw)) {
      state = raw;
    }
  }

  Future<void> set(String code) async {
    if (!kSupportedLanguages.containsKey(code)) return;
    state = code;
    final p = await SharedPreferences.getInstance();
    await p.setString(_kPrefLanguage, code);
  }
}

final languageProvider = StateNotifierProvider<LanguageNotifier, String>(
    (ref) => LanguageNotifier());

class LanguageSettingsScreen extends ConsumerWidget {
  const LanguageSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(languageProvider);
    final n = ref.read(languageProvider.notifier);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: const Text(
          'Langue',
          style: TextStyle(color: AppColors.textPrimary),
        ),
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
      ),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              "Choisis la langue de l'interface",
              style: TextStyle(color: AppColors.textTertiary, fontSize: 13),
            ),
          ),
          ...kSupportedLanguages.entries.map(
            (e) => RadioListTile<String>(
              activeColor: AppColors.primary,
              value: e.key,
              groupValue: selected, // ignore: deprecated_member_use
              onChanged: (v) {
                // ignore: deprecated_member_use
                if (v != null) n.set(v);
              },
              title: Text(
                e.value,
                style: const TextStyle(color: AppColors.textPrimary),
              ),
              subtitle: Text(
                e.key.toUpperCase(),
                style: const TextStyle(
                  color: AppColors.textTertiary,
                  fontSize: 11,
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              "Note : la traduction complète de l'interface arrivera avec une "
              'mise à jour future. Ton choix est enregistré dès maintenant.',
              style: TextStyle(color: AppColors.textTertiary, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
