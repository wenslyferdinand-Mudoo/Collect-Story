import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/xp_pill.dart';
import '../../../../domain/entities/badge_entity.dart';
import '../../../../domain/entities/collection_item_entity.dart';
import '../../../../presentation/providers/collection_provider.dart';
import '../../../../presentation/providers/gamification_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../models/progression_insights.dart';
import '../providers/quiz_catalog_provider.dart';

class GamificationScreen extends ConsumerStatefulWidget {
  const GamificationScreen({super.key});

  @override
  ConsumerState<GamificationScreen> createState() => _GamificationScreenState();
}

class _GamificationScreenState extends ConsumerState<GamificationScreen> {
  _ProgressionTab _tab = _ProgressionTab.overview;
  String _badgeFilter = 'Tous';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!ref.read(gamificationProvider).isLoading) {
        ref.read(gamificationProvider.notifier).loadUserData();
      }
      ref.read(collectionProvider.notifier).initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    final gState = ref.watch(gamificationProvider);
    final cState = ref.watch(collectionProvider);
    final user = ref.watch(authProvider).user;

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

    return Scaffold(
      backgroundColor: context.palette.background,
      body: RefreshIndicator(
        color: context.palette.primary,
        onRefresh: () async {
          await ref.read(gamificationProvider.notifier).refresh();
          await ref.read(collectionProvider.notifier).refresh();
          await ref.read(quizCatalogProvider.notifier).refresh();
        },
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                context.palette.background,
                context.palette.backgroundSecondary,
                context.palette.backgroundTertiary,
              ],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 108),
              children: [
                _buildHeader(insights),
                if (gState.error != null)
                  TextButton.icon(
                    onPressed: () =>
                        ref.read(gamificationProvider.notifier).refresh(),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Progression non actualisée. Réessayer'),
                  )
                else if (gState.isLoading && !gState.hasConfirmedStats)
                  const LinearProgressIndicator(),
                if (!cState.hasCompleteSnapshot || cState.isStale)
                  TextButton.icon(
                    onPressed: cState.isLoading
                        ? null
                        : () => ref.read(collectionProvider.notifier).refresh(),
                    icon: const Icon(Icons.sync),
                    label: Text(cState.hasCompleteSnapshot
                        ? 'Dernières statistiques de collection confirmées. Actualiser'
                        : 'Collection partielle ou en attente. Actualiser',),
                  ),
                const SizedBox(height: 10),
                if (_tab == _ProgressionTab.overview &&
                    (cState.hasCompleteSnapshot || cState.items.isNotEmpty))
                  _IdentityHeader(insights: insights),
                if (_tab == _ProgressionTab.overview)
                  const SizedBox(height: 10),
                _ProgressionTabs(
                  value: _tab,
                  onChanged: (value) => setState(() => _tab = value),
                ),
                const SizedBox(height: 14),
                if (!cState.hasCompleteSnapshot &&
                    cState.items.isEmpty &&
                    _tab != _ProgressionTab.badges)
                  const Text('Statistiques de collection non confirmées.')
                else
                  ..._buildTabContent(insights),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(ProgressionInsights insights) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Ma Progression',
            style: TextStyle(
              color: context.palette.textPrimary,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              height: 1.0,
            ),
          ),
        ),
        if (_tab == _ProgressionTab.overview)
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: context.palette.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.palette.border),
            ),
            child: Icon(
              Icons.notifications_none,
              color: context.palette.textSecondary,
              size: 17,
            ),
          )
        else
          XpPill(xp: insights.totalXp),
      ],
    );
  }

  List<Widget> _buildTabContent(ProgressionInsights insights) {
    switch (_tab) {
      case _ProgressionTab.overview:
        return _buildOverview(insights);
      case _ProgressionTab.statistics:
        return _buildStatistics(insights);
      case _ProgressionTab.goals:
        return _buildGoals(insights);
      case _ProgressionTab.badges:
        return _buildBadges(insights);
      case _ProgressionTab.activity:
        return _buildActivity(insights);
    }
  }

  List<Widget> _buildOverview(ProgressionInsights i) {
    return [
      const _SectionTitle('Résumé de ma collection'),
      const SizedBox(height: 10),
      _OverviewStatsGrid(insights: i),
      const SizedBox(height: 16),
      _SectionTitle(
        'Évolution annuelle',
        actionLabel: 'Année ${DateTime.now().year}',
      ),
      _LineCard(values: i.monthlyCounts),
      const SizedBox(height: 16),
      const _SectionTitle('Objectifs personnels', actionLabel: 'Voir tout'),
      const SizedBox(height: 10),
      SizedBox(
        height:
            108 * math.max(1, MediaQuery.textScalerOf(context).scale(12) / 12),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: i.activeGoals.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, index) => _GoalMiniCard(goal: i.activeGoals[index]),
        ),
      ),
      const SizedBox(height: 16),
      _SectionTitle(
        'Collection Score',
        actionLabel: '${i.collectionScore}/100',
      ),
      _GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: i.collectionScore / 100,
                      minHeight: 9,
                      backgroundColor: context.palette.surfaceVariant,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        context.palette.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${i.collectionScore}%',
                  style: TextStyle(
                    color: context.palette.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              i.collectionScoreSummary,
              style: TextStyle(color: context.palette.textSecondary),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      const _SectionTitle('Suggestions personnelles', actionLabel: 'Voir tout'),
      ...i.aiRecommendations.map(
        (e) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: _AiRecommendationCard(rec: e),
        ),
      ),
    ];
  }

  List<Widget> _buildStatistics(ProgressionInsights i) {
    return [
      const _SectionTitle('Résumé général', actionLabel: 'Voir tout'),
      const SizedBox(height: 10),
      _StatisticsTopGrid(insights: i),
      const SizedBox(height: 16),
      _QuizStudioCard(insights: i),
      const SizedBox(height: 16),
      _AdaptivePair(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SectionTitle(
                'Évolution mensuelle',
                actionLabel: 'Année ${DateTime.now().year}',
              ),
              _LineCard(values: i.monthlyCounts),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionTitle('Titres par catégorie'),
              _DonutLegendCard(data: i.categoryPercents),
            ],
          ),
        ],
      ),
      const SizedBox(height: 16),
      const _SectionTitle('Répartition par année', actionLabel: 'Voir tout'),
      const SizedBox(height: 10),
      SizedBox(
        height:
            90 * math.max(1, MediaQuery.textScalerOf(context).scale(12) / 12),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: i.byYear.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, index) =>
              _YearCard(item: i.byYear[index], selected: index == 0),
        ),
      ),
      const SizedBox(height: 16),
      _AdaptivePair(
        children: [
          _BarsCard(title: 'Genres', data: i.topGenres),
          _BarsCard(title: 'Origines', data: i.topOrigins),
        ],
      ),
      const SizedBox(height: 16),
      const _SectionTitle('Heatmap activité', actionLabel: '12 semaines'),
      _HeatmapCard(weeks: i.activityHeatmap),
      const SizedBox(height: 16),
      const _SectionTitle('Activité par jour'),
      _WeekBarsCard(values: i.weekdayActivity),
    ];
  }

  List<Widget> _buildGoals(ProgressionInsights i) {
    return [
      const _SectionTitle('Mes objectifs', actionLabel: 'Voir tous'),
      const SizedBox(height: 10),
      _GoalsTopGrid(insights: i),
      const SizedBox(height: 16),
      const _SectionTitle('Objectifs en cours', actionLabel: 'Voir tout'),
      ...i.activeGoals.map(
        (goal) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: _GoalCard(goal: goal),
        ),
      ),
      const SizedBox(height: 16),
      const _SectionTitle('Objectifs terminés', actionLabel: 'Voir tous'),
      ...i.completedGoals.map(
        (goal) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: _GoalDoneCard(goal: goal),
        ),
      ),
      const SizedBox(height: 16),
      const _SectionTitle('Récompenses envisagées · non disponibles'),
      const SizedBox(height: 10),
      const _RewardShopRow(),
    ];
  }

  List<Widget> _buildBadges(ProgressionInsights i) {
    final unlockedIds = i.unlockedBadges.map((b) => b.id).toSet();
    final filtered = i.badges.where((badge) {
      final unlocked = unlockedIds.contains(badge.id);
      return switch (_badgeFilter) {
        'Débloqués' => unlocked,
        'En cours' => !unlocked && (i.progressForBadge(badge) ?? 0) > 0,
        'Rares+' => badge.rarity == BadgeRarity.rare ||
            badge.rarity == BadgeRarity.epic ||
            badge.rarity == BadgeRarity.legendary,
        _ => true,
      };
    }).toList();

    final recent = i.unlockedBadges
        .where((badge) => badge.unlockedAt != null)
        .toList()
      ..sort((a, b) => b.unlockedAt!.compareTo(a.unlockedAt!));
    return [
      _SectionTitle(
        'Aperçu des badges',
        actionLabel: 'Voir tous',
        onAction: () => context.push('/badges'),
      ),
      const SizedBox(height: 10),
      _BadgesTopGrid(insights: i),
      const SizedBox(height: 16),
      const _SectionTitle('Badges récents', actionLabel: 'Voir tout'),
      const SizedBox(height: 10),
      if (recent.isEmpty)
        _GlassCard(child: Text('Aucun succès daté confirmé.'))
      else
        SizedBox(
          height: 154 *
              math.max(1, MediaQuery.textScalerOf(context).scale(12) / 12),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: math.min(8, recent.length),
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, index) => _BadgeTile(
              badge: recent[index],
              unlocked: true,
            ),
          ),
        ),
      const SizedBox(height: 12),
      _BadgesFilterChips(
        value: _badgeFilter,
        onChanged: (chip) => setState(() => _badgeFilter = chip),
      ),
      const SizedBox(height: 12),
      _SectionTitle(
        'Tous les badges',
        actionLabel: 'Vue grille',
        onAction: () => context.push('/badges'),
      ),
      if (filtered.isEmpty)
        Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: Text(
              'Aucun badge dans ce filtre.',
              style:
                  TextStyle(color: context.palette.textTertiary, fontSize: 13),
            ),
          ),
        )
      else
        ...filtered.map(
          (badge) => Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _BadgeProgressCard(
              badge: badge,
              progress: i.progressForBadge(badge),
              unlocked: unlockedIds.contains(badge.id),
            ),
          ),
        ),
    ];
  }

  List<Widget> _buildActivity(ProgressionInsights i) {
    return [
      const _SectionTitle('Activité récente', actionLabel: 'Voir tout'),
      ...i.recentActivities.map(
        (event) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: _ActivityCard(event: event),
        ),
      ),
      const SizedBox(height: 14),
      const _SectionTitle('Répartition par genre', actionLabel: 'Voir tout'),
      _DonutLegendCard(data: i.genrePercents),
      const SizedBox(height: 14),
      const _SectionTitle('Durées des films renseignées'),
      const SizedBox(height: 10),
      _ActivityTimeGrid(insights: i),
      const SizedBox(height: 14),
      const _SectionTitle('Séries archivées'),
      const SizedBox(height: 10),
      _ArchivedSeriesRow(items: i.archivedSeries),
    ];
  }
}

