import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../core/constants/app_constants.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../discovery/presentation/providers/search_history_provider.dart';

const _kPrefPrivateProfile = 'privacy_private_profile';
const _kPrefAnalytics = 'privacy_analytics_enabled';
const _kPrefCrashReports = 'privacy_crash_reports_enabled';
const _kPrefPersonalization = 'privacy_personalization_enabled';

class PrivacyState {
  const PrivacyState({
    this.privateProfile = false,
    this.analytics = true,
    this.crashReports = true,
    this.personalization = true,
  });
  final bool privateProfile;
  final bool analytics;
  final bool crashReports;
  final bool personalization;

  PrivacyState copyWith({
    bool? privateProfile,
    bool? analytics,
    bool? crashReports,
    bool? personalization,
  }) =>
      PrivacyState(
        privateProfile: privateProfile ?? this.privateProfile,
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
      privateProfile: p.getBool(_kPrefPrivateProfile) ?? false,
      analytics: p.getBool(_kPrefAnalytics) ?? true,
      crashReports: p.getBool(_kPrefCrashReports) ?? true,
      personalization: p.getBool(_kPrefPersonalization) ?? true,
    );
  }

  Future<void> _save(String key, bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(key, value);
  }

  Future<void> setPrivateProfile(bool v) async {
    state = state.copyWith(privateProfile: v);
    await _save(_kPrefPrivateProfile, v);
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
    final historyCount = ref.watch(searchHistoryProvider).length;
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
              'Profil privé',
              style: TextStyle(color: AppColors.textPrimary),
            ),
            subtitle: const Text(
              'Affiche un badge « PRIVÉ » et masque ton activité lors des partages',
              style: TextStyle(color: AppColors.textTertiary, fontSize: 12),
            ),
            value: s.privateProfile,
            onChanged: n.setPrivateProfile,
          ),
          SwitchListTile(
            title: const Text(
              "Mesures d'amélioration",
              style: TextStyle(color: AppColors.textPrimary),
            ),
            subtitle: const Text(
              'Préférence locale (aucune télémétrie envoyée hors de l\'appareil)',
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
          const Divider(color: AppColors.surfaceVariant, height: 32),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Toutes tes données (profil, collection, historique, quiz) '
                  'sont conservées sur ton appareil et ton compte. Aucune '
                  'donnée personnelle n\'est transmise à un tiers.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () => _confirmClearHistory(context, ref),
                    child: Text(
                      historyCount > 0
                          ? 'Effacer l\'historique de recherche ($historyCount)'
                          : 'Historique de recherche vide',
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Future<void> _confirmClearHistory(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final historyCount = ref.read(searchHistoryProvider).length;
    if (historyCount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('L\'historique de recherche est déjà vide.'),
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          'Effacer l\'historique ?',
          style: TextStyle(color: AppColors.textPrimary),
        ),
        content: Text(
          'Supprime définitivement tes $historyCount recherches récentes '
          'sur cet appareil.',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => ctx.pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => ctx.pop(true),
            child: const Text(
              'Effacer',
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      ref.read(searchHistoryProvider.notifier).clear();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Historique de recherche effacé.')),
        );
      }
    }
  }
}
