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
import 'sub/language_settings_screen.dart';
import 'sub/notifications_settings_screen.dart';
import 'sub/privacy_settings_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final user = authState.user;
    final notifState = ref.watch(notificationsProvider);
    final privacyState = ref.watch(privacyProvider);
    final enabledNotifs = <String>[
      if (notifState.streakReminder) 'Streak',
      if (notifState.badgeUnlocked) 'Badges',
      if (notifState.recommendations) 'Recommandations',
    ];
    final notifSummary =
        !notifState.pushEnabled || enabledNotifs.isEmpty
            ? 'Désactivées'
            : enabledNotifs.join(' • ');

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: const Text(
          'Paramètres',
          style: TextStyle(color: AppColors.textPrimary),
        ),
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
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
            if (!user.isPremium)
              _SettingsTile(
                icon: Icons.workspace_premium_outlined,
                iconColor: AppColors.accentGold,
                title: 'Passer Premium',
                subtitle: 'Débloquer toutes les fonctionnalités',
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
                ? 'Profil privé'
                : 'Profil standard',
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
            subtitle: 'Collection, progression et préférences',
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
          const Divider(color: AppColors.border, height: 32),
          _SettingsTile(
            icon: Icons.logout,
            title: 'Déconnexion',
            titleColor: AppColors.error,
            iconColor: AppColors.error,
            onTap: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  backgroundColor: AppColors.surface,
                  title: const Text(
                    'Déconnexion',
                    style: TextStyle(color: AppColors.textPrimary),
                  ),
                  content: const Text(
                    'Voulez-vous vraiment vous déconnecter ?',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => ctx.pop(false),
                      child: const Text('Annuler'),
                    ),
                    TextButton(
                      onPressed: () => ctx.pop(true),
                      child: const Text(
                        'Déconnexion',
                        style: TextStyle(color: AppColors.error),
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
              titleColor: AppColors.error,
              iconColor: AppColors.error,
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
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppColors.textTertiary,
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
      tileColor: AppColors.background,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: (iconColor ?? AppColors.primary).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 20, color: iconColor ?? AppColors.primary),
      ),
      title: Text(
        title,
        style: TextStyle(
          color: titleColor ?? AppColors.textPrimary,
          fontWeight: FontWeight.w500,
          fontSize: 15,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle!,
              style:
                  const TextStyle(color: AppColors.textTertiary, fontSize: 13),
            )
          : null,
      trailing: onTap != null
          ? const Icon(
              Icons.chevron_right,
              color: AppColors.textTertiary,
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
      tileColor: AppColors.background,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(_icon(mode), size: 20, color: AppColors.primary),
      ),
      title: const Text(
        'Apparence',
        style: TextStyle(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w500,
          fontSize: 15,
        ),
      ),
      subtitle: Text(
        _label(mode),
        style: const TextStyle(color: AppColors.textTertiary, fontSize: 13),
      ),
      trailing: const Icon(
        Icons.chevron_right,
        color: AppColors.textTertiary,
        size: 20,
      ),
      onTap: () async {
        final picked = await showModalBottomSheet<ThemeMode>(
          context: context,
          backgroundColor: AppColors.surface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (ctx) {
            Widget item(ThemeMode m) => RadioListTile<ThemeMode>(
                  activeColor: AppColors.primary,
                  value: m,
                  groupValue: mode, // ignore: deprecated_member_use
                  onChanged: (v) =>
                      Navigator.of(ctx).pop(v), // ignore: deprecated_member_use
                  title: Text(
                    _label(m),
                    style: const TextStyle(color: AppColors.textPrimary),
                  ),
                  secondary: Icon(_icon(m), color: AppColors.primary),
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
        if (picked != null) {
          await ref.read(themeModeProvider.notifier).setMode(picked);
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
  final controller = TextEditingController();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          final canDelete = controller.text.trim().toUpperCase() == 'SUPPRIMER';
          return AlertDialog(
            backgroundColor: AppColors.surface,
            title: const Text(
              'Supprimer le compte',
              style: TextStyle(color: AppColors.error),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Cette action supprimera définitivement votre compte, '
                  'votre collection, votre progression et toutes vos données. '
                  'Cette action est irréversible.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Tapez SUPPRIMER pour confirmer :',
                  style: TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 12,
                  ),
                ),
                TextField(
                  controller: controller,
                  autofocus: true,
                  textCapitalization: TextCapitalization.characters,
                  style: const TextStyle(color: AppColors.textPrimary),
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
                  backgroundColor: AppColors.error,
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

  if (confirmed != true || !context.mounted) return;

  var ok = await ref.read(authProvider.notifier).deleteAccount();
  if (!context.mounted) return;

  // Ask for a password only after the backend explicitly rejects the
  // current session as too old. Google accounts launch provider reauth
  // directly from the repository and never display a password prompt.
  if (!ok && ref.read(authProvider).error == 'Mot de passe requis.') {
    final passwordController = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Confirmer votre identité'),
        content: TextField(
          controller: passwordController,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Mot de passe actuel'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, passwordController.text),
            child: const Text('Continuer'),
          ),
        ],
      ),
    );
    passwordController.dispose();
    if (password == null || password.isEmpty || !context.mounted) return;
    ok = await ref.read(authProvider.notifier).deleteAccount(password: password);
    if (!context.mounted) return;
  }

  if (ok) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Compte supprimé.')),
    );
    context.go(AppConstants.routeLogin);
  } else {
    final message = ref.read(authProvider).error ?? 'La suppression du compte a échoué.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}

// ─── Backup (parité Kotlin onExportJson / share backup) ───────────────────

String _buildBackupJson(WidgetRef ref) {
  final user = ref.read(authProvider).user;
  final items = ref.read(collectionProvider).items;
  final theme = ref.read(themeModeProvider).name;
  final language = ref.read(languageProvider);
  final payload = {
    'app': 'collect-story',
    'version': AppConstants.version,
    'exportedAt': DateTime.now().toIso8601String(),
    'user': {'email': user?.email, 'displayName': user?.displayName},
    'preferences': {'themeMode': theme, 'language': language},
    'collection': [
      for (final i in items)
        {
          'contentId': i.contentId,
          'contentType': i.contentType,
          'title': i.title,
          'posterPath': i.posterPath,
          'rating': i.rating,
          'memoryTag': i.memoryTag,
          'review': i.review,
          'recommendations': i.recommendations,
          'isFavorite': i.isFavorite,
          'watchlist': i.watchlist,
          'isRewatched': i.isRewatched,
          'rewatchCount': i.rewatchCount,
          'quizCompleted': i.quizCompleted,
          'quizScore': i.quizScore,
          'addedAt': i.addedAt?.toIso8601String(),
          'watchedDate': i.watchedDate?.toIso8601String(),
        },
    ],
  };
  return const JsonEncoder.withIndent('  ').convert(payload);
}

Future<void> _shareBackup(BuildContext context, WidgetRef ref) async {
  try {
    final json = _buildBackupJson(ref);
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final file = XFile.fromData(
      utf8.encode(json),
      name: 'collect-story-backup-$stamp.json',
      mimeType: 'application/json',
    );
    final result = await SharePlus.instance.share(
      ShareParams(files: [file], subject: 'Sauvegarde Collect Story'),
    );
    if (context.mounted && result.status == ShareResultStatus.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sauvegarde JSON exportée avec succès.'),
        ),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec de l\'export : $e')),
      );
    }
  }
}

Future<void> _confirmResetPrefs(BuildContext context, WidgetRef ref) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text(
        'Réinitialiser les préférences ?',
        style: TextStyle(color: AppColors.textPrimary),
      ),
      content: const Text(
        'Thème, langue, notifications et confidentialité reviendront '
        'à leurs valeurs par défaut.',
        style: TextStyle(color: AppColors.textSecondary),
      ),
      actions: [
        TextButton(
          onPressed: () => ctx.pop(false),
          child: const Text('Annuler'),
        ),
        TextButton(
          onPressed: () => ctx.pop(true),
          child: const Text(
            'Réinitialiser',
            style: TextStyle(color: AppColors.error),
          ),
        ),
      ],
    ),
  );
  if (confirmed ?? false) {
    await ref.read(themeModeProvider.notifier).setMode(ThemeMode.dark);
    await ref.read(languageProvider.notifier).set('fr');
    final notifs = ref.read(notificationsProvider.notifier);
    await notifs.setPushEnabled(true);
    await notifs.setStreakReminder(true);
    await notifs.setBadgeUnlocked(true);
    await notifs.setRecommendations(false);
    final privacy = ref.read(privacyProvider.notifier);
    await privacy.setPrivateProfile(false);
    await privacy.setAnalytics(true);
    await privacy.setCrashReports(true);
    await privacy.setPersonalization(true);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Préférences réinitialisées.')),
      );
    }
  }
}

Future<void> _confirmClearSearchHistory(
  BuildContext context,
  WidgetRef ref,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text(
        'Historique de recherche',
        style: TextStyle(color: AppColors.textPrimary),
      ),
      content: const Text(
        'Effacer toutes vos recherches récentes ?',
        style: TextStyle(color: AppColors.textSecondary),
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
  if (confirmed == true) {
    ref.read(searchHistoryProvider.notifier).clear();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Historique de recherche effacé.')),
      );
    }
  }
}

class _VersionTile extends StatelessWidget {
  const _VersionTile();

  @override
  Widget build(BuildContext context) {
    return const ListTile(
      tileColor: AppColors.background,
      leading: SizedBox(
        width: 36,
        height: 36,
        child:
            Icon(Icons.info_outline, color: AppColors.textTertiary, size: 20),
      ),
      title: Text(
        'Collect Story',
        style: TextStyle(color: AppColors.textPrimary, fontSize: 15),
      ),
      subtitle: Text(
        'Version ${AppConstants.version}',
        style: TextStyle(color: AppColors.textTertiary, fontSize: 13),
      ),
    );
  }
}