enum _ProgressionTab { overview, statistics, goals, badges, activity }

class _ProgressionTabs extends StatelessWidget {
  const _ProgressionTabs({required this.value, required this.onChanged});
  final _ProgressionTab value;
  final ValueChanged<_ProgressionTab> onChanged;

  @override
  Widget build(BuildContext context) {
    final tabs = [
      (_ProgressionTab.overview, 'Aperçu'),
      (_ProgressionTab.statistics, 'Statistiques'),
      (_ProgressionTab.goals, 'Objectifs'),
      (_ProgressionTab.badges, 'Badges'),
      (_ProgressionTab.activity, 'Activité'),
    ];

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(10),
        border: context.palette.isDark
            ? Border.all(color: context.palette.border, width: 0.75)
            : null,
      ),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final tab in tabs)
            Semantics(
              button: true,
              selected: tab.$1 == value,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onChanged(tab.$1),
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  constraints:
                      const BoxConstraints(minHeight: 48, minWidth: 48),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  decoration: BoxDecoration(
                    color: tab.$1 == value
                        ? context.palette.ctaContainer
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    tab.$2,
                    style: TextStyle(
                      color: tab.$1 == value
                          ? context.palette.ctaContent
                          : context.palette.textSecondary,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.actionLabel, this.onAction});
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final label = actionLabel;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        Text(
          title,
          style: TextStyle(
            color: context.palette.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 16,
            height: 1.15,
          ),
        ),
        if (label != null && onAction != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: Text(label),
          ),
        if (label != null &&
            onAction == null &&
            !label.toLowerCase().startsWith('voir '))
          Text(
            label,
            style: TextStyle(
              color: context.palette.textSecondary,
              fontWeight: FontWeight.w600,
              fontSize: 12,
              height: 1.2,
            ),
          ),
      ],
    );
  }
}

