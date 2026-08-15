import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/tmdb_image.dart';
import '../../../../domain/entities/collection_item_entity.dart';
import 'collection_shared.dart';

class KpiGrid extends StatelessWidget {
  const KpiGrid({
    super.key,
    required this.total,
    required this.avgRating,
    required this.totalWatchMinutes,
    required this.activeDays,
    required this.favorites,
  });

  final int total;
  final double avgRating;
  final int totalWatchMinutes;
  final int activeDays;
  final int favorites;

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 5,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 0.66,
        ),
        delegate: SliverChildListDelegate(
          [
            _KpiCard(
              icon: Icons.movie_filter,
              color: const Color(0xFFFF2B2B),
              value: total.toDouble(),
              label: 'Contenus',
              formatter: (v) => v.toInt().toString(),
            ),
            _KpiCard(
              icon: Icons.star_border,
              color: const Color(0xFFFCC419),
              value: avgRating,
              label: 'Note moyenne',
              formatter: (v) => v.toStringAsFixed(1),
            ),
            _KpiCard(
              icon: Icons.schedule,
              color: const Color(0xFFFF3B30),
              value: totalWatchMinutes / 60,
              label: 'Temps total',
              formatter: (v) => '${v.toInt()}h',
            ),
            _KpiCard(
              icon: Icons.calendar_month,
              color: const Color(0xFF2CD05E),
              value: activeDays.toDouble(),
              label: 'Jours actifs',
              formatter: (v) => v.toInt().toString(),
            ),
            _KpiCard(
              icon: Icons.favorite_border,
              color: const Color(0xFFFF445A),
              value: favorites.toDouble(),
              label: 'Favoris',
              formatter: (v) => v.toInt().toString(),
            ),
          ],
        ),
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
    required this.formatter,
  });

  final IconData icon;
  final Color color;
  final double value;
  final String label;
  final String Function(double) formatter;

  @override
  Widget build(BuildContext context) {
    return CollectionGlassCard(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: value),
              duration: const Duration(milliseconds: 750),
              builder: (_, v, __) => Text(
                formatter(v),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  height: 1.05,
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 10,
              height: 1.1,
            ),
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class CollectionProgressCard extends StatelessWidget {
  const CollectionProgressCard({
    super.key,
    required this.watched,
    required this.toWatch,
    required this.abandoned,
    required this.customList,
    required this.total,
  });

  final int watched;
  final int toWatch;
  final int abandoned;
  final int customList;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: CollectionGlassCard(
        child: Column(
          children: [
            _ProgressRow(
              icon: Icons.visibility,
              title: 'Visionnés',
              color: const Color(0xFFFF2B2B),
              value: watched,
              total: total,
            ),
            _ProgressRow(
              icon: Icons.schedule,
              title: 'À regarder',
              color: const Color(0xFFFF9F0A),
              value: toWatch,
              total: total,
            ),
            _ProgressRow(
              icon: Icons.cancel_outlined,
              title: 'Abandonnés',
              color: const Color(0xFF9AA5B1),
              value: abandoned,
              total: total,
            ),
            _ProgressRow(
              icon: Icons.view_list_outlined,
              title: 'Liste perso',
              color: const Color(0xFF2B9CFF),
              value: customList,
              total: total,
              isLast: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressRow extends StatelessWidget {
  const _ProgressRow({
    required this.icon,
    required this.title,
    required this.color,
    required this.value,
    required this.total,
    this.isLast = false,
  });

  final IconData icon;
  final String title;
  final Color color;
  final int value;
  final int total;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : value / total;
    final pct = (ratio * 100).round();
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          SizedBox(
            width: 84,
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textPrimary, fontSize: 12),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                minHeight: 7,
                value: ratio,
                backgroundColor: const Color(0xFF1A2232),
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 34,
            child: Text(
              '$pct%',
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
              textAlign: TextAlign.right,
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 58,
            child: Text(
              '$value / $total',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}

class SmartCollectionsRow extends StatelessWidget {
  const SmartCollectionsRow({super.key, required this.smart});

  final List<SmartCollectionData> smart;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 170,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
        scrollDirection: Axis.horizontal,
        itemCount: smart.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) => _SmartCollectionCard(data: smart[i]),
      ),
    );
  }
}

class SmartCollectionData {
  const SmartCollectionData({
    required this.title,
    required this.subtitle,
    required this.count,
    required this.coverUrl,
    required this.accent,
  });

  final String title;
  final String subtitle;
  final int count;
  final String? coverUrl;
  final Color accent;
}

class _SmartCollectionCard extends StatelessWidget {
  const _SmartCollectionCard({required this.data});

  final SmartCollectionData data;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 168,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (data.coverUrl != null)
              CachedNetworkImage(
                imageUrl: data.coverUrl!,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) =>
                    const ColoredBox(color: Color(0xFF121A29)),
              )
            else
              const ColoredBox(color: Color(0xFF121A29)),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x33000000), Color(0xE6000000)],
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${data.count}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data.title,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      shadows: [
                        Shadow(
                          color: data.accent.withValues(alpha: 0.3),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    data.subtitle,
                    style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RecentItemsRow extends StatelessWidget {
  const RecentItemsRow({super.key, required this.recent});

  final List<CollectionItemEntity> recent;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 220,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
        scrollDirection: Axis.horizontal,
        itemCount: recent.take(12).length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final item = recent[i];
          return _RecentCard(
            item: item,
            onFavoriteTap: () {
              // Haptic feedback is handled by the caller via provider.
              // We keep this as a plain callback to avoid coupling here.
            },
          );
        },
      ),
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.item, required this.onFavoriteTap});

  final CollectionItemEntity item;
  final VoidCallback onFavoriteTap;

  @override
  Widget build(BuildContext context) {
    final poster = TmdbImage.poster(item.content?.posterPath, size: 'w500');
    final rating = item.content?.rating;
    return GestureDetector(
      onTap: () => context.push(
        '${AppConstants.routeMedia}/${item.contentType}/${item.contentId}',
      ),
      child: SizedBox(
        width: 132,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 170,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: poster != null
                          ? CachedNetworkImage(
                              imageUrl: poster,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => const ColoredBox(
                                color: Color(0xFF121A29),
                              ),
                            )
                          : const ColoredBox(color: Color(0xFF121A29)),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: InkWell(
                      onTap: onFavoriteTap,
                      borderRadius: BorderRadius.circular(99),
                      child: Ink(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: const Color(0x99000000),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Icon(
                          item.isFavorite
                              ? Icons.favorite
                              : Icons.favorite_border,
                          size: 14,
                          color: item.isFavorite
                              ? const Color(0xFFFF445A)
                              : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              item.content?.title ?? 'Sans titre',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            Row(
              children: [
                const Icon(Icons.star, size: 11, color: Color(0xFFFCC419)),
                const SizedBox(width: 2),
                Text(
                  rating?.toStringAsFixed(1) ?? '-',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  item.content?.releaseYear?.toString() ?? '-',
                  style: const TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class TopGenresRow extends StatelessWidget {
  const TopGenresRow({super.key, required this.genres});

  final List<GenreData> genres;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 86,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
        scrollDirection: Axis.horizontal,
        itemCount: genres.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) => _GenreCard(data: genres[i]),
      ),
    );
  }
}

class GenreData {
  const GenreData(this.label, this.value, this.color);

  final String label;
  final double value;
  final Color color;
}

class _GenreCard extends StatelessWidget {
  const _GenreCard({required this.data});

  final GenreData data;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 120,
      child: CollectionGlassCard(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    data.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${(data.value * 100).round()}%',
                    style: TextStyle(
                      color: data.color,
                      fontWeight: FontWeight.w800,
                      fontSize: 22,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 34,
              height: 34,
              child: CircularProgressIndicator(
                value: data.value,
                strokeWidth: 4,
                backgroundColor: const Color(0xFF1A2232),
                valueColor: AlwaysStoppedAnimation<Color>(data.color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
