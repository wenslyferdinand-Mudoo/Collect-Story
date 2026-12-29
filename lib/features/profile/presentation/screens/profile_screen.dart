import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../gamification/presentation/models/progression_insights.dart';
import '../../../../presentation/providers/collection_provider.dart';
import '../../../../presentation/providers/gamification_provider.dart';
import 'sub/privacy_settings_screen.dart';

/// Parité Kotlin `ProfileScreen` : identité, XP, résumé, premium,
/// activité récente réelle, menu compte et déconnexion confirmée.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final cState = ref.watch(collectionProvider);
    final gState = ref.watch(gamificationProvider);
    final isPrivate = ref.watch(privacyProvider).privateProfile;

    final insights = ProgressionInsights.from(
      items: cState.items,
      gamificationState: gState,
      allBadges: gState.allBadges,
      unlockedBadges: gState.unlockedBadges,
      displayName: user?.displayName,
    );

    final displayName = user?.displayName ?? 'Novice Cinéphile';
    final levelTitle = user?.levelTitle.isNotEmpty == true
        ? user!.levelTitle
        : _titleForLevel(insights.currentLevel);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          // 1. En-tête identité
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              MediaQuery.of(context).padding.top + 10,
              16,
              10,
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Profil',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.4,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Paramètres',
                      onPressed: () =>
                          context.push(AppConstants.routeSettings),
                      icon: const Icon(
                        Icons.settings_outlined,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _Avatar(
                      photoUrl: user?.photoUrl,
                      initial: displayName.isNotEmpty
                          ? displayName[0].toUpperCase()
                          : 'C',
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              if (user?.isPremium == true) ...[
                                const SizedBox(width: 8),
                                _TagChip(
                                  'PRO',
                                  background: AppColors.accentGold,
                                  foreground: Colors.white,
                                ),
                              ],
                              if (isPrivate) ...[
                                const SizedBox(width: 8),
                                const _TagChip(
                                  'PRIVÉ',
                                  background: AppColors.surfaceVariant,
                                  foreground: AppColors.textSecondary,
                                ),
                              ],
                            ],
                          ),
                          if ((user?.email ?? '').isNotEmpty)
                            Text(
                              user!.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          const SizedBox(height: 4),
                          Text(
                            'Niveau ${insights.currentLevel}  •  $levelTitle',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _FlatButton(
                  label: 'Modifier le profil',
                  onTap: () => context.push(AppConstants.routeEditProfile),
                ),
                const SizedBox(height: 14),
                _XpCard(insights: insights),
              ],
            ),
          ),

          // 2. En résumé
          _Section(
            title: 'En résumé',
            actionLabel: 'Tableau de bord',
            onAction: () => context.push(AppConstants.routeDashboard),
            child: _FlatBlock(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _SummaryMetric('${insights.totalItems}', 'Œuvres'),
                  _SummaryMetric(
                    '${insights.unlockedBadges.length}',
                    'Badges',
                  ),
                  _SummaryMetric(insights.totalTimeText, 'Temps vu'),
                ],
              ),
            ),
          ),

          // 3. Carte Premium
          if (user?.isPremium != true)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => context.push(AppConstants.routePremium),
                child: _FlatBlock(
                  child: Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Collect Story Premium',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: AppColors.accentGold,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Collection illimitée, statistiques avancées '
                              'et badges exclusifs.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Icon(
                        Icons.arrow_forward_ios,
                        size: 14,
                        color: AppColors.textTertiary,
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // 4. Activité récente
          _Section(
            title: 'Activité récente',
            child: _FlatBlock(
              padding: EdgeInsets.zero,
              child: insights.recentActivities.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                        'Aucune activité récente. Ajoute une œuvre pour '
                        'commencer.',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        for (var i = 0;
                            i < insights.recentActivities.take(5).length;
                            i++) ...[
                          _ActivityRow(
                            event: insights.recentActivities[i],
                          ),
                          if (i <
                              insights.recentActivities
                                      .take(5)
                                      .length -
                                  1)
                            const Divider(
                              height: 0.5,
                              thickness: 0.5,
                              color: AppColors.surfaceVariant,
                            ),
                        ],
                      ],
                    ),
            ),
          ),

          // 5. Compte & Préférences
          _Section(
            title: 'Compte & Préférences',
            child: _FlatBlock(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _MenuRow(
                    'Tableau de bord détaillé',
                    onTap: () => context.push(AppConstants.routeDashboard),
                  ),
                  const _RowDivider(),
                  _MenuRow(
                    'Notifications',
                    onTap: () => context
                        .push(AppConstants.routeSettingsNotifications),
                  ),
                  const _RowDivider(),
                  _MenuRow(
                    'Confidentialité',
                    onTap: () =>
                        context.push(AppConstants.routeSettingsPrivacy),
                  ),
                  const _RowDivider(),
                  _MenuRow(
                    'Aide & Support',
                    onTap: () => context.push(AppConstants.routeSettings),
                  ),
                  const _RowDivider(),
                  _MenuRow(
                    'À propos',
                    onTap: () => _showAbout(context),
                  ),
                ],
              ),
            ),
          ),

          // 6. Déconnexion
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
            child: SizedBox(
              height: 48,
              child: OutlinedButton(
                onPressed: () => _confirmLogout(context, ref),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: const BorderSide(color: AppColors.surfaceVariant),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'Se déconnecter',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _titleForLevel(int level) {
    final titles = AppConstants.levelTitles.entries
        .where((e) => level >= e.key)
        .toList()
      ..sort((a, b) => b.key.compareTo(a.key));
    return titles.isEmpty ? 'Beginner Watcher' : titles.first.value;
  }

  void _showAbout(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          'À propos de Collect Story',
          style: TextStyle(color: AppColors.textPrimary),
        ),
        content: const Text(
          'Collect Story\n\nVotre journal de bord cinéphile : collectionnez, '
          'souvenez-vous, progressez.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  void _confirmLogout(BuildContext context, WidgetRef ref) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          'Déconnexion',
          style: TextStyle(color: AppColors.textPrimary),
        ),
        content: const Text(
          'Souhaites-tu vraiment te déconnecter ?',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await ref.read(authProvider.notifier).signOut();
              if (context.mounted) {
                context.go(AppConstants.routeLogin);
              }
            },
            child: const Text(
              'Se déconnecter',
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({this.photoUrl, required this.initial});

  final String? photoUrl;
  final String initial;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = photoUrl != null && photoUrl!.isNotEmpty;
    return Container(
      width: 68,
      height: 68,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.surfaceVariant,
        border: Border.all(color: AppColors.surfaceVariant, width: 0.75),
        image: hasPhoto
            ? DecorationImage(
                image: NetworkImage(photoUrl!),
                fit: BoxFit.cover,
              )
            : null,
      ),
      alignment: Alignment.center,
      child: hasPhoto
          ? null
          : Text(
              initial,
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip(this.label, {required this.background, required this.foreground});

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: foreground,
        ),
      ),
    );
  }
}