class _GlassCard extends StatelessWidget {
  const _GlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(12),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _IdentityHeader extends StatelessWidget {
  const _IdentityHeader({required this.insights});

  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    final nextXp =
        NumberFormat.decimalPattern('fr_FR').format(insights.xpToNextLevel);

    return _GlassCard(
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: context.palette.surfaceVariant,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Icon(
                  Icons.person,
                  color: context.palette.textPrimary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      insights.username,
                      style: TextStyle(
                        color: context.palette.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Niveau ${insights.currentLevel}',
                      style: TextStyle(
                        color: context.palette.primary,
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              XpPill(xp: insights.totalXp),
              Text(
                'Prochain : $nextXp XP',
                style: TextStyle(
                  color: context.palette.textTertiary,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 4,
              value: insights.levelProgress,
              backgroundColor: context.palette.surfaceVariant,
              valueColor:
                  AlwaysStoppedAnimation<Color>(context.palette.primary),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdaptivePair extends StatelessWidget {
  const _AdaptivePair({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final large = MediaQuery.textScalerOf(context).scale(12) > 16;
          if (large || constraints.maxWidth < 340) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [children[0], const SizedBox(height: 10), children[1]],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: children[0]),
              const SizedBox(width: 10),
              Expanded(child: children[1]),
            ],
          );
        },
      );
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.maxColumns, required this.children});
  final int maxColumns;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
        final minWidth = 76 * math.max(1, scale);
        final columns = ((constraints.maxWidth + 8) / (minWidth + 8))
            .floor()
            .clamp(1, maxColumns);
        final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final child in children) SizedBox(width: width, child: child),
          ],
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    this.iconColor,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      padding: const EdgeInsets.all(9),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 76),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: iconColor ?? context.palette.primary),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                color: context.palette.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 18,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: context.palette.textTertiary,
                fontSize: 11,
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverviewStatsGrid extends StatelessWidget {
  const _OverviewStatsGrid({required this.insights});
  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    return _MetricGrid(
      maxColumns: 4,
      children: [
        _MetricCard(
          label: 'Films archivés',
          value: '${insights.movies}',
          icon: Icons.movie_creation_outlined,
        ),
        _MetricCard(
          label: 'Séries',
          value: '${insights.series}',
          icon: Icons.live_tv_outlined,
          iconColor: context.palette.statOrange,
        ),
        _MetricCard(
          label: 'Animes',
          value: '${insights.anime}',
          icon: Icons.animation_outlined,
          iconColor: context.palette.statSlate,
        ),
        _MetricCard(
          label: 'Mangas',
          value: '${insights.manga}',
          icon: Icons.menu_book_outlined,
          iconColor: context.palette.statGreen,
        ),
        _MetricCard(
          label: 'Comics',
          value: '${insights.comics}',
          icon: Icons.book_outlined,
          iconColor: context.palette.statPurple,
        ),
        _MetricCard(
          label: 'Durée films',
          value: insights.totalTimeText,
          icon: Icons.schedule,
          iconColor: context.palette.statBlue,
        ),
        if (insights.unknownWatchCount > 0)
          _MetricCard(
            label: 'État à préciser',
            value: '${insights.unknownWatchCount}',
            icon: Icons.help_outline,
            iconColor: context.palette.textSecondary,
          ),
        _MetricCard(
          label: 'Note catalogue',
          value: insights.avgRatingText,
          icon: Icons.star_border,
          iconColor: context.palette.accentGold,
        ),
        _MetricCard(
          label: 'Favoris',
          value: '${insights.favorites}',
          icon: Icons.favorite_border,
          iconColor: context.palette.statPink,
        ),
      ],
    );
  }
}

