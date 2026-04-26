import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../features/auth/presentation/providers/auth_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final user = authState.user;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: const Text('Paramètres',
            style: TextStyle(color: AppColors.textPrimary),),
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
              onTap: () => context.push(AppConstants.routeProfile),
            ),
          ],
          const _SectionHeader('Application'),
          _SettingsTile(
            icon: Icons.notifications_outlined,
            title: 'Notifications',
            subtitle: 'Gérer vos alertes',
            onTap: () {},
          ),
          _SettingsTile(
            icon: Icons.security_outlined,
            title: 'Confidentialité',
            subtitle: 'Données et permissions',
            onTap: () {},
          ),
          _SettingsTile(
            icon: Icons.language_outlined,
            title: 'Langue',
            subtitle: 'Français',
            onTap: () {},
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
                  title: const Text('Déconnexion',
                      style: TextStyle(color: AppColors.textPrimary),),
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
                      child: const Text('Déconnexion',
                          style: TextStyle(color: AppColors.error),),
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
          ? Text(subtitle!,
              style:
                  const TextStyle(color: AppColors.textTertiary, fontSize: 13),)
          : null,
      trailing: onTap != null
          ? const Icon(Icons.chevron_right,
              color: AppColors.textTertiary, size: 20,)
          : null,
      onTap: onTap,
    );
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
      title: Text('Collect Story',
          style: TextStyle(color: AppColors.textPrimary, fontSize: 15),),
      subtitle: Text('Version ${AppConstants.version}',
          style: TextStyle(color: AppColors.textTertiary, fontSize: 13),),
    );
  }
}
