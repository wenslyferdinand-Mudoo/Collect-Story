import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../core/constants/app_constants.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/tmdb_image.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../domain/entities/content_entity.dart';
import '../../../../../features/auth/presentation/providers/auth_provider.dart';
import '../../../../../features/discovery/presentation/providers/content_details_provider.dart';
import '../../models/media_details_model.dart';
import '../../providers/media_actions_provider.dart';
import '../../providers/quiz_provider.dart';
import '../../providers/viewing_history_provider.dart';
import '../viewing_experience_modal.dart';


class MediaDetailsAppBar extends StatelessWidget {
  const MediaDetailsAppBar({required this.media});
  final MediaDetailsModel media;

  @override
  Widget build(BuildContext context) {
    final url = TmdbImage.backdrop(media.backdropPath) ??
        media.backdropPath ??
        TmdbImage.poster(media.posterPath);
    return SliverAppBar(
      expandedHeight: 300,
      pinned: true,
      backgroundColor: AppColors.background,
      leading: IconButton(
        onPressed: () => context.pop(),
        icon: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
        ),
      ),
      actions: [
        IconButton(
          onPressed: () => Share.share(
            'Regarde «${media.title}» sur Collect Story !',
          ),
          icon: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(Icons.share, color: Colors.white, size: 20),
          ),
        ),
        IconButton(
          onPressed: () {},
          icon: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(Icons.more_vert, color: Colors.white, size: 20),
          ),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            if (url != null)
              CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                placeholder: (_, __) => const ColoredBox(color: AppColors.surface),
                errorWidget: (_, __, ___) => const ColoredBox(
                  color: AppColors.surface,
                  child: Icon(Icons.movie, color: AppColors.textTertiary, size: 60),
                ),
              )
            else
              const ColoredBox(
                color: AppColors.surface,
                child: Icon(Icons.movie, color: AppColors.textTertiary, size: 60),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, AppColors.background],
                  stops: [0.45, 1.0],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MediaDetailsHeader extends StatelessWidget {
  const MediaDetailsHeader({required this.media});
  final MediaDetailsModel media;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Hero(
          tag: 'poster-${media.id}',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: CachedNetworkImage(
              imageUrl: TmdbImage.poster(media.posterPath) ?? '',
              width: 110,
              height: 165,
              fit: BoxFit.cover,
              placeholder: (_, __) => Container(
                width: 110,
                height: 165,
                color: AppColors.surface,
              ),
              errorWidget: (_, __, ___) => Container(
                width: 110,
                height: 165,
                color: AppColors.surface,
                child: const Icon(Icons.movie, color: AppColors.textTertiary),
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(media.title, style: AppTextStyles.headlineMedium),
              if (media.content.originalTitle != null &&
                  media.content.originalTitle != media.title) ...[
                const SizedBox(height: 4),
                Text(
                  media.content.originalTitle!,
                  style: AppTextStyles.bodySmall
                      .copyWith(color: AppColors.textSecondary),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (media.releaseYear != null)
                    _MediaDetailsMetaChip(label: '${media.releaseYear}'),
                  if (media.content.runtime != null)
                    _MediaDetailsMetaChip(label: '${media.content.runtime} min'),
                  if (media.rating != null)
                    _MediaDetailsMetaChip(
                      label: media.rating!.toStringAsFixed(1),
                      icon: Icons.star,
                      iconColor: AppColors.accentGold,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              _MediaDetailsGenreChips(genres: media.genres),
              if (media.content.status != null) ...[
                const SizedBox(height: 10),
                _MediaDetailsStatusBadge(status: media.content.status!),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _MediaDetailsMetaChip extends StatelessWidget {
  const _MediaDetailsMetaChip({required this.label, this.icon, this.iconColor});
  final String label;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.surfaceVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: iconColor ?? AppColors.textSecondary),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: AppTextStyles.bodySmall
                .copyWith(color: AppColors.textSecondary, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _MediaDetailsGenreChips extends StatelessWidget {
  const _MediaDetailsGenreChips({required this.genres});
  final List<String> genres;

  @override
  Widget build(BuildContext context) {
    if (genres.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: genres
          .map(
            (g) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                g,
                style: AppTextStyles.bodySmall
                    .copyWith(color: AppColors.primary, fontWeight: FontWeight.w600),
              ),
            ),
          )
          .toList(),
    );
  }
}

class _MediaDetailsStatusBadge extends StatelessWidget {
  const _MediaDetailsStatusBadge({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final color = status == 'Released' || status == 'Ended'
        ? AppColors.textSecondary
        : AppColors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        status,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class MediaDetailsActions extends ConsumerWidget {
  const MediaDetailsActions({required this.keyString, required this.media});
  final String keyString;
  final MediaDetailsModel media;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.watch(mediaActionsProvider(keyString));
    final notifier = ref.read(mediaActionsProvider(keyString).notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _MediaDetailsActionChip(
              icon: Icons.check_circle,
              label: 'Déjà vu',
              isActive: actions.isInCollection,
              onTap: () => _onWatched(context, ref),
            ),
            _MediaDetailsActionChip(
              icon: Icons.add,
              label: 'À regarder',
              isActive: actions.isWatchlist,
              onTap: () => notifier.toggleWatchlist(),
            ),
            _MediaDetailsActionChip(
              icon: Icons.favorite,
              label: 'Favori',
              isActive: actions.isFavorite,
              onTap: () => notifier.toggleFavorite(),
            ),
            _MediaDetailsActionChip(
              icon: Icons.bookmark,
              label: 'Ma liste',
              isActive: actions.isInCollection,
              onTap: () => _onAddToList(context, ref, actions.isInCollection),
            ),
          ],
        ),
        if (actions.isLoading)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(color: AppColors.primary),
          ),
      ],
    );
  }

  Future<void> _onWatched(BuildContext context, WidgetRef ref) async {
    final entry = await showModalBottomSheet<ViewingHistoryEntryModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ViewingExperienceModal(
        contentId: media.id,
        contentType: media.type,
        title: media.title,
        posterPath: media.posterPath,
      ),
    );
    if (entry == null) return;
    try {
      await ref.read(mediaActionsProvider(keyString).notifier).markAsWatched(entry);
      if (context.mounted) {
        // Check for level-up via the live user state.
        final user = ref.read(authProvider).user;
        if (user != null) {
          // The Firestore stream will have already hydrated the user.
          // We show a simple XP gained snackbar; level-up overlay
          // is triggered by the auth listener when level changes.
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Expérience enregistrée ! +XP (Niveau ${user.currentLevel})'),
              backgroundColor: AppColors.primary,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur : $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  Future<void> _onAddToList(
    BuildContext context,
    WidgetRef ref,
    bool isInCollection,
  ) async {
    if (isInCollection) {
      await ref.read(mediaActionsProvider(keyString).notifier).removeFromCollection();
    } else {
      await ref.read(mediaActionsProvider(keyString).notifier).addToCollection(
            title: media.title,
            posterPath: media.posterPath,
          );
    }
  }
}

class _MediaDetailsActionChip extends StatelessWidget {
  const _MediaDetailsActionChip({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isActive ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isActive ? AppColors.primary : AppColors.surfaceVariant,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: isActive ? Colors.white : AppColors.textSecondary),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: isActive ? Colors.white : AppColors.textSecondary,
                fontSize: 14,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MediaDetailsOverview extends StatefulWidget {
  const MediaDetailsOverview({required this.overview});
  final String overview;

  @override
  State<MediaDetailsOverview> createState() => MediaDetailsOverviewState();
}

class MediaDetailsOverviewState extends State<MediaDetailsOverview> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Synopsis', style: AppTextStyles.titleMedium),
        const SizedBox(height: 10),
        AnimatedCrossFade(
          firstChild: Text(
            widget.overview,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodyMedium
                .copyWith(color: AppColors.textSecondary, height: 1.5),
          ),
          secondChild: Text(
            widget.overview,
            style: AppTextStyles.bodyMedium
                .copyWith(color: AppColors.textSecondary, height: 1.5),
          ),
          crossFadeState:
              _expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
          duration: const Duration(milliseconds: 200),
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Text(
            _expanded ? 'Voir moins' : 'Voir plus',
            style: const TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }
}

class MediaDetailsCast extends StatelessWidget {
  const MediaDetailsCast({required this.cast});
  final List<CastMember> cast;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Casting', style: AppTextStyles.titleMedium),
        const SizedBox(height: 12),
        SizedBox(
          height: 120,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: cast.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final member = cast[i];
              return SizedBox(
                width: 72,
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: AppColors.surface,
                      backgroundImage: member.profileUrl.isNotEmpty
                          ? CachedNetworkImageProvider(member.profileUrl)
                          : null,
                      child: member.profileUrl.isEmpty
                          ? Text(
                              member.name.isNotEmpty ? member.name[0] : '?',
                              style: const TextStyle(
                                  color: AppColors.textSecondary, fontSize: 20),
                            )
                          : null,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      member.name,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (member.character != null)
                      Text(
                        member.character!,
                        maxLines: 1,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textTertiary,
                          fontSize: 10,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class MediaDetailsTrailers extends StatefulWidget {
  const MediaDetailsTrailers({required this.videos});
  final Map<String, List<VideoItem>> videos;

  @override
  State<MediaDetailsTrailers> createState() => MediaDetailsTrailersState();
}

class MediaDetailsTrailersState extends State<MediaDetailsTrailers> {
  String? _selected;

  @override
  void initState() {
    super.initState();
    final firstNonEmpty = widget.videos.entries
        .firstWhere(
          (e) => e.value.isNotEmpty,
          orElse: () => const MapEntry('', <VideoItem>[]),
        )
        .key;
    _selected = firstNonEmpty.isEmpty ? null : firstNonEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final tabs = widget.videos.entries.where((e) => e.value.isNotEmpty).toList();
    if (tabs.isEmpty || _selected == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Bandes-annonces & vidéos', style: AppTextStyles.titleMedium),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: tabs.map((t) {
              final selected = _selected == t.key;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => setState(() => _selected = t.key),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: selected ? AppColors.primary : AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _categoryLabel(t.key),
                      style: TextStyle(
                        color: selected ? Colors.white : AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 180,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: widget.videos[_selected]?.length ?? 0,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final video = widget.videos[_selected]![i];
              return GestureDetector(
                onTap: () => _openVideo(video.youtubeUrl),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CachedNetworkImage(
                        imageUrl: video.thumbnailUrl,
                        width: 260,
                        height: 180,
                        fit: BoxFit.cover,
                        placeholder: (_, __) =>
                            const ColoredBox(color: AppColors.surface),
                        errorWidget: (_, __, ___) =>
                            const ColoredBox(color: AppColors.surface),
                      ),
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.9),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.play_arrow,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  String _categoryLabel(String key) {
    switch (key) {
      case 'teaser':
        return 'Teaser';
      case 'behind-the-scenes':
        return 'Behind the scenes';
      case 'clip':
        return 'Clips';
      default:
        return 'Trailers';
    }
  }

  Future<void> _openVideo(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

class MediaDetailsRecommendations extends StatelessWidget {
  const MediaDetailsRecommendations({required this.similar});
  final List<ContentEntity> similar;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Recommandations', style: AppTextStyles.titleMedium),
        const SizedBox(height: 12),
        SizedBox(
          height: 200,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: similar.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final item = similar[i];
              return GestureDetector(
                onTap: () => context.push(
                  '${AppConstants.routeMedia}/${item.type}/${item.id}',
                ),
                child: PosterCard(
                  title: item.title,
                  posterUrl: item.posterPath != null
                      ? 'https://image.tmdb.org/t/p/w342${item.posterPath}'
                      : null,
                  rating: item.rating ?? 0.0,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class MediaDetailsInsights extends StatelessWidget {
  const MediaDetailsInsights({required this.insights});
  final List<String> insights;

  @override
  Widget build(BuildContext context) {
    if (insights.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Ton ressenti', style: AppTextStyles.titleMedium),
        const SizedBox(height: 12),
        ...insights.map((text) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lightbulb,
                      color: AppColors.accentGold, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      text,
                      style: AppTextStyles.bodyMedium
                          .copyWith(color: AppColors.textSecondary),
                    ),
                  ),
                ],
              ),
            )),
      ],
    );
  }
}

class MediaDetailsHistory extends ConsumerWidget {
  const MediaDetailsHistory({required this.keyString});
  final String keyString;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(viewingHistoryProvider(keyString));
    if (state.isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }
    if (state.entries.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Historique de visionnage', style: AppTextStyles.titleMedium),
        const SizedBox(height: 12),
        ...state.entries.map((entry) => _HistoryCard(entry: entry, keyString: keyString)),
      ],
    );
  }
}

class _HistoryCard extends ConsumerWidget {
  const _HistoryCard({required this.entry, required this.keyString});
  final ViewingHistoryEntryModel entry;
  final String keyString;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final date = entry.createdAt;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                date != null
                    ? DateFormat.yMMMd('fr_FR').format(date)
                    : 'Date inconnue',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Row(
                children: [
                  if (entry.score != null) ...[
                    const Icon(Icons.star, color: AppColors.accentGold, size: 16),
                    Text(' ${entry.score}', style: AppTextStyles.bodyMedium),
                  ],
                  IconButton(
                    onPressed: () => _onEdit(context, ref),
                    icon: const Icon(Icons.edit,
                        color: AppColors.textSecondary, size: 18),
                  ),
                  IconButton(
                    onPressed: () => _onDelete(context, ref),
                    icon: const Icon(Icons.delete,
                        color: AppColors.error, size: 18),
                  ),
                ],
              ),
            ],
          ),
          if (entry.viewingContext != null) ...[
            const SizedBox(height: 6),
            Text(
              'Contexte : ${entry.viewingContext}',
              style: AppTextStyles.bodySmall
                  .copyWith(color: AppColors.textSecondary),
            ),
          ],
          if (entry.emotionalReactions.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: entry.emotionalReactions
                  .map((r) => Chip(label: Text(r)))
                  .toList(),
            ),
          ],
          if (entry.personalNote != null && entry.personalNote!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              entry.personalNote!,
              style: AppTextStyles.bodySmall
                  .copyWith(color: AppColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _onEdit(BuildContext context, WidgetRef ref) async {
    final updated = await showModalBottomSheet<ViewingHistoryEntryModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ViewingExperienceModal(existingEntry: entry),
    );
    if (updated == null) return;
    try {
      await ref
          .read(viewingHistoryProvider(keyString).notifier)
          .updateEntry(updated);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur : $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  Future<void> _onDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Supprimer ?', style: TextStyle(color: AppColors.textPrimary)),
        content: const Text(
          'Cette entrée sera définitivement supprimée.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(viewingHistoryProvider(keyString).notifier)
          .deleteEntry(entry.id);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur : $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }
}

class MediaError extends StatelessWidget {
  const MediaError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: AppColors.textTertiary),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Réessayer'),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// My Experience Section — uses the latest viewing as source of truth
// ─────────────────────────────────────────────────────────────────────────

class MediaDetailsExperience extends StatelessWidget {
  const MediaDetailsExperience({required this.viewingHistory});
  final ViewingHistoryState viewingHistory;

  @override
  Widget build(BuildContext context) {
    if (viewingHistory.entries.isEmpty) return const SizedBox.shrink();

    final latest = viewingHistory.entries.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Mon expérience', style: AppTextStyles.titleMedium),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _ExperienceCard(
                icon: Icons.star,
                iconColor: AppColors.accentGold,
                title: 'Ma note',
                value: latest.score != null ? '${latest.score}/10' : 'Non noté',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ExperienceCard(
                icon: Icons.favorite,
                iconColor: Colors.red,
                title: 'Mon ressenti',
                value: latest.emotionalReactions.isNotEmpty
                    ? latest.emotionalReactions.first
                    : 'Aucun',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ExperienceCard(
                icon: Icons.bolt,
                iconColor: AppColors.primary,
                title: 'Impact',
                value: latest.impactScore != null
                    ? '${latest.impactScore}/100'
                    : 'N/A',
              ),
            ),
          ],
        ),
        if (latest.personalNote != null && latest.personalNote!.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Ma note personnelle',
                  style: TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  latest.personalNote!,
                  style: AppTextStyles.bodyMedium
                      .copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ExperienceCard extends StatelessWidget {
  const _ExperienceCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.value,
  });
  final IconData icon;
  final Color iconColor;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: iconColor, size: 24),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textTertiary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Timeline of Life — groups viewings by memory period
// ─────────────────────────────────────────────────────────────────────────

class MediaDetailsTimeline extends StatelessWidget {
  const MediaDetailsTimeline({required this.viewingHistory});
  final ViewingHistoryState viewingHistory;

  @override
  Widget build(BuildContext context) {
    if (viewingHistory.entries.isEmpty) return const SizedBox.shrink();

    final groups = <String, List<ViewingHistoryEntryModel>>{};
    for (final entry in viewingHistory.entries) {
      final tag = entry.memoryTag ?? 'unknown';
      groups.putIfAbsent(tag, () => []);
      groups[tag]!.add(entry);
    }

    const order = ['childhood', 'adolescence', 'adulthood', 'recent', 'unknown'];
    final sortedKeys = groups.keys.toList()
      ..sort((a, b) {
        final ai = order.indexOf(a);
        final bi = order.indexOf(b);
        return (ai == -1 ? 99 : ai).compareTo(bi == -1 ? 99 : bi);
      });

    if (sortedKeys.isEmpty || (sortedKeys.length == 1 && sortedKeys.first == 'unknown' && groups['unknown']!.isEmpty)) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Timeline de vie', style: AppTextStyles.titleMedium),
        const SizedBox(height: 12),
        ...sortedKeys.map((key) {
          final entries = groups[key]!;
          if (entries.isEmpty) return const SizedBox.shrink();
          return _TimelinePeriodCard(period: _periodLabel(key), entries: entries);
        }),
      ],
    );
  }

  String _periodLabel(String key) {
    switch (key) {
      case 'childhood':
        return 'Enfance';
      case 'adolescence':
        return 'Adolescence';
      case 'adulthood':
        return 'Adulte';
      case 'recent':
        return 'Récemment';
      default:
        return 'Période inconnue';
    }
  }
}

class _TimelinePeriodCard extends StatelessWidget {
  const _TimelinePeriodCard({required this.period, required this.entries});
  final String period;
  final List<ViewingHistoryEntryModel> entries;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.15),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                period,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              Text(
                '${entries.length} souvenir${entries.length > 1 ? 's' : ''}',
                style: const TextStyle(
                  color: AppColors.textTertiary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...entries.map((entry) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.circle, size: 6, color: AppColors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (entry.viewingDate != null)
                            Text(
                              entry.viewingDate!,
                              style: const TextStyle(
                                color: AppColors.textTertiary,
                                fontSize: 11,
                              ),
                            ),
                          if (entry.emotionalReactions.isNotEmpty)
                            Text(
                              entry.emotionalReactions.join(', '),
                              style: AppTextStyles.bodySmall
                                  .copyWith(color: AppColors.textSecondary),
                            ),
                          if (entry.personalNote != null && entry.personalNote!.isNotEmpty)
                            Text(
                              entry.personalNote!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.bodySmall
                                  .copyWith(color: AppColors.textSecondary),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              )),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Quiz Section — only for content released from 2010 onward
// ─────────────────────────────────────────────────────────────────────────

class MediaDetailsQuiz extends ConsumerWidget {
  const MediaDetailsQuiz({
    required this.contentId,
    required this.contentType,
    required this.title,
    required this.releaseYear,
  });

  final String contentId;
  final String contentType;
  final String title;
  final int? releaseYear;

  String get _quizKey => '$contentId|$contentType|$title|${releaseYear ?? ''}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quiz = ref.watch(quizProvider(_quizKey));

    if (quiz.questions.isEmpty) return const SizedBox.shrink();

    if (quiz.isComplete) {
      return _QuizResultCard(
        score: quiz.score,
        total: quiz.questions.length,
        attempts: quiz.attempts,
        bestScore: quiz.bestScore,
        onRetry: () => ref.read(quizProvider(_quizKey).notifier).reset(),
      );
    }

    final currentQ = quiz.questions[quiz.currentQuestion];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.15),
            AppColors.surface,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.quiz, color: AppColors.primary, size: 24),
              const SizedBox(width: 10),
              const Text('Quiz', style: AppTextStyles.titleMedium),
              const Spacer(),
              if (quiz.attempts > 0)
                Text(
                  'Meilleur score : ${quiz.bestScore}/${quiz.questions.length}',
                  style: const TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 12,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Question ${quiz.currentQuestion + 1}/${quiz.questions.length}',
            style: const TextStyle(
              color: AppColors.textTertiary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            currentQ.question,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          ...currentQ.options.asMap().entries.map((entry) {
            final idx = entry.key;
            final option = entry.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => ref
                      .read(quizProvider(_quizKey).notifier)
                      .answerQuestion(idx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.surface,
                    foregroundColor: AppColors.textPrimary,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(option),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _QuizResultCard extends StatelessWidget {
  const _QuizResultCard({
    required this.score,
    required this.total,
    required this.attempts,
    required this.bestScore,
    required this.onRetry,
  });

  final int score;
  final int total;
  final int attempts;
  final int bestScore;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final isPerfect = score == total;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isPerfect
              ? AppColors.accentGold.withValues(alpha: 0.3)
              : AppColors.primary.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        children: [
          Icon(
            isPerfect ? Icons.emoji_events : Icons.check_circle,
            color: isPerfect ? AppColors.accentGold : AppColors.primary,
            size: 48,
          ),
          const SizedBox(height: 12),
          Text(
            '$score/$total',
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isPerfect
                ? 'Score parfait ! +100 XP'
                : score >= total / 2
                    ? 'Bien joué !'
                    : 'Continue à progresser !',
            style: TextStyle(
              color: isPerfect ? AppColors.accentGold : AppColors.textSecondary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          if (attempts > 1)
            Text(
              'Meilleur score : $bestScore/$total ($attempts tentatives)',
              style: const TextStyle(
                color: AppColors.textTertiary,
                fontSize: 12,
              ),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text('Recommencer'),
            ),
          ),
        ],
      ),
    );
  }
}
