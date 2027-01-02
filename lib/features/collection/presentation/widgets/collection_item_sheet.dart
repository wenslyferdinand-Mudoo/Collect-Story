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
    required this.onConfirmWatched,
    required this.onLogRewatch,
    required this.onToggleFavorite,
    required this.onEdit,
    required this.onDelete,
  });

  final VoidCallback onToggleWatchlist;
  final VoidCallback onConfirmWatched;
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
    isScrollControlled: true,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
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
                            item.content?.posterPath ?? item.posterPath,);
                        return url == null
                            ? ColoredBox(color: context.palette.surfaceVariant)
                            : CachedNetworkImage(
                                imageUrl: url,
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) => ColoredBox(
                                    color: context.palette.surfaceVariant,),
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
                            !item.watchStateKnown
                                ? 'État à préciser'
                                : item.watchlist
                                    ? 'À voir'
                                    : 'Visionné',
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
              if (!item.watchStateKnown)
                _ActionRow(
                  icon: Icons.check_circle_outline,
                  title: 'Marquer comme visionné',
                  accent: context.palette.accentGreen,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    actions.onConfirmWatched();
                  },
                ),
              _ActionRow(
                icon: item.isDeclaredWatchlist
                    ? Icons.check_circle_outline
                    : Icons.bookmark_remove_outlined,
                title: item.isDeclaredWatchlist
                    ? 'Marquer comme visionné'
                    : !item.watchStateKnown
                        ? 'Ajouter à « À voir »'
                        : 'Remettre dans « À voir »',
                accent: item.isDeclaredWatchlist
                    ? context.palette.accentGreen
                    : context.palette.accentOrange,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  actions.onToggleWatchlist();
                },
              ),
              if (item.isDeclaredWatched)
                _ActionRow(
                  icon: Icons.replay,
                  title: item.hasPendingRewatch
                      ? 'Reprendre la récompense'
                      : 'Enregistrer un rewatch',
                  accent: context.palette.accentBlue,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    actions.onLogRewatch();
                  },
                ),
              _ActionRow(
                icon: item.isFavorite ? Icons.favorite : Icons.favorite_border,
                title: item.isFavorite
                    ? 'Retirer des favoris'
                    : 'Ajouter aux favoris',
                accent: item.isFavorite
                    ? context.palette.statPink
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
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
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
      ),
    );
  }
}

/// « Lancer le Quiz » — affiche un SnackBar si aucun quiz n'existe pour
/// ce contenu.
class _QuizActionRow extends ConsumerStatefulWidget {
  const _QuizActionRow({required this.item});

  final CollectionItemEntity item;

  @override
  ConsumerState<_QuizActionRow> createState() => _QuizActionRowState();
}

class _QuizActionRowState extends ConsumerState<_QuizActionRow> {
  bool _opening = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return _ActionRow(
      icon: Icons.quiz_outlined,
      title: _opening ? 'Chargement du quiz…' : 'Lancer le Quiz',
      accent: context.palette.primary,
      onTap: () async {
        if (_opening) return;
        setState(() => _opening = true);
        final route = ModalRoute.of(context);
        final router = GoRouter.of(context);
        final messenger = ScaffoldMessenger.of(context);
        final catalog = await ref.read(quizCatalogProvider.notifier).load();
        if (!context.mounted || route?.isCurrent != true) return;
        setState(() => _opening = false);
        if (catalog == null) {
          messenger.showSnackBar(const SnackBar(
            content: Text('Catalogue des quiz indisponible. Réessayez.'),
            behavior: SnackBarBehavior.floating,
          ),);
          return;
        }
        final quiz = catalog.quizForContent(
          item.contentId,
          contentType: item.contentType,
          tmdbId: int.tryParse(item.contentId),
        );
        Navigator.of(context).pop();
        if (quiz == null) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Aucun quiz disponible pour ce contenu.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }
        router.push(
          '/quiz/${Uri.encodeComponent(quiz['content_id']?.toString() ?? item.contentId)}?type=${Uri.encodeQueryComponent(item.contentType)}',
          extra: quiz,
        );
      },
    );
  }
}
