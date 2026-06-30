import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../core/constants/app_constants.dart';
import '../../../../../core/theme/app_theme.dart';

const _kPrefAnalytics = 'privacy_analytics_enabled';
const _kPrefCrashReports = 'privacy_crash_reports_enabled';
const _kPrefPersonalization = 'privacy_personalization_enabled';

class PrivacyState {
  const PrivacyState({
    this.analytics = true,
    this.crashReports = true,
    this.personalization = true,
  });
  final bool analytics;
  final bool crashReports;
  final bool personalization;

  PrivacyState copyWith({
    bool? analytics,
    bool? crashReports,
    bool? personalization,
  }) =>
      PrivacyState(
        analytics: analytics ?? this.analytics,
        crashReports: crashReports ?? this.crashReports,
        personalization: personalization ?? this.personalization,
      );
}

class PrivacyNotifier extends StateNotifier<PrivacyState> {
  PrivacyNotifier() : super(const PrivacyState()) {
    _restore();
  }

  Future<void> _restore() async {
    final p = await SharedPreferences.getInstance();
    state = PrivacyState(
      analytics: p.getBool(_kPrefAnalytics) ?? true,
      crashReports: p.getBool(_kPrefCrashReports) ?? true,
      personalization: p.getBool(_kPrefPersonalization) ?? true,
    );
  }

  Future<void> _save(String key, bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(key, value);
  }

  Future<void> setAnalytics(bool v) async {
    state = state.copyWith(analytics: v);
    await _save(_kPrefAnalytics, v);
  }

  Future<void> setCrashReports(bool v) async {
    state = state.copyWith(crashReports: v);
    await _save(_kPrefCrashReports, v);
  }

  Future<void> setPersonalization(bool v) async {
    state = state.copyWith(personalization: v);
    await _save(_kPrefPersonalization, v);
  }
}

final privacyProvider = StateNotifierProvider<PrivacyNotifier, PrivacyState>(
  (ref) => PrivacyNotifier(),
);

class PrivacySettingsScreen extends ConsumerWidget {
  const PrivacySettingsScreen({super.key});

  Future<void> _open(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(privacyProvider);
    final n = ref.read(privacyProvider.notifier);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: const Text(
          'Confidentialité',
          style: TextStyle(color: AppColors.textPrimary),
        ),
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
      ),
      body: ListView(
        children: [
          SwitchListTile(
            title: const Text(
              'Analytics anonymes',
              style: TextStyle(color: AppColors.textPrimary),
            ),
            subtitle: const Text(
              "Aide-nous à améliorer l'app en partageant des stats anonymes",
              style: TextStyle(color: AppColors.textTertiary, fontSize: 12),
            ),
            value: s.analytics,
            onChanged: n.setAnalytics,
          ),
          SwitchListTile(
            title: const Text(
              'Rapports de plantage',
              style: TextStyle(color: AppColors.textPrimary),
            ),
            subtitle: const Text(
              'Envoyer automatiquement les crashs (Crashlytics)',
              style: TextStyle(color: AppColors.textTertiary, fontSize: 12),
            ),
            value: s.crashReports,
            onChanged: n.setCrashReports,
          ),
          SwitchListTile(
            title: const Text(
              'Personnalisation des recommandations',
              style: TextStyle(color: AppColors.textPrimary),
            ),
            subtitle: const Text(
              'Utilise ton historique pour personnaliser les suggestions',
              style: TextStyle(color: AppColors.textTertiary, fontSize: 12),
            ),
            value: s.personalization,
            onChanged: n.setPersonalization,
          ),
          const Divider(color: AppColors.surfaceVariant, height: 32),
          ListTile(
            leading: const Icon(
              Icons.policy_outlined,
              color: AppColors.primary,
            ),
            title: const Text(
              'Politique de confidentialité',
              style: TextStyle(color: AppColors.textPrimary),
            ),
            trailing:
                const Icon(Icons.open_in_new, color: AppColors.textTertiary),
            onTap: () => _open(AppConstants.privacyPolicyUrl),
          ),
          ListTile(
            leading: const Icon(
              Icons.description_outlined,
              color: AppColors.primary,
            ),
            title: const Text(
              "Conditions d'utilisation",
              style: TextStyle(color: AppColors.textPrimary),
            ),
            trailing:
                const Icon(Icons.open_in_new, color: AppColors.textTertiary),
            onTap: () => _open(AppConstants.termsUrl),
          ),
        ],
      ),
    );
  }
}
