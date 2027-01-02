import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/profile_photo.dart';
import '../../../../presentation/providers/collection_provider.dart';
import '../../../../presentation/providers/gamification_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../gamification/presentation/models/progression_insights.dart';
import '../../../gamification/presentation/providers/quiz_catalog_provider.dart';
import '../../../premium/presentation/providers/premium_provider.dart';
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
    final premium = ref.watch(premiumStatusProvider);

    final quizCatalog = ref.watch(quizCatalogProvider).valueOrNull;
    final insights = ProgressionInsights.from(
      items: cState.items,
      confirmedQuizAttempts:
          quizCatalog?.attemptsComplete == true ? quizCatalog!.attempts : null,
      availableQuizCount: quizCatalog?.quizzesComplete == true
          ? quizCatalog!.quizzes.length
          : null,
      gamificationState: gState,
      allBadges: gState.allBadges,
      unlockedBadges: gState.unlockedBadges,
      displayName: user?.displayName,
    );

    final displayName = user?.displayName ?? 'Novice Cinéphile';
    final levelTitle = gState.hasConfirmedStats && gState.levelTitle.isNotEmpty
        ? gState.levelTitle
        : user?.levelTitle.isNotEmpty == true
            ? user!.levelTitle
            : _titleForLevel(insights.currentLevel);

    return Scaffold(
      backgroundColor: context.palette.background,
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
                    Expanded(
                        child: Text(
                      'Profil',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.4,
                        color: context.palette.textPrimary,
                      ),
                    ),),
                    IconButton(
                      tooltip: 'Paramètres',
                      onPressed: () => context.push(AppConstants.routeSettings),
                      icon: Icon(
                        Icons.settings_outlined,
                        color: context.palette.textPrimary,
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
                          Text(
                            displayName,
                            style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: context.palette.textPrimary,),
                          ),
                          if (premium.active || isPrivate)
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                if (premium.active)
                                  _TagChip('PRO',
                                      background: context.palette.accentGold,
                                      foreground: Colors.white,),
                                if (isPrivate)
                                  _TagChip('PRIVÉ · LOCAL',
                                      background:
                                          context.palette.surfaceVariant,
                                      foreground:
                                          context.palette.textSecondary,),
                              ],
                            ),
                          if ((user?.email ?? '').isNotEmpty)
                            Text(
                              user!.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: context.palette.textSecondary,
                              ),
                            ),
                          const SizedBox(height: 4),
                          Text(
                            'Niveau ${insights.currentLevel}  •  $levelTitle',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: context.palette.textTertiary,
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

          if (gState.error != null)
            TextButton.icon(
              onPressed: () =>
                  ref.read(gamificationProvider.notifier).refresh(),
              icon: const Icon(Icons.refresh),
              label: const Text('Progression non actualisée. Réessayer'),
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
                  _SummaryMetric(insights.totalTimeText, 'Durée films'),
                ],
              ),
            ),
          ),

          // 3. Carte Premium
          if (!premium.active)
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
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              premium.reported
                                  ? 'Premium non confirmé'
                                  : 'Collect Story Premium',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: context.palette.accentGold,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Découvrez le projet Premium. Achats non disponibles.',
                              style: TextStyle(
                                fontSize: 12,
                                color: context.palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Icon(
                        Icons.arrow_forward_ios,
                        size: 14,
                        color: context.palette.textTertiary,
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
                  ? Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                        'Aucune activité récente. Ajoute une œuvre pour '
                        'commencer.',
                        style: TextStyle(
                          fontSize: 13,
                          color: context.palette.textSecondary,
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
                          if (i < insights.recentActivities.take(5).length - 1)
                            Divider(
                              height: 0.5,
                              thickness: 0.5,
                              color: context.palette.surfaceVariant,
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
                    onTap: () =>
                        context.push(AppConstants.routeSettingsNotifications),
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
            child: OutlinedButton(
              onPressed: () => _confirmLogout(context, ref),
              style: OutlinedButton.styleFrom(
                foregroundColor: context.palette.error,
                minimumSize: const Size(48, 48),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                side: BorderSide(color: context.palette.surfaceVariant),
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
        backgroundColor: context.palette.surface,
        title: Text(
          'À propos de Collect Story',
          style: TextStyle(color: context.palette.textPrimary),
        ),
        content: Text(
          'Collect Story\n\nVotre journal de bord cinéphile : collectionnez, '
          'souvenez-vous, progressez.',
          style: TextStyle(color: context.palette.textSecondary, fontSize: 13),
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
        backgroundColor: context.palette.surface,
        title: Text(
          'Déconnexion',
          style: TextStyle(color: context.palette.textPrimary),
        ),
        content: Text(
          'Souhaites-tu vraiment te déconnecter ?',
          style: TextStyle(color: context.palette.textSecondary),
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
            child: Text(
              'Se déconnecter',
              style: TextStyle(color: context.palette.error),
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
    final safePhoto = safeProfilePhotoUrl(photoUrl);
    final hasPhoto = safePhoto != null;
    return Container(
      width: 68,
      height: 68,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: context.palette.surfaceVariant,
        border: Border.all(color: context.palette.surfaceVariant, width: 0.75),
        image: hasPhoto
            ? DecorationImage(
                image: NetworkImage(safePhoto),
                fit: BoxFit.cover,
              )
            : null,
      ),
      alignment: Alignment.center,
      child: hasPhoto
          ? null
          : Text(
              initial,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: context.palette.textPrimary,
              ),
            ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip(
    this.label, {
    required this.background,
    required this.foreground,
  });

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
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(8),
          border:
              Border.all(color: context.palette.surfaceVariant, width: 0.75),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: context.palette.textPrimary,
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
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                '${insights.totalXp} XP',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: context.palette.textPrimary,
                ),
              ),
              Text(
                'Série ${insights.currentStreak} j',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: context.palette.textSecondary,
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
              color: context.palette.primary,
              backgroundColor: context.palette.surfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Encore ${insights.xpToNextLevel} XP avant le niveau '
              '${insights.currentLevel + 1}',
              style: TextStyle(
                fontSize: 11,
                color: context.palette.textTertiary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.child,
    this.actionLabel,
    this.onAction,
  });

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
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: context.palette.textPrimary,
                ),
              ),
              if (actionLabel != null)
                TextButton(
                  onPressed: onAction,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(48, 48),
                  ),
                  child: Text(
                    actionLabel!,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.palette.textSecondary,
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
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.surfaceVariant, width: 0.75),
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
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: context.palette.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: context.palette.textTertiary,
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
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.palette.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: context.palette.textPrimary,
                  ),
                ),
                Text(
                  event.subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: context.palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(date,
                    style: TextStyle(
                        fontSize: 11, color: context.palette.textTertiary,),),
              ],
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
            Expanded(
                child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                color: context.palette.textPrimary,
              ),
            ),),
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right,
              size: 18,
              color: context.palette.textTertiary,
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
    return Divider(
      height: 0.5,
      thickness: 0.5,
      color: context.palette.surfaceVariant,
    );
  }
}
