import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/tmdb_image.dart';
import '../../../../domain/entities/collection_item_entity.dart';
import '../../../gamification/presentation/providers/quiz_catalog_provider.dart';
import '../models/collection_view.dart';

const _sheetTypeLabels = {
  'movie': 'Film',
  'tv': 'Série',
  'series': 'Série',
  'anime': 'Anime',
  'manga': 'Manga',
  'comic': 'Comic',
};

/// Sheet d'actions d'un item de collection — réf. Kotlin
/// `CollectionItemActionsSheet`.
class CollectionItemActions {
  const CollectionItemActions({
    required this.onToggleWatchlist,
    required this.onLogRewatch,
    required this.onToggleFavorite,
    required this.onEdit,
    required this.onDelete,
  });

  final VoidCallback onToggleWatchlist;
  final VoidCallback onLogRewatch;
  final VoidCallback onToggleFavorite;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
}

Future<void> showCollectionItemActions(
  BuildContext context,
  CollectionItemEntity item,
  CollectionItemActions actions,
) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    width: 48,
                    height: 70,
                    child: () {
                      final url = TmdbImage.poster(
                          item.content?.posterPath ?? item.posterPath);
                      return url == null
                          ? const ColoredBox(color: Color(0xFF121A29))
                          : CachedNetworkImage(
                              imageUrl: url,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) =>
                                  const ColoredBox(
                                      color: Color(0xFF121A29)),
                            );
                    }(),
                  ),
                ),
                const SizedBox(width: 12),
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
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        [
                          _sheetTypeLabels[item.contentType] ??
                              item.contentType,
                          if (item.content?.releaseYear != null)
                            '${item.content!.releaseYear}',
                          item.watchlist ? 'À voir' : 'Visionné',
                        ].join(' • '),
                        style: TextStyle(
                          color: context.palette.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Divider(height: 1, color: context.palette.border),
            const SizedBox(height: 6),
            _ActionRow(
              icon: item.watchlist
                  ? Icons.check_circle_outline
                  : Icons.bookmark_remove_outlined,
              title: item.watchlist
                  ? 'Marquer comme visionné (+XP)'
                  : 'Remettre dans « À voir »',
              accent: item.watchlist
                  ? context.palette.accentGreen
                  : context.palette.accentOrange,
              onTap: () {
                Navigator.of(sheetContext).pop();
                actions.onToggleWatchlist();
              },
            ),
            _ActionRow(
              icon: Icons.replay,
              title: 'Enregistrer un rewatch (+5 XP)',
              accent: context.palette.accentBlue,
              onTap: () {
                Navigator.of(sheetContext).pop();
                actions.onLogRewatch();
              },
            ),
            _ActionRow(
              icon: item.isFavorite
                  ? Icons.favorite
                  : Icons.favorite_border,
              title: item.isFavorite
                  ? 'Retirer des favoris'
                  : 'Ajouter aux favoris',
              accent: item.isFavorite
                  ? const Color(0xFFFF445A)
                  : context.palette.textPrimary,
              onTap: () {
                Navigator.of(sheetContext).pop();
                actions.onToggleFavorite();
              },
            ),
            _ActionRow(
              icon: Icons.edit_outlined,
              title: 'Modifier le ressenti, souvenir et critique',
              accent: context.palette.textPrimary,
              onTap: () {
                Navigator.of(sheetContext).pop();
                actions.onEdit();
              },
            ),
            _QuizActionRow(item: item),
            _ActionRow(
              icon: Icons.ios_share_outlined,
              title: 'Partager',
              accent: context.palette.textPrimary,
              onTap: () {
                Navigator.of(sheetContext).pop();
                SharePlus.instance.share(
                  ShareParams(
                    text:
                        'Dans ma liste Collect Story : « ${itemTitle(item)} » !',
                  ),
                );
              },
            ),
            Divider(height: 10, color: context.palette.border),
            _ActionRow(
              icon: Icons.delete_outline,
              title: 'Retirer de ma liste',
              accent: context.palette.error,
              onTap: () {
                Navigator.of(sheetContext).pop();
                actions.onDelete();
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Icon(icon, size: 20, color: accent),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: context.palette.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// « Lancer le Quiz » — affiche un SnackBar si aucun quiz n'existe pour
/// ce contenu.
class _QuizActionRow extends ConsumerWidget {
  const _QuizActionRow({required this.item});

  final CollectionItemEntity item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _ActionRow(
      icon: Icons.quiz_outlined,
      title: 'Lancer le Quiz',
      accent: context.palette.primary,
      onTap: () {
        Navigator.of(context).pop();
        final catalog = ref.read(quizCatalogProvider).valueOrNull;
        final quiz = catalog?.quizForContent(
          item.contentId,
          tmdbId: int.tryParse(item.contentId),
        );
        if (quiz == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Aucun quiz disponible pour ce contenu.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }
        context.push(
          '/quiz/${quiz['content_id'] ?? item.contentId}',
          extra: quiz,
        );
      },
    );
  }
}
