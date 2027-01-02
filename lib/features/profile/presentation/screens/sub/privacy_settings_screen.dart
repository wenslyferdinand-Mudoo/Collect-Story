import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../core/constants/app_constants.dart';
import '../../../../../core/services/crash_report_service.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../discovery/presentation/providers/search_history_provider.dart';

const _kPrefPrivateProfile = 'privacy_private_profile';
const _kPrefAnalytics = 'privacy_analytics_enabled';
const _kPrefPersonalization = 'privacy_personalization_enabled';

class PrivacyState {
  const PrivacyState({
    this.privateProfile = false,
    this.analytics = false,
    this.crashReports = false,
    this.personalization = false,
    this.ready = false,
  });
  final bool privateProfile;
  final bool analytics;
  final bool crashReports;
  final bool personalization;
  final bool ready;

  PrivacyState copyWith({
    bool? privateProfile,
    bool? analytics,
    bool? crashReports,
    bool? personalization,
    bool? ready,
  }) =>
      PrivacyState(
        privateProfile: privateProfile ?? this.privateProfile,
        analytics: analytics ?? this.analytics,
        crashReports: crashReports ?? this.crashReports,
        personalization: personalization ?? this.personalization,
        ready: ready ?? this.ready,
      );
}

class PrivacyNotifier extends StateNotifier<PrivacyState> {
  PrivacyNotifier({CrashReportService? crashService})
      : _crashService = crashService ?? crashReportService,
        super(const PrivacyState()) {
    ready = _restore();
  }

  final CrashReportService _crashService;
  late final Future<void> ready;
  Future<void> _pending = Future<void>.value();

  Future<void> _restore() async {
    await _crashService.initialize();
    try {
      final p = await SharedPreferences.getInstance();
      if (!mounted) return;
      state = PrivacyState(
        privateProfile: p.getBool(_kPrefPrivateProfile) ?? false,
        analytics: p.getBool(_kPrefAnalytics) ?? false,
        crashReports: _crashService.consented,
        personalization: p.getBool(_kPrefPersonalization) ?? false,
        ready: true,
      );
    } catch (_) {
      if (mounted) state = state.copyWith(crashReports: false, ready: true);
    }
  }

  Future<bool> _save(
    String key,
    bool value,
    PrivacyState Function(PrivacyState) update,
  ) {
    final operation = _pending.then((_) async {
      await ready;
      if (!mounted) return false;
      SharedPreferences? prefs;
      try {
        prefs = await SharedPreferences.getInstance();
        if (!mounted) return false;
        if (!await prefs.setBool(key, value)) {
          // The legacy plugin updates its cache before the platform confirms.
          await prefs.reload();
          return false;
        }
        if (!mounted) return false;
        state = update(state);
        return true;
      } catch (_) {
        try {
          await prefs?.reload();
        } catch (_) {
          // Do not present an unconfirmed preference as saved.
        }
        return false;
      }
    });
    _pending = operation.then<void>((_) {});
    return operation;
  }

  Future<bool> setPrivateProfile(bool v) =>
      _save(_kPrefPrivateProfile, v, (s) => s.copyWith(privateProfile: v));

  Future<bool> setAnalytics(bool v) =>
      _save(_kPrefAnalytics, v, (s) => s.copyWith(analytics: v));

  Future<bool> setCrashReports(bool v) async {
    await ready;
    if (!mounted) return false;
    final success = await _crashService.setConsent(v);
    if (mounted) state = state.copyWith(crashReports: _crashService.consented);
    return success;
  }

  Future<CrashSendResult> sendCrashReports() => _crashService.sendManually();

