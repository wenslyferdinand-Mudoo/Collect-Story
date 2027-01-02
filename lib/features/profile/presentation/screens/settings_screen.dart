import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../features/auth/presentation/providers/auth_provider.dart';
import '../../../../presentation/providers/collection_provider.dart';
import '../../../discovery/presentation/providers/search_history_provider.dart';
import '../../../premium/presentation/providers/premium_provider.dart';
import '../models/collection_backup.dart';
import 'sub/language_settings_screen.dart';
import 'sub/notifications_settings_screen.dart';
import 'sub/privacy_settings_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final user = authState.user;
    final premium = ref.watch(premiumStatusProvider);
    final notifState = ref.watch(notificationsProvider);
    final privacyState = ref.watch(privacyProvider);
    final notifSummary = notifState.pushEnabled
        ? 'Préférences locales enregistrées · en préparation'
        : 'Notifications à venir';

    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: AppBar(
        backgroundColor: context.palette.background,
        title: Text(
          'Paramètres',
          style: TextStyle(color: context.palette.textPrimary),
        ),
        iconTheme: IconThemeData(color: context.palette.textPrimary),
      ),
      body: ListView(
        children: [
          if (user != null) ...[
            const _SectionHeader('Compte'),
            _SettingsTile(
              icon: Icons.person_outline,
              title: user.displayName ?? 'Mon profil',
              subtitle: user.email,
              onTap: () => context.push(AppConstants.routeEditProfile),
            ),
            _SettingsTile(
              icon: Icons.dashboard_outlined,
              title: 'Tableau de bord',
              subtitle: 'Statistiques et progression',
              onTap: () => context.push(AppConstants.routeDashboard),
            ),
            if (!premium.active)
              _SettingsTile(
                icon: Icons.workspace_premium_outlined,
                iconColor: context.palette.accentGold,
                title: premium.reported
                    ? 'Premium non confirmé'
                    : 'Premium à venir',
                subtitle: 'Achats non disponibles',
                onTap: () => context.push(AppConstants.routePremium),
              ),
          ],
          const _SectionHeader('Application'),
          _SettingsTile(
            icon: Icons.notifications_outlined,
            title: 'Notifications',
            subtitle: notifSummary,
            onTap: () => context.push(AppConstants.routeSettingsNotifications),
          ),
          _SettingsTile(
            icon: Icons.security_outlined,
            title: 'Confidentialité',
            subtitle: privacyState.privateProfile
                ? 'Préférence privée locale'
                : 'Préférences locales',
            onTap: () => context.push(AppConstants.routeSettingsPrivacy),
          ),
          const _ThemeTile(),
          _SettingsTile(
            icon: Icons.language_outlined,
            title: 'Langue',
            subtitle:
                kSupportedLanguages[ref.watch(languageProvider)] ?? 'Français',
            onTap: () => context.push(AppConstants.routeSettingsLanguage),
          ),
          _SettingsTile(
            icon: Icons.restart_alt_outlined,
            title: 'Réinitialiser les préférences',
            subtitle: 'Thème, langue, notifications et confidentialité',
            onTap: () => _confirmResetPrefs(context, ref),
          ),
          const _SectionHeader('Sauvegarde & données'),
          _SettingsTile(
            icon: Icons.download_outlined,
            title: 'Exporter la sauvegarde (JSON)',
            subtitle: 'Collection complète et préférences',
            onTap: () => _shareBackup(context, ref),
          ),
          _SettingsTile(
            icon: Icons.ios_share_outlined,
            title: 'Partager la sauvegarde',
            onTap: () => _shareBackup(context, ref),
          ),
          _SettingsTile(
            icon: Icons.history_toggle_off_outlined,
            title: 'Vider l\'historique de recherche',
            onTap: () => _confirmClearSearchHistory(context, ref),
          ),
          const _SectionHeader('Support'),
          _SettingsTile(
            icon: Icons.help_outline,
            title: 'Aide & FAQ',
            onTap: () async {
              final uri = Uri.parse('https://collectstory.app/help');
              if (await canLaunchUrl(uri)) await launchUrl(uri);
            },
          ),
          _SettingsTile(
            icon: Icons.mail_outline,
            title: 'Nous contacter',
            subtitle: AppConstants.supportEmail,
            onTap: () async {
              final uri = Uri.parse('mailto:${AppConstants.supportEmail}');
              if (await canLaunchUrl(uri)) await launchUrl(uri);
            },
          ),
          _SettingsTile(
            icon: Icons.policy_outlined,
            title: 'Politique de confidentialité',
            onTap: () async {
              final uri = Uri.parse(AppConstants.privacyPolicyUrl);
              if (await canLaunchUrl(uri)) await launchUrl(uri);
            },
          ),
          _SettingsTile(
            icon: Icons.description_outlined,
            title: "Conditions d'utilisation",
            onTap: () async {
              final uri = Uri.parse(AppConstants.termsUrl);
              if (await canLaunchUrl(uri)) await launchUrl(uri);
            },
          ),
          const _SectionHeader('Version'),
          const _VersionTile(),
          Divider(color: context.palette.border, height: 32),
          _SettingsTile(
            icon: Icons.logout,
            title: 'Déconnexion',
            titleColor: context.palette.error,
            iconColor: context.palette.error,
            onTap: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  backgroundColor: context.palette.surface,
                  title: Text(
                    'Déconnexion',
                    style: TextStyle(color: context.palette.textPrimary),
                  ),
                  content: Text(
                    'Voulez-vous vraiment vous déconnecter ?',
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
                        'Déconnexion',
                        style: TextStyle(color: context.palette.error),
                      ),
                    ),
                  ],
                ),
              );
              if ((confirmed ?? false) && context.mounted) {
                await ref.read(authProvider.notifier).signOut();
                if (context.mounted) context.go(AppConstants.routeLogin);
              }
            },
          ),
          if (user != null)
            _SettingsTile(
              icon: Icons.delete_forever_outlined,
              title: 'Supprimer mon compte',
              subtitle: 'Action définitive et irréversible',
              titleColor: context.palette.error,
              iconColor: context.palette.error,
              onTap: () => _confirmDeleteAccount(context, ref),
            ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: context.palette.textTertiary,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.titleColor,
    this.iconColor,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color? titleColor;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      tileColor: context.palette.background,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: (iconColor ?? context.palette.primary).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child:
            Icon(icon, size: 20, color: iconColor ?? context.palette.primary),
      ),
      title: Text(
        title,
        style: TextStyle(
          color: titleColor ?? context.palette.textPrimary,
          fontWeight: FontWeight.w500,
          fontSize: 15,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle!,
              style:
                  TextStyle(color: context.palette.textTertiary, fontSize: 13),
            )
          : null,
      trailing: onTap != null
          ? Icon(
              Icons.chevron_right,
              color: context.palette.textTertiary,
              size: 20,
            )
          : null,
      onTap: onTap,
    );
  }
}

