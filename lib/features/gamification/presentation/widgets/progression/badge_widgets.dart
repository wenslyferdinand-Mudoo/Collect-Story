import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../domain/entities/badge_entity.dart';
import '../../models/progression_insights.dart';
import 'glass_card.dart';

class BadgeTile extends StatelessWidget {
  const BadgeTile({super.key, required this.badge, required this.unlocked});

  final BadgeEntity badge;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 130,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF171A20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: unlocked ? AppColors.primary : const Color(0xFF2A2A2F),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            unlocked
                ? Icons.workspace_premium_rounded
                : Icons.workspace_premium_outlined,
            color: unlocked ? AppColors.primary : AppColors.textTertiary,
          ),
          const SizedBox(height: 8),
          Text(
            badge.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            badge.rarity.displayName,
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class BadgesFilterChips extends StatelessWidget {
  const BadgesFilterChips({super.key});

  @override
  Widget build(BuildContext context) {
    const chips = ['Tous', 'Communs', 'Rares', 'Épiques', 'Légendaires'];
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, index) {
          final chip = chips[index];
          final selected = chip == 'Tous';
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.primary.withValues(alpha: 0.16)
                  : const Color(0xFF171A20),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected ? AppColors.primary : const Color(0xFF2A2A2F),
              ),
            ),
            child: Text(
              chip,
              style: TextStyle(
                color: selected ? AppColors.primary : AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          );
        },
      ),
    );
  }
}

class BadgeProgressCard extends StatelessWidget {
  const BadgeProgressCard({
    super.key,
    required this.badge,
    required this.progress,
    required this.unlocked,
  });

  final BadgeEntity badge;
  final double progress;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Row(
        children: [
          Icon(
            unlocked ? Icons.verified : Icons.workspace_premium_outlined,
            color: unlocked ? AppColors.accentGreen : AppColors.textSecondary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  badge.name,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  badge.description,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    minHeight: 6,
                    value: progress,
                    backgroundColor: const Color(0xFF2A2A2F),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      unlocked ? AppColors.accentGreen : AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${(progress * 100).round()}%',
            style: const TextStyle(color: AppColors.textTertiary),
          ),
        ],
      ),
    );
  }
}

class BadgesRecentRow extends StatelessWidget {
  const BadgesRecentRow({super.key, required this.insights});

  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 154,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: math.min(8, insights.badges.length),
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, index) => BadgeTile(
          badge: insights.badges[index],
          unlocked: insights.unlockedBadges
              .any((b) => b.id == insights.badges[index].id),
        ),
      ),
    );
  }
}