  Future<bool> setPersonalization(bool v) =>
      _save(_kPrefPersonalization, v, (s) => s.copyWith(personalization: v));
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
    Future<void> change(Future<bool> Function(bool) setter, bool value) async {
      if (!await setter(value) && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Préférence non enregistrée. Réessayez.'),
          ),
        );
      }
    }

    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: AppBar(
        backgroundColor: context.palette.background,
        title: Text(
          'Confidentialité',
          style: TextStyle(color: context.palette.textPrimary),
        ),
        iconTheme: IconThemeData(color: context.palette.textPrimary),
      ),
      body: ListView(
        children: [
          SwitchListTile(
            title: Text(
              'Préférence de profil privé',
              style: TextStyle(color: context.palette.textPrimary),
            ),
            subtitle: Text(
              'Préférence locale uniquement. La publication d’un profil nécessite un mécanisme serveur et un consentement ; elle n’est pas activée dans ce projet.',
              style:
                  TextStyle(color: context.palette.textTertiary, fontSize: 12),
            ),
            value: s.privateProfile,
            onChanged: s.ready ? (v) => change(n.setPrivateProfile, v) : null,
          ),
          SwitchListTile(
            title: Text(
              "Mesures d'amélioration",
              style: TextStyle(color: context.palette.textPrimary),
            ),
            subtitle: Text(
              'Préférence locale (aucune télémétrie envoyée hors de l\'appareil)',
              style:
                  TextStyle(color: context.palette.textTertiary, fontSize: 12),
            ),
            value: s.analytics,
            onChanged: s.ready ? (v) => change(n.setAnalytics, v) : null,
          ),
          SwitchListTile(
            title: Text(
              'Rapports de plantage',
              style: TextStyle(color: context.palette.textPrimary),
            ),
            subtitle: Text(
              'Autoriser les rapports techniques manuels sur cet appareil. Aucun envoi automatique.',
              style:
                  TextStyle(color: context.palette.textTertiary, fontSize: 12),
            ),
            value: s.crashReports,
            onChanged: !s.ready
                ? null
                : (value) async {
                    final success = await n.setCrashReports(value);
                    if (!success && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Préférence non confirmée ; aucun envoi demandé.',
                          ),
                        ),
                      );
                    }
                  },
          ),
          if (s.crashReports)
            ListTile(
              leading: const Icon(Icons.upload_file_outlined),
              title: const Text('Envoyer les rapports en attente'),
              subtitle: const Text('Uniquement après ta confirmation.'),
              onTap: () => _sendReports(context, n),
            ),
          SwitchListTile(
            title: Text(
              'Personnalisation des recommandations',
              style: TextStyle(color: context.palette.textPrimary),
            ),
            subtitle: Text(
              'Préférence locale ; personnalisation avancée non activée.',
              style:
                  TextStyle(color: context.palette.textTertiary, fontSize: 12),
            ),
            value: s.personalization,
            onChanged: s.ready ? (v) => change(n.setPersonalization, v) : null,
          ),
          Divider(color: context.palette.surfaceVariant, height: 32),
          ListTile(
            leading: Icon(
              Icons.policy_outlined,
              color: context.palette.primary,
            ),
            title: Text(
              'Politique de confidentialité',
              style: TextStyle(color: context.palette.textPrimary),
            ),
            trailing:
                Icon(Icons.open_in_new, color: context.palette.textTertiary),
            onTap: () => _open(AppConstants.privacyPolicyUrl),
          ),
          ListTile(
            leading: Icon(
              Icons.description_outlined,
              color: context.palette.primary,
            ),
            title: Text(
              "Conditions d'utilisation",
              style: TextStyle(color: context.palette.textPrimary),
            ),
            trailing:
                Icon(Icons.open_in_new, color: context.palette.textTertiary),
            onTap: () => _open(AppConstants.termsUrl),
          ),
          Divider(color: context.palette.surfaceVariant, height: 32),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Les fonctions en ligne utilisent les services de compte et de catalogue. '
                  'Les rapports techniques restent sur cet appareil et ne sont envoyés '
                  'que sur confirmation manuelle.',
                  style: TextStyle(
                    color: context.palette.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.palette.textPrimary,
                      side: BorderSide(color: context.palette.border),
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

  Future<void> _sendReports(
    BuildContext context,
    PrivacyNotifier notifier,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Envoyer les rapports techniques ?'),
        content: const Text(
          'Les informations techniques de plantage en attente seront transmises '
          'au service Firebase Crashlytics. Aucun envoi automatique.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Envoyer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted || !notifier.mounted) return;
    final result = await notifier.sendCrashReports();
    if (!context.mounted) return;
    final message = switch (result) {
      CrashSendResult.requested => 'Demande d’envoi enregistrée.',
      CrashSendResult.noReports => 'Aucun rapport en attente.',
      CrashSendResult.notAllowed => 'Envoi non autorisé ou indisponible.',
      CrashSendResult.failed => 'Envoi non confirmé. Réessayez.',
    };
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmClearHistory(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final history = ref.read(searchHistoryProvider.notifier);
    final loaded = await history.ready;
    if (!context.mounted || !history.mounted) return;
    if (!loaded) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Historique indisponible. Réessayez.')),
      );
      return;
    }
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
        backgroundColor: context.palette.surface,
        title: Text(
          'Effacer l\'historique ?',
          style: TextStyle(color: context.palette.textPrimary),
        ),
        content: Text(
          'Supprime définitivement tes $historyCount recherches récentes '
          'sur cet appareil.',
          style: TextStyle(color: context.palette.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => ctx.pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => ctx.pop(true),
            child: Text(
              'Effacer',
              style: TextStyle(color: context.palette.error),
            ),
          ),
        ],
      ),
    );
    if ((confirmed ?? false) &&
        context.mounted &&
        history.mounted &&
        identical(history, ref.read(searchHistoryProvider.notifier))) {
      final cleared = await history.clear();
      if (context.mounted && history.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              cleared
                  ? 'Historique de recherche effacé.'
                  : 'Effacement impossible. Réessayez.',
            ),
          ),
        );
      }
    }
  }
}
