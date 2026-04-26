import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';

class CollectionScreen extends ConsumerWidget {
  const CollectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          // Header
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 60, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ma Collection',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Stats Row
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatCard(
                          icon: Icons.movie_outlined,
                          value: '0',
                          label: 'Films',
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatCard(
                          icon: Icons.schedule,
                          value: '0',
                          label: 'Heures',
                          color: AppColors.accentOrange,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatCard(
                          icon: Icons.star_outline,
                          value: '0',
                          label: 'Notes',
                          color: AppColors.accentGold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          // Filters
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Memory Phase Filters
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        MemoryPhaseChip(
                          label: 'Tous',
                          isSelected: true,
                          onTap: () {},
                          color: AppColors.memoryRecent,
                        ),
                        const SizedBox(width: 8),
                        MemoryPhaseChip(
                          label: 'Enfance',
                          isSelected: false,
                          onTap: () {},
                          color: AppColors.memoryChildhood,
                        ),
                        const SizedBox(width: 8),
                        MemoryPhaseChip(
                          label: 'Adolescence',
                          isSelected: false,
                          onTap: () {},
                          color: AppColors.memoryTeen,
                        ),
                        const SizedBox(width: 8),
                        MemoryPhaseChip(
                          label: 'Adulte',
                          isSelected: false,
                          onTap: () {},
                          color: AppColors.memoryAdult,
                        ),
                        const SizedBox(width: 8),
                        MemoryPhaseChip(
                          label: 'Date exacte',
                          isSelected: false,
                          onTap: () {},
                          color: AppColors.memoryRecent,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Content Type Filters
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        CategoryChip(
                          label: 'Tous',
                          isSelected: true,
                          onTap: () {},
                          icon: Icons.apps,
                        ),
                        const SizedBox(width: 8),
                        CategoryChip(
                          label: 'Film',
                          isSelected: false,
                          onTap: () {},
                          icon: Icons.movie,
                        ),
                        const SizedBox(width: 8),
                        CategoryChip(
                          label: 'Série',
                          isSelected: false,
                          onTap: () {},
                          icon: Icons.tv,
                        ),
                        const SizedBox(width: 8),
                        CategoryChip(
                          label: 'Anime',
                          isSelected: false,
                          onTap: () {},
                          icon: Icons.animation,
                        ),
                        const SizedBox(width: 8),
                        CategoryChip(
                          label: 'Manga',
                          isSelected: false,
                          onTap: () {},
                          icon: Icons.menu_book,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Empty State
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(40),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(
                        Icons.movie_filter_outlined,
                        size: 50,
                        color: AppColors.textTertiary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Votre collection est vide',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Commencez à ajouter des films et anime pour construire votre mémoire cinématographique',
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.textTertiary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 32),
                    SizedBox(
                      width: 200,
                      child: PremiumButtonWithGradient(
                        label: 'Ajouter un film',
                        icon: Icons.add,
                        onPressed: () {},
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required String value,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.surfaceVariant,
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                color: color,
                size: 16,
              ),
              const SizedBox(width: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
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