// ─── Theme picker ─────────────────────────────────────────────────────────

class _ThemeTile extends ConsumerWidget {
  const _ThemeTile();

  String _label(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'Clair';
      case ThemeMode.dark:
        return 'Sombre';
      case ThemeMode.system:
        return 'Système';
    }
  }

  IconData _icon(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return Icons.light_mode_outlined;
      case ThemeMode.dark:
        return Icons.dark_mode_outlined;
      case ThemeMode.system:
        return Icons.brightness_auto_outlined;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return ListTile(
      tileColor: context.palette.background,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: context.palette.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(_icon(mode), size: 20, color: context.palette.primary),
      ),
      title: Text(
        'Apparence',
        style: TextStyle(
          color: context.palette.textPrimary,
          fontWeight: FontWeight.w500,
          fontSize: 15,
        ),
      ),
      subtitle: Text(
        _label(mode),
        style: TextStyle(color: context.palette.textTertiary, fontSize: 13),
      ),
      trailing: Icon(
        Icons.chevron_right,
        color: context.palette.textTertiary,
        size: 20,
      ),
      onTap: () async {
        final picked = await showModalBottomSheet<ThemeMode>(
          context: context,
          backgroundColor: context.palette.surface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (ctx) {
            Widget item(ThemeMode m) => RadioListTile<ThemeMode>(
                  activeColor: context.palette.primary,
                  value: m,
                  groupValue: mode, // ignore: deprecated_member_use
                  onChanged: (v) =>
                      Navigator.of(ctx).pop(v), // ignore: deprecated_member_use
                  title: Text(
                    _label(m),
                    style: TextStyle(color: context.palette.textPrimary),
                  ),
                  secondary: Icon(_icon(m), color: context.palette.primary),
                );
            return SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  item(ThemeMode.system),
                  item(ThemeMode.dark),
                  item(ThemeMode.light),
                ],
              ),
            );
          },
        );
        if (picked != null && context.mounted) {
          final saved = await ref.read(themeModeProvider.notifier).setMode(picked);
          if (!saved && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Thème non enregistré. Réessayez.')),
            );
          }
        }
      },
    );
  }
}

