import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/entities/badge_entity.dart';
import '../../../../presentation/providers/gamification_provider.dart';

/// Grille des badges — réf. Kotlin `BadgesScreen` (titre « Badges (X/Y) »,
/// accent de rareté, « Débloqué • +XP »).
class BadgesScreen extends ConsumerWidget {
  const BadgesScreen({super.key});

  static Color _rarityColor(BuildContext context, BadgeRarity rarity) => switch (rarity) {
        BadgeRarity.common => const Color(0xFF9E9E9E),
        BadgeRarity.uncommon => const Color(0xFF4CAF50),
        BadgeRarity.rare => const Color(0xFF2196F3),
        BadgeRarity.epic => const Color(0xFF9C27B0),
        BadgeRarity.legendary => context.palette.accentGold,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(gamificationProvider);
    final unlockedIds = state.unlockedBadges.map((b) => b.id).toSet();
    final badges = state.allBadges
        .map((b) => unlockedIds.contains(b.id)
            ? b.copyWith(isUnlocked: true)
            : b)
        .toList();
    final unlockedCount = unlockedIds.length;

    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: AppBar(
        backgroundColor: context.palette.background,
        title: Text('Badges ($unlockedCount/${badges.length})'),
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 0.78,
        ),
        itemCount: badges.length,
        itemBuilder: (context, index) =>
            _BadgeCard(
          badge: badges[index],
          rarityColor: (rarity) => _rarityColor(context, rarity),
        ),
      ),
    );
  }
}

class _BadgeCard extends StatelessWidget {
  const _BadgeCard({required this.badge, required this.rarityColor});

  final BadgeEntity badge;
  final Color Function(BadgeRarity) rarityColor;

  @override
  Widget build(BuildContext context) {
    final accent = rarityColor(badge.rarity);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: badge.isUnlocked
              ? accent.withValues(alpha: 0.4)
              : context.palette.border.withValues(alpha: 0.78),
          width: 0.75,
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: badge.isUnlocked
                  ? accent
                  : context.palette.backgroundElevated,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            badge.name,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: badge.isUnlocked
                  ? context.palette.textPrimary
                  : context.palette.textSecondary,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            badge.rarity.displayName,
            style: TextStyle(
              color: accent,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Text(
              badge.description,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.palette.textTertiary,
                fontSize: 11,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            badge.isUnlocked
                ? 'Débloqué • +${badge.xpBonus ?? 0} XP'
                : '+${badge.xpBonus ?? 0} XP',
            style: TextStyle(
              color: badge.isUnlocked
                  ? context.palette.accentGold
                  : context.palette.textTertiary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
