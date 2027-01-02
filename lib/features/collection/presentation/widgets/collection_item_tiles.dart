import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/tmdb_image.dart';
import '../../../../domain/entities/collection_item_entity.dart';
import '../models/collection_view.dart';

const _typeLabels = {
  'movie': 'Film',
  'tv': 'Série',
  'series': 'Série',
  'anime': 'Anime',
  'manga': 'Manga',
  'comic': 'Comic',
};

const _moodLabels = {
  'adoré': '😍 Adoré',
  'aimé': '❤️ Aimé',
  'bof': '😐 Bof',
  'détesté': '💔 Détesté',
};

class _Poster extends StatelessWidget {
  const _Poster({required this.item});
  final CollectionItemEntity item;

  @override
  Widget build(BuildContext context) {
    final url = TmdbImage.poster(item.content?.posterPath ?? item.posterPath);
    final fallback = ColoredBox(color: context.palette.surfaceVariant);
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: url == null
          ? fallback
          : CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              errorWidget: (_, __, ___) => fallback,
            ),
    );
  }
}

/// Full-width row with favorite and actions (⋮) — réf. Kotlin
/// `CollectionItemRow` (`onOpenActions` sur MoreVert).
class CollectionItemRow extends StatelessWidget {
  const CollectionItemRow({
    super.key,
    required this.item,
    required this.onTap,
    required this.onFavorite,
    required this.onActions,
  });

  final CollectionItemEntity item;
  final VoidCallback onTap;
  final VoidCallback onFavorite;
  final VoidCallback onActions;

  @override
  Widget build(BuildContext context) {
    final rating = numericRating(item);
    final year = item.content?.releaseYear;
    final meta = [
      _typeLabels[item.contentType] ?? item.contentType,
      if (year != null) '$year',
      if (rating != null) '★ ${rating.toStringAsFixed(1)}',
      if (!item.watchStateKnown) 'État à préciser',
      if (item.isDeclaredWatchlist) 'À voir',
    ].join('  •  ');
    final memory = [
      if (_moodLabels[item.rating] != null) _moodLabels[item.rating]!,
      if (item.hasMemoryTag) item.memoryTag!,
    ].join(' • ');

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 8, 10),
        child: Row(
          children: [
            SizedBox(width: 68, height: 98, child: _Poster(item: item)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    itemTitle(item),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.palette.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.palette.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  if (memory.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      memory,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.palette.textTertiary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            _RowAction(
              tooltip: 'Favori',
              icon: item.isFavorite ? Icons.favorite : Icons.favorite_border,
              color: item.isFavorite
                  ? context.palette.statPink
                  : context.palette.textSecondary,
              onPressed: onFavorite,
            ),
            _RowAction(
              tooltip: 'Actions',
              icon: Icons.more_vert,
              color: context.palette.textSecondary,
              onPressed: onActions,
            ),
          ],
        ),
      ),
    );
  }
}

class _RowAction extends StatelessWidget {
  const _RowAction({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.standard,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      icon: Icon(icon, size: 19, color: color),
      onPressed: onPressed,
    );
  }
}

/// Poster card for the horizontal display mode.
class CollectionItemCard extends StatelessWidget {
  const CollectionItemCard({
    super.key,
    required this.item,
    required this.onTap,
    required this.onFavorite,
    required this.onActions,
  });

  final CollectionItemEntity item;
  final VoidCallback onTap;
  final VoidCallback onFavorite;
  final VoidCallback onActions;

  @override
  Widget build(BuildContext context) {
    final rating = numericRating(item);
    final year = item.content?.releaseYear;
    final meta = [
      if (!item.watchStateKnown) 'À préciser',
      if (rating != null) '★ ${rating.toStringAsFixed(1)}',
      if (year != null) '$year',
      if (item.hasMemoryTag) item.memoryTag!,
    ].join(' • ');

    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: MediaQuery.textScalerOf(context).scale(16) > 20 ? 208 : 132,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(child: _Poster(item: item)),
                  Positioned(
                    top: 2,
                    right: 2,
                    child: IconButton.filled(
                      tooltip: 'Favori',
                      visualDensity: VisualDensity.standard,
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0x99000000),
                        minimumSize: const Size(48, 48),
                      ),
                      icon: Icon(
                        item.isFavorite
                            ? Icons.favorite
                            : Icons.favorite_border,
                        size: 16,
                        color: item.isFavorite
                            ? context.palette.statPink
                            : Colors.white,
                      ),
                      onPressed: onFavorite,
                    ),
                  ),
                  Positioned(
                    top: 2,
                    left: 2,
                    child: IconButton.filled(
                      tooltip: 'Actions',
                      visualDensity: VisualDensity.standard,
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0x99000000),
                        minimumSize: const Size(48, 48),
                      ),
                      icon: const Icon(
                        Icons.more_vert,
                        size: 16,
                        color: Colors.white,
                      ),
                      onPressed: onActions,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              itemTitle(item),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.palette.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.palette.textTertiary,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
