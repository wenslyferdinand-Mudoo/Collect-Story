import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../domain/entities/collection_item_entity.dart';
import '../../../../presentation/providers/collection_provider.dart';

class CollectionScreen extends ConsumerStatefulWidget {
  const CollectionScreen({super.key});

  @override
  ConsumerState<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends ConsumerState<CollectionScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(collectionProvider.notifier).loadCollection();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(collectionProvider);
    final items = state.filteredItems;
    final all = state.items;

    final movieCount = all.where((i) => i.contentType == 'movie').length;
    final seriesCount = all.where((i) => i.contentType == 'tv').length;
    final animeCount = all.where((i) => i.contentType == 'anime').length;
    final ratedCount = all.where((i) => i.rating != null).length;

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
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Ma Collection',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (state.isLoading)
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.primary,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatCard(
                          icon: Icons.movie_outlined,
                          value: '$movieCount',
                          label: 'Films',
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatCard(
                          icon: Icons.tv_outlined,
                          value: '${seriesCount + animeCount}',
                          label: 'Séries/Anime',
                          color: AppColors.accentOrange,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatCard(
                          icon: Icons.star_outline,
                          value: '$ratedCount',
                          label: 'Notés',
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
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        MemoryPhaseChip(
                          label: 'Tous',
                          isSelected: state.selectedMemoryTag == null,
                          onTap: () => ref
                              .read(collectionProvider.notifier)
                              .setMemoryTagFilter(null),
                          color: AppColors.memoryRecent,
                        ),
                        const SizedBox(width: 8),
                        MemoryPhaseChip(
                          label: 'Enfance',
                          isSelected: state.selectedMemoryTag == 'enfance',
                          onTap: () => ref
                              .read(collectionProvider.notifier)
                              .setMemoryTagFilter('enfance'),
                          color: AppColors.memoryChildhood,
                        ),
                        const SizedBox(width: 8),
                        MemoryPhaseChip(
                          label: 'Adolescence',
                          isSelected: state.selectedMemoryTag == 'adolescence',
                          onTap: () => ref
                              .read(collectionProvider.notifier)
                              .setMemoryTagFilter('adolescence'),
                          color: AppColors.memoryTeen,
                        ),
                        const SizedBox(width: 8),
                        MemoryPhaseChip(
                          label: 'Adulte',
                          isSelected: state.selectedMemoryTag == 'adulte',
                          onTap: () => ref
                              .read(collectionProvider.notifier)
                              .setMemoryTagFilter('adulte'),
                          color: AppColors.memoryAdult,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        CategoryChip(
                          label: 'Tous',
                          isSelected: state.selectedType == null,
                          onTap: () => ref
                              .read(collectionProvider.notifier)
                              .setTypeFilter(null),
                          icon: Icons.apps,
                        ),
                        const SizedBox(width: 8),
                        CategoryChip(
                          label: 'Film',
                          isSelected: state.selectedType == 'movie',
                          onTap: () => ref
                              .read(collectionProvider.notifier)
                              .setTypeFilter('movie'),
                          icon: Icons.movie,
                        ),
                        const SizedBox(width: 8),
                        CategoryChip(
                          label: 'Série',
                          isSelected: state.selectedType == 'tv',
                          onTap: () => ref
                              .read(collectionProvider.notifier)
                              .setTypeFilter('tv'),
                          icon: Icons.tv,
                        ),
                        const SizedBox(width: 8),
                        CategoryChip(
                          label: 'Anime',
                          isSelected: state.selectedType == 'anime',
                          onTap: () => ref
                              .read(collectionProvider.notifier)
                              .setTypeFilter('anime'),
                          icon: Icons.animation,
                        ),
                        const SizedBox(width: 8),
                        CategoryChip(
                          label: 'Manga',
                          isSelected: state.selectedType == 'manga',
                          onTap: () => ref
                              .read(collectionProvider.notifier)
                              .setTypeFilter('manga'),
                          icon: Icons.menu_book,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Content
          if (items.isEmpty && !state.isLoading)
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
                    ],
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.6,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) => _CollectionItemCard(item: items[i]),
                  childCount: items.length,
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

class _CollectionItemCard extends StatelessWidget {
  const _CollectionItemCard({required this.item});
  final CollectionItemEntity item;

  static const _posterBase = 'https://image.tmdb.org/t/p/w342';

  @override
  Widget build(BuildContext context) {
    final posterPath = item.content?.posterPath;
    final posterUrl = posterPath != null && posterPath.isNotEmpty
        ? '$_posterBase$posterPath'
        : null;
    final title = item.content?.title ?? '';

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (posterUrl != null)
            CachedNetworkImage(
              imageUrl: posterUrl,
              fit: BoxFit.cover,
              placeholder: (_, __) =>
                  const ColoredBox(color: AppColors.surface),
              errorWidget: (_, __, ___) =>
                  const ColoredBox(color: AppColors.surface),
            )
          else
            ColoredBox(
              color: AppColors.surface,
              child: Center(
                child: Text(
                  title.isNotEmpty ? title[0] : '?',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black87, Colors.transparent],
                ),
              ),
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          if (item.rating != null)
            Positioned(
              top: 6,
              right: 6,
              child: _RatingBadge(rating: item.rating!),
            ),
        ],
      ),
    );
  }
}

class _RatingBadge extends StatelessWidget {
  const _RatingBadge({required this.rating});
  final String rating;

  static const _emojis = {
    'adoré': '😍',
    'aimé': '❤️',
    'bof': '😐',
    'détesté': '💔',
  };

  @override
  Widget build(BuildContext context) {
    final emoji = _emojis[rating] ?? '';
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(emoji, style: const TextStyle(fontSize: 12)),
    );
  }
}
