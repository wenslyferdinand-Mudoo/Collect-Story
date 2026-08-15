import 'package:flutter/material.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../models/progression_insights.dart';
import 'activity_widgets.dart';
import 'badge_widgets.dart';
import 'charts.dart';
import 'glass_card.dart';
import 'goal_cards.dart';
import 'section_title.dart';
import 'stat_grids.dart';

class OverviewTab extends StatelessWidget {
  const OverviewTab({super.key, required this.insights});

  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    final i = insights;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Résumé de ma collection'),
        const SizedBox(height: 10),
        OverviewStatsGrid(insights: i),
        const SizedBox(height: 16),
        const SectionTitle('Évolution annuelle', actionLabel: 'Année 2024'),
        LineCard(values: i.monthlyCounts),
        const SizedBox(height: 16),
        const SectionTitle('Objectifs du mois', actionLabel: 'Voir tout'),
        const SizedBox(height: 10),
        SizedBox(
          height: 108,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: i.activeGoals.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, index) => GoalMiniCard(goal: i.activeGoals[index]),
          ),
        ),
        const SizedBox(height: 16),
        SectionTitle('Collection Score', actionLabel: '${i.collectionScore}/100'),
        GlassCard(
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
                        backgroundColor: const Color(0xFF2A2A2F),
                        valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${i.collectionScore}%',
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                i.collectionScoreSummary,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const SectionTitle('Recommandations IA', actionLabel: 'Voir tout'),
        ...i.aiRecommendations.map(
          (e) => Padding(
            padding: const EdgeInsets.only(top: 8),
            child: AiRecommendationCard(rec: e),
          ),
        ),
      ],
    );
  }
}

class StatisticsTab extends StatelessWidget {
  const StatisticsTab({super.key, required this.insights});

  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    final i = insights;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Résumé général', actionLabel: 'Voir tout'),
        const SizedBox(height: 10),
        StatisticsTopGrid(insights: i),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionTitle('Évolution mensuelle',
                      actionLabel: 'Année 2024'),
                  LineCard(values: i.monthlyCounts),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionTitle('Temps par catégorie'),
                  DonutLegendCard(data: i.categoryPercents),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const SectionTitle('Répartition par année', actionLabel: 'Voir tout'),
        const SizedBox(height: 10),
        SizedBox(
          height: 90,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: i.byYear.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, index) =>
                YearCard(item: i.byYear[index], selected: index == 0),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: BarsCard(title: 'Genres', data: i.topGenres)),
            const SizedBox(width: 10),
            Expanded(child: BarsCard(title: 'Origines', data: i.topOrigins)),
          ],
        ),
        const SizedBox(height: 16),
        const SectionTitle('Heatmap activité', actionLabel: '12 semaines'),
        HeatmapCard(weeks: i.activityHeatmap),
        const SizedBox(height: 16),
        const SectionTitle('Activité par jour'),
        WeekBarsCard(values: i.weekdayActivity),
      ],
    );
  }
}

class GoalsTab extends StatelessWidget {
  const GoalsTab({super.key, required this.insights});

  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    final i = insights;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Mes objectifs', actionLabel: 'Voir tous'),
        const SizedBox(height: 10),
        GoalsTopGrid(insights: i),
        const SizedBox(height: 16),
        const SectionTitle('Objectifs en cours', actionLabel: 'Voir tout'),
        ...i.activeGoals.map(
          (goal) => Padding(
            padding: const EdgeInsets.only(top: 8),
            child: GoalCard(goal: goal),
          ),
        ),
        const SizedBox(height: 16),
        const SectionTitle('Objectifs terminés', actionLabel: 'Voir tous'),
        ...i.completedGoals.map(
          (goal) => Padding(
            padding: const EdgeInsets.only(top: 8),
            child: GoalDoneCard(goal: goal),
          ),
        ),
        const SizedBox(height: 16),
        const SectionTitle('Boutique de récompenses', actionLabel: 'Voir tout'),
        const SizedBox(height: 10),
        const RewardShopRow(),
      ],
    );
  }
}

class BadgesTab extends StatelessWidget {
  const BadgesTab({super.key, required this.insights});

  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    final i = insights;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Aperçu des badges', actionLabel: 'Voir tous'),
        const SizedBox(height: 10),
        BadgesTopGrid(insights: i),
        const SizedBox(height: 16),
        const SectionTitle('Badges récents', actionLabel: 'Voir tout'),
        const SizedBox(height: 10),
        BadgesRecentRow(insights: i),
        const SizedBox(height: 12),
        const BadgesFilterChips(),
        const SizedBox(height: 12),
        const SectionTitle('Tous les badges'),
        ...i.badges.map(
          (badge) => Padding(
            padding: const EdgeInsets.only(top: 8),
            child: BadgeProgressCard(
              badge: badge,
              progress: i.progressForBadge(badge),
              unlocked: i.unlockedBadges.any((b) => b.id == badge.id),
            ),
          ),
        ),
      ],
    );
  }
}

class ActivityTab extends StatelessWidget {
  const ActivityTab({super.key, required this.insights});

  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    final i = insights;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Activité récente', actionLabel: 'Voir tout'),
        ...i.recentActivities.map(
          (event) => Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ActivityCard(event: event),
          ),
        ),
        const SizedBox(height: 14),
        const SectionTitle('Répartition par genre', actionLabel: 'Voir tout'),
        DonutLegendCard(data: i.genrePercents),
        const SizedBox(height: 14),
        const SectionTitle('Temps passé'),
        const SizedBox(height: 10),
        ActivityTimeGrid(insights: i),
        const SizedBox(height: 14),
        const SectionTitle('Séries en cours', actionLabel: 'Voir tout'),
        const SizedBox(height: 10),
        OngoingSeriesRow(items: i.ongoingSeries),
      ],
    );
  }
}