class _StatisticsTopGrid extends StatelessWidget {
  const _StatisticsTopGrid({required this.insights});
  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    return _MetricGrid(
      maxColumns: 5,
      children: [
        _MetricCard(
          label: 'Durée films',
          value: insights.totalTimeText,
          icon: Icons.access_time,
        ),
        _MetricCard(
          label: 'Jours actifs',
          value: '${insights.activeDays}',
          icon: Icons.calendar_today,
          iconColor: context.palette.statOrange,
        ),
        _MetricCard(
          label: 'Visionnés déclarés',
          value: '${insights.watchedCount}',
          icon: Icons.play_circle_outline,
          iconColor: context.palette.statGreen,
        ),
        _MetricCard(
          label: 'Note catalogue',
          value: insights.avgRatingText,
          icon: Icons.auto_graph,
          iconColor: context.palette.statPurple,
        ),
        _MetricCard(
          label: 'Favoris',
          value: '${insights.favorites}',
          icon: Icons.favorite_border,
          iconColor: context.palette.statPink,
        ),
      ],
    );
  }
}

class _GoalsTopGrid extends StatelessWidget {
  const _GoalsTopGrid({required this.insights});
  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    return _MetricGrid(
      maxColumns: 4,
      children: [
        _MetricCard(
          label: 'En cours',
          value: '${insights.activeGoals.length}',
          icon: Icons.gps_fixed,
          iconColor: context.palette.statPurple,
        ),
        _MetricCard(
          label: 'Terminés',
          value: '${insights.completedGoals.length}',
          icon: Icons.check_circle_outline,
          iconColor: context.palette.statGreen,
        ),
        _MetricCard(
          label: 'À confirmer',
          value:
              '${insights.activeGoals.where((goal) => !goal.isVerified).length}',
          icon: Icons.emoji_events_outlined,
          iconColor: context.palette.statBlue,
        ),
        _MetricCard(
          label: 'XP total',
          value: insights.totalXpText,
          icon: Icons.star_border,
          iconColor: context.palette.accentGold,
        ),
      ],
    );
  }
}

