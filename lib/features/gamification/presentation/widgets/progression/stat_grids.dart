import 'package:flutter/material.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../models/progression_insights.dart';
import 'metric_card.dart';

class OverviewStatsGrid extends StatelessWidget {
  const OverviewStatsGrid({super.key, required this.insights});

  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      crossAxisCount: 4,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 1.05,
      children: [
        MetricCard(
          label: 'Films vus',
          value: '${insights.movies}',
          icon: Icons.movie_creation_outlined,
        ),
        MetricCard(
          label: 'Séries',
          value: '${insights.series}',
          icon: Icons.live_tv_outlined,
          iconColor: const Color(0xFFFF9800),
        ),
        MetricCard(
          label: 'Animes',
          value: '${insights.anime}',
          icon: Icons.animation_outlined,
          iconColor: const Color(0xFFB0BEC5),
        ),
        MetricCard(
          label: 'Mangas',
          value: '${insights.manga}',
          icon: Icons.menu_book_outlined,
          iconColor: const Color(0xFF4CD964),
        ),
        MetricCard(
          label: 'Comics',
          value: '${insights.comics}',
          icon: Icons.book_outlined,
          iconColor: const Color(0xFF9C27FF),
        ),
        MetricCard(
          label: 'Temps',
          value: insights.totalTimeText,
          icon: Icons.schedule,
          iconColor: const Color(0xFF2D8CFF),
        ),
        MetricCard(
          label: 'Note',
          value: insights.avgRatingText,
          icon: Icons.star_border,
          iconColor: AppColors.accentGold,
        ),
        MetricCard(
          label: 'Favoris',
          value: '${insights.favorites}',
          icon: Icons.favorite_border,
          iconColor: const Color(0xFFFF2B4B),
        ),
      ],
    );
  }
}

class StatisticsTopGrid extends StatelessWidget {
  const StatisticsTopGrid({super.key, required this.insights});

  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      crossAxisCount: 5,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 0.88,
      children: [
        MetricCard(
          label: 'Temps total',
          value: insights.totalTimeText,
          icon: Icons.access_time,
        ),
        MetricCard(
          label: 'Jours actifs',
          value: '${insights.activeDays}',
          icon: Icons.calendar_today,
          iconColor: const Color(0xFFFF9800),
        ),
        MetricCard(
          label: 'Contenus vus',
          value: '${insights.totalItems}',
          icon: Icons.play_circle_outline,
          iconColor: const Color(0xFF4CD964),
        ),
        MetricCard(
          label: 'Note moyenne',
          value: insights.avgRatingText,
          icon: Icons.auto_graph,
          iconColor: const Color(0xFF9C27FF),
        ),
        MetricCard(
          label: 'Favoris',
          value: '${insights.favorites}',
          icon: Icons.favorite_border,
          iconColor: const Color(0xFFFF2B4B),
        ),
      ],
    );
  }
}

class GoalsTopGrid extends StatelessWidget {
  const GoalsTopGrid({super.key, required this.insights});

  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      crossAxisCount: 4,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 1.25,
      children: [
        MetricCard(
          label: 'En cours',
          value: '${insights.activeGoals.length}',
          icon: Icons.gps_fixed,
          iconColor: const Color(0xFF9C27FF),
        ),
        MetricCard(
          label: 'Terminés',
          value: '${insights.completedGoals.length}',
          icon: Icons.check_circle_outline,
          iconColor: const Color(0xFF4CD964),
        ),
        MetricCard(
          label: 'Récompenses',
          value: '${insights.completedGoals.length}',
          icon: Icons.emoji_events_outlined,
          iconColor: const Color(0xFF2D8CFF),
        ),
        MetricCard(
          label: 'XP gagnés',
          value: insights.totalXpText,
          icon: Icons.star_border,
          iconColor: AppColors.accentGold,
        ),
      ],
    );
  }
}

class BadgesTopGrid extends StatelessWidget {
  const BadgesTopGrid({super.key, required this.insights});

  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      crossAxisCount: 4,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 1.25,
      children: [
        MetricCard(
          label: 'Obtenus',
          value: '${insights.unlockedBadges.length}',
          icon: Icons.star_border,
          iconColor: AppColors.accentGold,
        ),
        MetricCard(
          label: 'En cours',
          value: '${insights.inProgressBadges.length}',
          icon: Icons.workspace_premium_outlined,
          iconColor: const Color(0xFF9C27FF),
        ),
        MetricCard(
          label: 'Rares',
          value: '${insights.rareCount}',
          icon: Icons.diamond_outlined,
          iconColor: const Color(0xFF2D8CFF),
        ),
        MetricCard(
          label: 'Légendaires',
          value: '${insights.legendaryCount}',
          icon: Icons.emoji_events_outlined,
          iconColor: const Color(0xFFF44336),
        ),
      ],
    );
  }
}

class ActivityTimeGrid extends StatelessWidget {
  const ActivityTimeGrid({super.key, required this.insights});

  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      crossAxisCount: 4,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 1.25,
      children: [
        MetricCard(
          label: 'Total',
          value: insights.totalTimeText,
          icon: Icons.access_time,
        ),
        MetricCard(
          label: 'Ce mois',
          value: insights.monthTimeText,
          icon: Icons.calendar_month,
          iconColor: const Color(0xFFFF9800),
        ),
        MetricCard(
          label: 'Semaine',
          value: insights.weekTimeText,
          icon: Icons.insights,
          iconColor: const Color(0xFF4CD964),
        ),
        MetricCard(
          label: 'Aujourd\'hui',
          value: insights.todayTimeText,
          icon: Icons.timer_outlined,
          iconColor: const Color(0xFF9C27FF),
        ),
      ],
    );
  }
}