// ─── Delete account flow ──────────────────────────────────────────────────

Future<void> _confirmDeleteAccount(
  BuildContext context,
  WidgetRef ref,
) async {
  final expectedUid = ref.read(authProvider).user?.id;
  if (expectedUid == null || expectedUid.isEmpty) return;
  final notifier = ref.read(authProvider.notifier);
  final controller = TextEditingController();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          final canDelete = controller.text.trim().toUpperCase() == 'SUPPRIMER';
          return AlertDialog(
            backgroundColor: context.palette.surface,
            title: Text(
              'Supprimer le compte',
              style: TextStyle(color: context.palette.error),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cette action supprimera définitivement votre compte, '
                  'votre collection, votre progression et toutes vos données. '
                  'Cette action est irréversible.',
                  style: TextStyle(color: context.palette.textSecondary),
                ),
                const SizedBox(height: 12),
                Text(
                  'Tapez SUPPRIMER pour confirmer :',
                  style: TextStyle(
                    color: context.palette.textTertiary,
                    fontSize: 12,
                  ),
                ),
                TextField(
                  controller: controller,
                  autofocus: true,
                  textCapitalization: TextCapitalization.characters,
                  style: TextStyle(color: context.palette.textPrimary),
                  decoration: const InputDecoration(
                    hintText: 'SUPPRIMER',
                  ),
                  onChanged: (_) => setLocal(() {}),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: context.palette.error,
                ),
                onPressed: canDelete ? () => Navigator.of(ctx).pop(true) : null,
                child: const Text('Supprimer'),
              ),
            ],
          );
        },
      );
    },
  );

  controller.dispose();
  if (confirmed != true ||
      !context.mounted ||
      !notifier.mounted ||
      ref.read(authProvider).user?.id != expectedUid) {
    return;
  }

  var ok = await notifier.deleteAccount(expectedUid: expectedUid);
  if (!context.mounted) return;

  // Ask for a password only after the backend explicitly rejects the
  // current session as too old. Google accounts launch provider reauth
  // directly from the repository and never display a password prompt.
  if (!ok &&
      ref.read(authProvider).user?.id == expectedUid &&
      ref.read(authProvider).error == 'Mot de passe requis.') {
    final passwordController = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.palette.surface,
        title: const Text('Confirmer votre identité'),
        content: TextField(
          controller: passwordController,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Mot de passe actuel'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, passwordController.text),
            child: const Text('Continuer'),
          ),
        ],
      ),
    );
    passwordController.dispose();
    if (password == null ||
        password.isEmpty ||
        !context.mounted ||
        !notifier.mounted ||
        ref.read(authProvider).user?.id != expectedUid) {
      return;
    }
    ok = await notifier.deleteAccount(
      expectedUid: expectedUid,
      password: password,
    );
    if (!context.mounted) return;
  }

  if (ok) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Le compte confirmé a été supprimé.')),
    );
    if (!ref.read(authProvider).isAuthenticated) {
      context.go(AppConstants.routeLogin);
    }
  } else {
    final auth = ref.read(authProvider);
    final message = auth.user?.id != expectedUid
        ? 'Le compte a changé. Procédure interrompue.'
        : (auth.error ?? 'La suppression du compte a échoué.');
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

// ─── Backup (parité Kotlin onExportJson / share backup) ───────────────────

/// Native sharing is invoked only after the owner confirms the private file.
final backupShareProvider =
    Provider<Future<bool> Function(String, String)>((ref) {
  return (json, filename) async {
    final file = XFile.fromData(
      utf8.encode(json),
      name: filename,
      mimeType: 'application/json',
    );
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [file],
        fileNameOverrides: [filename],
        subject: 'Sauvegarde Collect Story',
      ),
    );
    return result.status == ShareResultStatus.success;
  };
});