class _FlatButton extends StatelessWidget {
  const _FlatButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.surfaceVariant, width: 0.75),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _XpCard extends StatelessWidget {
  const _XpCard({required this.insights});

  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    return _FlatBlock(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${insights.totalXp} XP',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                'Série ${insights.currentStreak} j',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: insights.levelProgress.clamp(0.0, 1.0),
              minHeight: 4,
              color: AppColors.primary,
              backgroundColor: AppColors.surfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Encore ${insights.xpToNextLevel} XP avant le niveau '
              '${insights.currentLevel + 1}',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textTertiary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.actionLabel, this.onAction});

  final String title;
  final Widget child;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              if (actionLabel != null)
                TextButton(
                  onPressed: onAction,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    actionLabel!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _FlatBlock extends StatelessWidget {
  const _FlatBlock({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.surfaceVariant, width: 0.75),
      ),
      child: child,
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric(this.value, this.label);

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.event});

  final ActivityEvent event;

  @override
  Widget build(BuildContext context) {
    final date = DateFormat('dd MMM • HH:mm', 'fr').format(event.date);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  event.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            date,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.label, {required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textPrimary,
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: 18,
              color: AppColors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) {
    return const Divider(
      height: 0.5,
      thickness: 0.5,
      color: AppColors.surfaceVariant,
    );
  }
}
