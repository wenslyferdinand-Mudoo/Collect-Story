import 'package:flutter/material.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../models/progression_insights.dart';
import 'glass_card.dart';

class GoalMiniCard extends StatelessWidget {
  const GoalMiniCard({super.key, required this.goal});

  final GoalProgress goal;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 230,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF171A20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF2A2A2F)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            goal.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${goal.current}/${goal.target} • ${goal.periodLabel}',
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 6,
              value: goal.progress,
              backgroundColor: const Color(0xFF2A2A2F),
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
            ),
          ),
        ],
      ),
    );
  }
}

class GoalCard extends StatelessWidget {
  const GoalCard({super.key, required this.goal});

  final GoalProgress goal;

  Color _goalColor(String title) {
    final lower = title.toLowerCase();
    if (lower.contains('anime')) return const Color(0xFFFF9800);
    if (lower.contains('manga')) return const Color(0xFF4CD964);
    if (lower.contains('série')) return const Color(0xFF2D8CFF);
    if (lower.contains('note')) return const Color(0xFF9C27FF);
    return AppColors.primary;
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
    final accent = _goalColor(goal.title);

    return GlassCard(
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
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${goal.current}/${goal.target} • ${goal.periodLabel}',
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
                    value: goal.progress,
                    backgroundColor: const Color(0xFF2A2A2F),
                    valueColor: AlwaysStoppedAnimation<Color>(accent),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text(
                'Récompense',
                style: TextStyle(color: AppColors.textTertiary, fontSize: 11),
              ),
              const SizedBox(height: 2),
              Text(
                '★ ${goal.rewardXp} XP',
                style: const TextStyle(
                  color: AppColors.accentGold,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class GoalDoneCard extends StatelessWidget {
  const GoalDoneCard({super.key, required this.goal});

  final GoalProgress goal;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Row(
        children: [
          const Icon(Icons.check_circle, color: AppColors.accentGreen),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${goal.title} • +${goal.rewardXp} XP',
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            'Terminé',
            style: TextStyle(
              color: AppColors.accentGreen.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
  }
}

class RewardShopRow extends StatelessWidget {
  const RewardShopRow({super.key});

  static const _items = [
    ('🎬', 'Titre exclusif', 'Maître Cinéphile', 2000),
    ('🟪', 'Cadre de profil', 'Édition Otaku', 1500),
    ('🎨', 'Thème d\'app', 'Rouge Sombre', 1000),
    ('⚡', 'Boost XP', '+20% pendant 7j', 700),
    ('☁️', 'Sauvegarde cloud', '30 jours premium', 1800),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 138,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, index) {
          final item = _items[index];
          return Container(
            width: 150,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF171A20),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF2A2A2F)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.$1, style: const TextStyle(fontSize: 22)),
                const SizedBox(height: 6),
                Text(
                  item.$2,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.$3,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E1015),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFF2A2E35)),
                  ),
                  child: Text(
                    '★ ${item.$4} XP',
                    style: const TextStyle(
                      color: AppColors.accentGold,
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