Future<void> _shareBackup(BuildContext context, WidgetRef ref) async {
  final expectedUid = ref.read(authProvider).user?.id;
  try {
    validateCollectionBackup(
      expectedUid: expectedUid,
      user: ref.read(authProvider).user,
      collection: ref.read(collectionProvider),
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Exporter une copie privée ?'),
        content: const Text(
          'Le fichier JSON contient votre adresse e-mail, vos titres et vos '
          'notes privées. Conservez-le dans un emplacement sûr. '
          'Il représente la dernière collection complète disponible, '
          'qui peut être ancienne hors ligne. Il n’inclut pas '
          'le registre officiel des XP et de la progression.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Exporter'),
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true) {
      return;
    }

    final now = DateTime.now().toUtc();
    final json = buildCollectionBackupJson(
      expectedUid: expectedUid,
      user: ref.read(authProvider).user,
      collection: ref.read(collectionProvider),
      theme: ref.read(themeModeProvider).name,
      language: ref.read(languageProvider),
      now: now,
    );
    final stamp = now.toIso8601String().replaceAll(':', '-').split('.').first;
    final shared = await ref.read(backupShareProvider)(
      json,
      'collect-story-backup-${stamp}Z.json',
    );
    if (context.mounted &&
        ref.read(authProvider).user?.id == expectedUid &&
        shared) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sauvegarde JSON exportée avec succès.'),
        ),
      );
    }
  } on CollectionBackupException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Échec de l’export. Réessayez.')),
      );
    }
  }
}

Future<void> _confirmResetPrefs(BuildContext context, WidgetRef ref) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: context.palette.surface,
      title: Text(
        'Réinitialiser les préférences ?',
        style: TextStyle(color: context.palette.textPrimary),
      ),
      content: Text(
        'Thème, langue, notifications et confidentialité reviendront '
        'à leurs valeurs par défaut.',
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
            'Réinitialiser',
            style: TextStyle(color: context.palette.error),
          ),
        ),
      ],
    ),
  );
  if (context.mounted && confirmed == true) {
    final resetTheme = await ref.read(themeModeProvider.notifier).setMode(ThemeMode.dark);
    if (!context.mounted) return;
    final resetLanguage = await ref.read(languageProvider.notifier).set('fr');
    if (!context.mounted) return;
    final notifs = ref.read(notificationsProvider.notifier);
    final resetNotifications = <bool>[
      await notifs.setPushEnabled(false),
      await notifs.setStreakReminder(false),
      await notifs.setBadgeUnlocked(false),
      await notifs.setRecommendations(false),
    ].every((saved) => saved);
    if (!context.mounted) return;
    final privacy = ref.read(privacyProvider.notifier);
    final resetPrivacy = <bool>[
      await privacy.setPrivateProfile(false),
      await privacy.setAnalytics(false),
      await privacy.setCrashReports(false),
      await privacy.setPersonalization(false),
    ].every((saved) => saved);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(resetTheme && resetLanguage && resetNotifications && resetPrivacy
                ? 'Préférences réinitialisées.'
                : 'Certaines préférences n’ont pas été enregistrées.',),),
      );
    }
  }
}

Future<void> _confirmClearSearchHistory(
  BuildContext context,
  WidgetRef ref,
) async {
  final history = ref.read(searchHistoryProvider.notifier);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: context.palette.surface,
      title: Text(
        'Historique de recherche',
        style: TextStyle(color: context.palette.textPrimary),
      ),
      content: Text(
        'Effacer toutes vos recherches récentes ?',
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
  if (confirmed == true &&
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

class _VersionTile extends StatelessWidget {
  const _VersionTile();

  @override
  Widget build(BuildContext context) {
    return ListTile(
      tileColor: context.palette.background,
      leading: SizedBox(
        width: 36,
        height: 36,
        child: Icon(
          Icons.info_outline,
          color: context.palette.textTertiary,
          size: 20,
        ),
      ),
      title: Text(
        'Collect Story',
        style: TextStyle(color: context.palette.textPrimary, fontSize: 15),
      ),
      subtitle: Text(
        'Version ${AppConstants.version}',
        style: TextStyle(color: context.palette.textTertiary, fontSize: 13),
      ),
    );
  }
}