class _BadgesTopGrid extends StatelessWidget {
  const _BadgesTopGrid({required this.insights});
  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    return _MetricGrid(
      maxColumns: 4,
      children: [
        _MetricCard(
          label: 'Obtenus',
          value: '${insights.unlockedBadges.length}',
          icon: Icons.star_border,
          iconColor: context.palette.accentGold,
        ),
        _MetricCard(
          label: 'En cours',
          value: '${insights.inProgressBadges.length}',
          icon: Icons.workspace_premium_outlined,
          iconColor: context.palette.statPurple,
        ),
        _MetricCard(
          label: 'Rares',
          value: '${insights.rareCount}',
          icon: Icons.diamond_outlined,
          iconColor: context.palette.statBlue,
        ),
        _MetricCard(
          label: 'Légendaires',
          value: '${insights.legendaryCount}',
          icon: Icons.emoji_events_outlined,
          iconColor: context.palette.statRed,
        ),
      ],
    );
  }
}

class _ActivityTimeGrid extends StatelessWidget {
  const _ActivityTimeGrid({required this.insights});
  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    return _MetricGrid(
      maxColumns: 4,
      children: [
        _MetricCard(
          label: 'Total',
          value: insights.totalTimeText,
          icon: Icons.access_time,
        ),
        _MetricCard(
          label: 'Ce mois',
          value: insights.monthTimeText,
          icon: Icons.calendar_month,
          iconColor: context.palette.statOrange,
        ),
        _MetricCard(
          label: 'Semaine',
          value: insights.weekTimeText,
          icon: Icons.insights,
          iconColor: context.palette.statGreen,
        ),
        _MetricCard(
          label: 'Aujourd\'hui',
          value: insights.todayTimeText,
          icon: Icons.timer_outlined,
          iconColor: context.palette.statPurple,
        ),
      ],
    );
  }
}

class _LineCard extends StatelessWidget {
  const _LineCard({required this.values});
  final List<int> values;

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      child: SizedBox(
        height: 180,
        child: CustomPaint(
          painter: _LineChartPainter(
            values,
            context.palette.primary,
            context.palette.border,
            context.palette.textPrimary,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _LineChartPainter extends CustomPainter {
  _LineChartPainter(this.values, this.accent, this.gridColor, this.ringColor);

  final List<int> values;
  final Color accent;
  final Color gridColor;
  final Color ringColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty || values.length < 2) return;

    final maxValue =
        values.reduce(math.max).toDouble().clamp(1, double.infinity);
    final stepX = size.width / (values.length - 1);
    final points = List.generate(values.length, (index) {
      final x = stepX * index;
      final y = size.height - ((values[index] / maxValue) * (size.height - 16));
      return Offset(x, y);
    });

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i < 5; i++) {
      final y = i * (size.height / 4);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final area = Path()..moveTo(points.first.dx, size.height);
    for (final point in points) {
      area.lineTo(point.dx, point.dy);
    }
    area
      ..lineTo(points.last.dx, size.height)
      ..close();

    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.withValues(alpha: 0.4),
            accent.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    final linePaint = Paint()
      ..color = accent
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke;

    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      line.lineTo(points[i].dx, points[i].dy);
    }
    canvas.drawPath(line, linePaint);

    final ring = Paint()..color = ringColor;
    final red = Paint()..color = accent;
    for (final point in points) {
      canvas
        ..drawCircle(point, 3.2, ring)
        ..drawCircle(point, 2.3, red);
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.accent != accent ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.ringColor != ringColor;
  }
}

class _DonutLegendCard extends StatelessWidget {
  const _DonutLegendCard({required this.data});
  final List<RankValue> data;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette.chartPalette;
    return _GlassCard(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 96,
            height: 96,
            child: CustomPaint(
              painter: _DonutPainter(
                data.map((e) => e.value).toList(growable: false),
                colors,
                context.palette.surfaceVariant,
              ),
              child: const SizedBox.expand(),
            ),
          ),
          const SizedBox(height: 10),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(data.length, (index) {
              final value = data[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: colors[index % colors.length],
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        value.label,
                        style: TextStyle(
                          color: context.palette.textSecondary,
                          fontSize: 11,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '${value.value.round()}%',
                      style: TextStyle(
                        color: context.palette.textTertiary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.values, this.colors, this.trackColor);
  final List<double> values;
  final List<Color> colors;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: math.min(size.width, size.height) / 2.6,
    );

    final total = values.fold<double>(0, (sum, value) => sum + value);
    if (total <= 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 20
          ..color = trackColor,
      );
      return;
    }

    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = (values[i] / total) * (2 * math.pi);
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 20
          ..color = colors[i % colors.length],
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.colors != colors ||
        oldDelegate.trackColor != trackColor;
  }
}

class _YearCard extends StatelessWidget {
  const _YearCard({required this.item, required this.selected});
  final YearCount item;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: math.min(
        MediaQuery.sizeOf(context).width - 32,
        96 * math.max(1, MediaQuery.textScalerOf(context).scale(12) / 12),
      ),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected ? context.palette.primary : context.palette.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${item.year}',
            style: TextStyle(
              color: context.palette.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${item.count} contenus',
            style:
                TextStyle(color: context.palette.textSecondary, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _BarsCard extends StatelessWidget {
  const _BarsCard({required this.title, required this.data});
  final String title;
  final List<RankValue> data;

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: context.palette.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          ...data.take(5).map((entry) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.label,
                          style: TextStyle(
                            color: context.palette.textSecondary,
                            fontSize: 12,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        entry.value.toStringAsFixed(0),
                        style: TextStyle(
                          color: context.palette.textTertiary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      minHeight: 6,
                      value: (entry.value /
                              math.max(
                                1,
                                data.fold<double>(
                                  0,
                                  (max, entry) => math.max(max, entry.value),
                                ),
                              ))
                          .clamp(0.0, 1.0),
                      backgroundColor: context.palette.surfaceVariant,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        context.palette.primary,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _WeekBarsCard extends StatelessWidget {
  const _WeekBarsCard({required this.values});
  final List<int> values;

  @override
  Widget build(BuildContext context) {
    final maxValue = values.isEmpty ? 1 : math.max(1, values.reduce(math.max));
    const dayLabels = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

    return _GlassCard(
      child: SizedBox(
        height: 120,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: List.generate(values.length, (index) {
            final value = values[index];
            final ratio = value / maxValue;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      height: 70 * ratio + 8,
                      decoration: BoxDecoration(
                        color: context.palette.primary,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      dayLabels[index],
                      style: TextStyle(
                        color: context.palette.textTertiary,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _HeatmapCard extends StatelessWidget {
  const _HeatmapCard({required this.weeks});
  final List<List<int>> weeks;

  @override
  Widget build(BuildContext context) {
    final heatmapColors = context.palette.heatmapPalette;
    return _GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 86,
            child: Row(
              children: weeks
                  .map(
                    (week) => Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1.5),
                        child: Column(
                          children: week
                              .map(
                                (intensity) => Expanded(
                                  child: Container(
                                    margin:
                                        const EdgeInsets.symmetric(vertical: 1),
                                    decoration: BoxDecoration(
                                      color:
                                          heatmapColors[intensity.clamp(0, 4)],
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),
                              )
                              .toList(growable: false),
                        ),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Faible → Forte activité',
            style: TextStyle(color: context.palette.textTertiary, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _GoalMiniCard extends StatelessWidget {
  const _GoalMiniCard({required this.goal});
  final GoalProgress goal;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: math.min(
        MediaQuery.sizeOf(context).width - 32,
        230 * math.max(1, MediaQuery.textScalerOf(context).scale(12) / 12),
      ),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            goal.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: context.palette.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            goal.isVerified
                ? '${goal.current}/${goal.target} • ${goal.periodLabel}'
                : 'Progression non actualisée',
            style:
                TextStyle(color: context.palette.textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 6,
              value: goal.progress,
              backgroundColor: context.palette.surfaceVariant,
              valueColor:
                  AlwaysStoppedAnimation<Color>(context.palette.primary),
            ),
          ),
        ],
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.goal});
  final GoalProgress goal;

  Color _goalColor(BuildContext context, String title) {
    final p = context.palette;
    final lower = title.toLowerCase();
    if (lower.contains('anime')) return p.statOrange;
    if (lower.contains('manga')) return p.statGreen;
    if (lower.contains('série')) return p.statBlue;
    if (lower.contains('note')) return p.statPurple;
    return p.primary;
  }

  IconData _goalIcon(String title) {
    final lower = title.toLowerCase();
    if (lower.contains('anime')) return Icons.tv_outlined;
    if (lower.contains('manga')) return Icons.menu_book_outlined;
    if (lower.contains('série')) return Icons.calendar_today_outlined;
    if (lower.contains('note')) return Icons.star_outline;
    return Icons.movie_creation_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final accent = _goalColor(context, goal.title);

    return _GlassCard(
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(_goalIcon(goal.title), color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  goal.title,
                  style: TextStyle(
                    color: context.palette.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  goal.isVerified
                      ? '${goal.current}/${goal.target} • ${goal.periodLabel}'
                      : 'Progression non actualisée',
                  style: TextStyle(
                    color: context.palette.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    minHeight: 6,
                    value: goal.progress,
                    backgroundColor: context.palette.surfaceVariant,
                    valueColor: AlwaysStoppedAnimation<Color>(accent),
                  ),
                ),
              ],
            ),
          ),
          if (goal.rewardXp != null) ...[
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'Récompense',
                  style: TextStyle(
                    color: context.palette.textTertiary,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '★ ${goal.rewardXp} XP',
                  style: TextStyle(
                    color: context.palette.accentGold,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _GoalDoneCard extends StatelessWidget {
  const _GoalDoneCard({required this.goal});
  final GoalProgress goal;

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      child: Row(
        children: [
          Icon(Icons.check_circle, color: context.palette.accentGreen),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              goal.rewardXp == null
                  ? goal.title
                  : '${goal.title} • +${goal.rewardXp} XP',
              style: TextStyle(
                color: context.palette.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            'Terminé',
            style: TextStyle(
              color: context.palette.accentGreen.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
  }
}

class _RewardShopRow extends StatelessWidget {
  const _RewardShopRow();

  static const _items = [
    (Icons.emoji_events_outlined, 'Titre exclusif', 'Maître Cinéphile'),
    (Icons.account_circle_outlined, 'Cadre de profil', 'Édition Otaku'),
    (Icons.palette_outlined, 'Thème d’app', 'Rouge Sombre'),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height:
          138 * math.max(1, MediaQuery.textScalerOf(context).scale(12) / 12),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, index) {
          final item = _items[index];
          return Container(
            width: math.min(
              MediaQuery.sizeOf(context).width - 32,
              150 *
                  math.max(
                    1,
                    MediaQuery.textScalerOf(context).scale(12) / 12,
                  ),
            ),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.palette.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(item.$1, color: context.palette.textSecondary, size: 22),
                const SizedBox(height: 6),
                Text(
                  item.$2,
                  style: TextStyle(
                    color: context.palette.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.$3,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.palette.textSecondary,
                    fontSize: 11,
                  ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: context.palette.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: context.palette.border),
                  ),
                  child: Text(
                    'Concept',
                    style: TextStyle(
                      color: context.palette.accentGold,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({required this.badge, required this.unlocked});

  final BadgeEntity badge;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: math.min(
        MediaQuery.sizeOf(context).width - 32,
        130 * math.max(1, MediaQuery.textScalerOf(context).scale(12) / 12),
      ),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: unlocked ? context.palette.primary : context.palette.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            unlocked
                ? Icons.workspace_premium_rounded
                : Icons.workspace_premium_outlined,
            color: unlocked
                ? context.palette.primary
                : context.palette.textTertiary,
          ),
          const SizedBox(height: 8),
          Text(
            badge.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: context.palette.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            badge.rarity.displayName,
            style:
                TextStyle(color: context.palette.textSecondary, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

/// Filtres de badges fonctionnels — réf. Kotlin `BadgeFilter`
/// (Tous / Débloqués / En cours / Rares+).
class _BadgesFilterChips extends StatelessWidget {
  const _BadgesFilterChips({
    required this.value,
    required this.onChanged,
  });

  final String value;
  final ValueChanged<String> onChanged;

  static const chips = ['Tous', 'Débloqués', 'En cours', 'Rares+'];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48 * math.max(1, MediaQuery.textScalerOf(context).scale(12) / 12),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, index) {
          final chip = chips[index];
          final selected = chip == value;
          return GestureDetector(
            onTap: () => onChanged(chip),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              decoration: BoxDecoration(
                color: selected
                    ? context.palette.primary.withValues(alpha: 0.16)
                    : context.palette.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: selected
                      ? context.palette.primary
                      : context.palette.border,
                ),
              ),
              child: Text(
                chip,
                style: TextStyle(
                  color: selected
                      ? context.palette.primary
                      : context.palette.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BadgeProgressCard extends StatelessWidget {
  const _BadgeProgressCard({
    required this.badge,
    required this.progress,
    required this.unlocked,
  });

  final BadgeEntity badge;
  final double? progress;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      child: Row(
        children: [
          Icon(
            unlocked ? Icons.verified : Icons.workspace_premium_outlined,
            color: unlocked
                ? context.palette.accentGreen
                : context.palette.textSecondary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  badge.name,
                  style: TextStyle(
                    color: context.palette.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  badge.description,
                  style: TextStyle(
                    color: context.palette.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 6),
                if (progress != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      minHeight: 6,
                      value: progress,
                      backgroundColor: context.palette.surfaceVariant,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        unlocked
                            ? context.palette.accentGreen
                            : context.palette.primary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              progress == null
                  ? 'Non confirmé'
                  : '${(progress! * 100).round()}%',
              style:
                  TextStyle(color: context.palette.textTertiary, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}

class _AiRecommendationCard extends StatelessWidget {
  const _AiRecommendationCard({required this.rec});
  final AiRecommendation rec;

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: context.palette.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.psychology_alt_outlined,
              color: context.palette.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rec.title,
                  style: TextStyle(
                    color: context.palette.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  rec.description,
                  style: TextStyle(
                    color: context.palette.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(rec.priority, style: TextStyle(color: context.palette.primary)),
        ],
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({required this.event});

  final ActivityEvent event;

  String _timeAgo(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inHours < 24) {
      return 'Il y a ${math.max(1, diff.inHours)}h';
    }
    return 'Il y a ${diff.inDays}j';
  }

  (Color, IconData) _accentForSubtitle(BuildContext context, String subtitle) {
    final p = context.palette;
    final value = subtitle.toLowerCase();
    if (value.contains('review') || value.contains('comment')) {
      return (p.statOrange, Icons.chat_bubble_outline);
    }
    if (value.contains('termin')) {
      return (p.statGreen, Icons.check);
    }
    if (value.contains('favoris')) {
      return (p.statPurple, Icons.favorite_outline);
    }
    if (value.contains('liste')) {
      return (p.statBlue, Icons.add);
    }
    return (p.primary, Icons.play_arrow);
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accentForSubtitle(context, event.subtitle);

    return _GlassCard(
      child: Row(
        children: [
          Container(
            width: 42,
            height: 60,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  context.palette.surfaceVariant,
                  context.palette.surface,
                ],
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              event.title.isNotEmpty ? event.title[0].toUpperCase() : '•',
              style: TextStyle(
                color: context.palette.textPrimary,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: accent.$1, width: 1.4),
            ),
            child: Icon(accent.$2, color: accent.$1, size: 16),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  style: TextStyle(
                    color: context.palette.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  event.subtitle,
                  style: TextStyle(
                    color: context.palette.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _timeAgo(event.date),
                  style: TextStyle(
                    color: context.palette.textTertiary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ArchivedSeriesRow extends StatelessWidget {
  const _ArchivedSeriesRow({required this.items});
  final List<CollectionItemEntity> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return _GlassCard(
        child: Text(
          'Aucune série archivée pour le moment.',
          style: TextStyle(color: context.palette.textSecondary),
        ),
      );
    }

    return SizedBox(
      height:
          122 * math.max(1, MediaQuery.textScalerOf(context).scale(12) / 12),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, index) {
          final item = items[index];

          return Container(
            width: math.min(
              MediaQuery.sizeOf(context).width - 32,
              186 *
                  math.max(
                    1,
                    MediaQuery.textScalerOf(context).scale(12) / 12,
                  ),
            ),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: context.palette.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 26,
                      height: 36,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            context.palette.surfaceVariant,
                            context.palette.surface,
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title.isNotEmpty
                                ? item.title
                                : item.content?.title ??
                                    'Série #${item.contentId}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.palette.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.content?.episodeCount != null
                                ? '${item.content!.episodeCount} épisodes au catalogue'
                                : 'Épisodes non renseignés',
                            style: TextStyle(
                              color: context.palette.textSecondary,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  'Progression non renseignée',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: context.palette.textTertiary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Entrée vers le Quiz Studio — réf. Kotlin `QuizAnalyticsCard`.
class _QuizStudioCard extends StatelessWidget {
  const _QuizStudioCard({required this.insights});

  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    final i = insights;
    return _GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.quiz_outlined,
                color: context.palette.accentPurple,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Quiz Studio',
                  style: TextStyle(
                    color: context.palette.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Flexible(
                child: Text(
                  !i.quizHistoryConfirmed
                      ? 'Historique non actualisé'
                      : i.quizAttemptsCount == 0
                          ? (i.availableQuizCount == null
                              ? 'Catalogue non actualisé'
                              : '${i.availableQuizCount} quiz au catalogue')
                          : '${i.quizAttemptsCount} terminés • Précision ${i.quizAverageScore}%',
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    color: context.palette.textTertiary,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _QuizMetric(
                  label: 'Joués',
                  value:
                      i.quizHistoryConfirmed ? '${i.quizAttemptsCount}' : '—',
                ),
              ),
              Expanded(
                child: _QuizMetric(
                  label: 'Moyenne',
                  value: !i.quizHistoryConfirmed || i.quizAttemptsCount == 0
                      ? '—'
                      : '${i.quizAverageScore}%',
                ),
              ),
              Expanded(
                child: _QuizMetric(
                  label: 'Record',
                  value: !i.quizHistoryConfirmed || i.quizAttemptsCount == 0
                      ? '—'
                      : '${i.quizBestScore}%',
                ),
              ),
              Expanded(
                child: _QuizMetric(
                  label: 'Solides',
                  value: i.quizHistoryConfirmed ? '${i.quizSolidCount}' : '—',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: context.palette.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => context.push('/quiz'),
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text(
                'Ouvrir le Quiz Studio',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuizMetric extends StatelessWidget {
  const _QuizMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: context.palette.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(color: context.palette.textTertiary, fontSize: 11),
        ),
      ],
    );
  }
}
