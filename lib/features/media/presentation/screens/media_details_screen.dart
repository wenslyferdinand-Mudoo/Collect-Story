import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shimmer/shimmer.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/tmdb_image.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../domain/entities/collection_item_entity.dart';
import '../../../../domain/entities/content_entity.dart';
import '../../../../features/discovery/presentation/providers/content_details_provider.dart';
import '../../../../presentation/providers/collection_provider.dart';
import '../../../gamification/presentation/providers/quiz_catalog_provider.dart';
import '../models/media_details_model.dart';
import '../providers/media_actions_provider.dart';
import '../providers/media_details_provider.dart';
import '../providers/media_insights_provider.dart';
import '../providers/viewing_history_provider.dart';
import '../widgets/viewing_experience_modal.dart';

class MediaDetailsScreen extends ConsumerStatefulWidget {
  const MediaDetailsScreen({
    super.key,
    required this.contentId,
    required this.contentType,
  });

  final String contentId;
  final String contentType;

  @override
  ConsumerState<MediaDetailsScreen> createState() => _MediaDetailsScreenState();
}

String _safeDetailsError(Object error) {
  const known = {
    'Contenu introuvable.',
    'Accès refusé. Veuillez vous reconnecter.',
    'Trop de requêtes. Réessayez plus tard.',
    'Trop de requêtes. Veuillez patienter un instant.',
    'Connexion indisponible. Réessayez.',
    'Le délai de connexion a expiré. Vérifiez votre connexion.',
    'Impossible de contacter le serveur. Vérifiez votre connexion internet.',
    'Serveur indisponible. Réessayez plus tard.',
    'Erreur de connexion. Veuillez réessayer.',
    'Identité du titre non confirmée.',
  };
  return error is String && known.contains(error)
      ? error
      : 'Impossible de charger ce titre. Réessayez.';
}

Future<void> _openWatchLink(BuildContext context, String raw) async {
  final uri = Uri.tryParse(raw);
  bool opened = false;
  if (uri != null &&
      uri.scheme == 'https' &&
      uri.host == 'www.themoviedb.org' &&
      uri.userInfo.isEmpty &&
      !uri.hasPort) {
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Failure stays local; do not show raw platform exceptions.
    }
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Impossible d’ouvrir le lien. Réessayez.')),
    );
  }
}

class _MediaDetailsScreenState extends ConsumerState<MediaDetailsScreen> {
  String get _key =>
      '${widget.contentId}:${widget.contentType == 'series' ? 'tv' : widget.contentType}';

  @override
  Widget build(BuildContext context) {
    final mediaAsync = ref.watch(mediaDetailsProvider(_key));
    ref.watch(mediaActionsProvider(_key));
    final viewingHistory = ref.watch(viewingHistoryProvider(_key));

    return mediaAsync.when(
      loading: () => const _MediaDetailsSkeleton(),
      error: (e, st) => Scaffold(
        backgroundColor: context.palette.background,
        appBar: AppBar(backgroundColor: context.palette.background),
        body: _ErrorView(
          message: _safeDetailsError(e),
          onRetry: () => ref.read(mediaDetailsProvider(_key).notifier).load(),
        ),
      ),
      data: (media) {
        final insights = ref.read(mediaInsightsProvider).buildInsights(
              media: media,
              history: viewingHistory.entries,
              historyComplete: !viewingHistory.truncated,
            );
        return Scaffold(
          backgroundColor: context.palette.background,
          body: CustomScrollView(
            slivers: [
              _SliverAppBar(media: media),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _HeaderSection(media: media),
                      const SizedBox(height: 20),
                      _PrimaryActions(keyString: _key, media: media),
                      const SizedBox(height: 16),
                      _QuizEntry(media: media),
                      _MemoryCard(
                        contentId: widget.contentId,
                        contentType: widget.contentType,
                        media: media,
                      ),
                      const SizedBox(height: 24),
                      _WatchProvidersSection(
                        providers: media.watchProviders,
                        link: media.content.watchProviderLink,
                        region: media.watchRegion,
                        verified: media.watchProvidersVerified,
                        isLoading: media.supplementsLoading,
                      ),
                      if (media.supplementsUnavailable)
                        TextButton.icon(
                          onPressed: () => ref
                              .read(mediaDetailsProvider(_key).notifier)
                              .load(),
                          icon: const Icon(Icons.refresh),
                          label: const Text(
                            'Certaines informations sont indisponibles. Réessayer',
                          ),
                        ),
                      const SizedBox(height: 24),
                      if (media.overview != null &&
                          media.overview!.isNotEmpty) ...[
                        _OverviewSection(overview: media.overview!),
                        const SizedBox(height: 24),
                      ],
                      if (media.content.cast.isNotEmpty) ...[
                        _CastSection(cast: media.content.cast),
                        const SizedBox(height: 24),
                      ],
                      if (media.content.hasVideos) ...[
                        _TrailersSection(
                          videos: media.content.videosByCategory,
                        ),
                        const SizedBox(height: 24),
                      ],
                      if (media.content.similar.isNotEmpty) ...[
                        _RecommendationsSection(
                          similar: media.content.similar,
                        ),
                        const SizedBox(height: 24),
                      ],
                      _InsightsSection(insights: insights),
                      const SizedBox(height: 24),
                      _ViewingHistorySection(keyString: _key),
                      const SizedBox(height: 32),
                      const _TmdbAttribution(),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SliverAppBar extends StatelessWidget {
  const _SliverAppBar({required this.media});
  final MediaDetailsModel media;

  @override
  Widget build(BuildContext context) {
    final url = TmdbImage.backdrop(media.backdropPath) ??
        TmdbImage.poster(media.posterPath);
    return SliverAppBar(
      expandedHeight: 300,
      pinned: true,
      backgroundColor: context.palette.background,
      leading: IconButton(
        tooltip: 'Retour',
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
          tooltip: 'Partager ce titre',
          onPressed: () => SharePlus.instance.share(
            ShareParams(
              text: 'Regarde «${media.title}» sur Collect Story !',
            ),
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
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            if (url != null)
              CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                placeholder: (_, __) =>
                    ColoredBox(color: context.palette.surface),
                errorWidget: (_, __, ___) => ColoredBox(
                  color: context.palette.surface,
                  child: Icon(
                    Icons.movie,
                    color: context.palette.textTertiary,
                    size: 60,
                  ),
                ),
              )
            else
              ColoredBox(
                color: context.palette.surface,
                child: Icon(
                  Icons.movie,
                  color: context.palette.textTertiary,
                  size: 60,
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, context.palette.background],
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

class _HeaderSection extends StatelessWidget {
  const _HeaderSection({required this.media});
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
            child: TmdbImage.poster(media.posterPath) == null
                ? Container(
                    width: 110,
                    height: 165,
                    color: context.palette.surface,
                    child:
                        Icon(Icons.movie, color: context.palette.textTertiary),
                  )
                : CachedNetworkImage(
                    imageUrl: TmdbImage.poster(media.posterPath)!,
                    width: 110,
                    height: 165,
                    fit: BoxFit.cover,
                    placeholder: (_, __) => Container(
                      width: 110,
                      height: 165,
                      color: context.palette.surface,
                    ),
                    errorWidget: (_, __, ___) => Container(
                      width: 110,
                      height: 165,
                      color: context.palette.surface,
                      child: Icon(
                        Icons.movie,
                        color: context.palette.textTertiary,
                      ),
                    ),
                  ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                media.title,
                style: context.textStyle(AppTextStyles.headlineMedium),
              ),
              if (media.content.originalTitle != null &&
                  media.content.originalTitle != media.title) ...[
                const SizedBox(height: 4),
                Text(
                  media.content.originalTitle!,
                  style: context.textStyle(
                    AppTextStyles.bodySmall
                        .copyWith(color: context.palette.textSecondary),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (media.releaseYear != null)
                    _MetaChip(label: '${media.releaseYear}'),
                  if (media.content.runtime != null)
                    _MetaChip(label: '${media.content.runtime} min'),
                  if (media.rating != null)
                    _MetaChip(
                      label: media.rating!.toStringAsFixed(1),
                      icon: Icons.star,
                      iconColor: context.palette.accentGold,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              _GenreChips(genres: media.genres),
              if (media.content.status != null) ...[
                const SizedBox(height: 10),
                _StatusBadge(status: media.content.status!),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.label, this.icon, this.iconColor});
  final String label;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: context.palette.surfaceVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 12,
              color: iconColor ?? context.palette.textSecondary,
            ),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: context.textStyle(
                AppTextStyles.bodySmall.copyWith(
                  color: context.palette.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GenreChips extends StatelessWidget {
  const _GenreChips({required this.genres});
  final List<String> genres;

  @override
  Widget build(BuildContext context) {
    if (genres.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: genres
          .map(
            (g) => _GenreChip(genre: g),
          )
          .toList(),
    );
  }
}

class _GenreChip extends StatelessWidget {
  const _GenreChip({required this.genre});
  final String genre;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: context.palette.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        genre,
        style: context.textStyle(
          AppTextStyles.bodySmall.copyWith(
            color: context.palette.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final color = status == 'Released' || status == 'Ended'
        ? context.palette.textSecondary
        : context.palette.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        status,
        style:
            TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _PrimaryActions extends ConsumerWidget {
  const _PrimaryActions({required this.keyString, required this.media});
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
            _ActionChip(
              icon: Icons.check_circle,
              label: 'Déjà vu',
              isActive: actions.isWatched,
              onTap: actions.isLoading ? null : () => _onWatched(context, ref),
            ),
            _ActionChip(
              icon: Icons.add,
              label: 'À regarder',
              isActive: actions.isWatchlist,
              onTap: actions.isLoading || actions.isWatchlist
                  ? null
                  : () => _runAction(
                        context,
                        () => notifier.addToWatchlist(
                          title: media.title,
                          posterPath: media.posterPath,
                        ),
                      ),
            ),
            _ActionChip(
              icon: Icons.favorite,
              label: 'Favori',
              isActive: actions.isFavorite,
              onTap: actions.isLoading
                  ? null
                  : () => _runAction(
                        context,
                        () => notifier.toggleFavorite(
                          title: media.title,
                          posterPath: media.posterPath,
                        ),
                      ),
            ),
            _ActionChip(
              icon: Icons.bookmark,
              label: 'Ma liste',
              isActive: actions.isInCollection,
              onTap: actions.isLoading
                  ? null
                  : () => _runAction(
                        context,
                        () =>
                            _onAddToList(context, ref, actions.isInCollection),
                      ),
            ),
          ],
        ),
        if (actions.isLoading)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(color: context.palette.primary),
          ),
      ],
    );
  }

  Future<void> _runAction(
    BuildContext context,
    Future<void> Function() operation,
  ) async {
    try {
      await operation();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Modification non confirmée. Réessayez.'),
          ),
        );
      }
    }
  }

  Future<void> _onWatched(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(mediaActionsProvider(keyString).notifier);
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
    if (entry == null ||
        !context.mounted ||
        !identical(
          notifier,
          ref.read(mediaActionsProvider(keyString).notifier),
        )) {
      return;
    }
    try {
      await notifier.markAsWatched(entry);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Expérience enregistrée.'),
            backgroundColor: context.palette.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      if (context.mounted &&
          identical(
            notifier,
            ref.read(mediaActionsProvider(keyString).notifier),
          )) {
        final watched = ref.read(mediaActionsProvider(keyString)).isWatched;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              watched
                  ? 'Titre regardé ; expérience non confirmée. Réessayez.'
                  : 'Modification non confirmée. Réessayez.',
            ),
            backgroundColor: context.palette.error,
          ),
        );
      }
    }
  }

  Future<void> _onAddToList(
    BuildContext context,
    WidgetRef ref,
    bool isInCollection,
  ) async {
    final notifier = ref.read(mediaActionsProvider(keyString).notifier);
    if (isInCollection) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Retirer de ma liste'),
          content: Text('Retirer « ${media.title} » de votre collection ?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Annuler'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Retirer'),
            ),
          ],
        ),
      );
      if (confirmed != true ||
          !context.mounted ||
          !identical(
            notifier,
            ref.read(mediaActionsProvider(keyString).notifier),
          )) {
        return;
      }
      await notifier.removeFromCollection();
    } else {
      await notifier.addToCollection(
        title: media.title,
        posterPath: media.posterPath,
      );
    }
  }
}

/// « Lancer le Quiz » — réf. Kotlin `details_quiz_button`.
///
/// Shown only when the quiz catalog contains a quiz for this content
/// (`content_id` or `tmdb_id` match).
class _QuizEntry extends ConsumerWidget {
  const _QuizEntry({required this.media});

  final MediaDetailsModel media;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalogAsync = ref.watch(quizCatalogProvider);
    final catalog = catalogAsync.valueOrNull;
    final quiz = catalog?.quizForContent(
      media.id,
      contentType: media.type,
      tmdbId: int.tryParse(media.id),
    );
    if (quiz == null) return const SizedBox.shrink();
    final completed =
        catalog?.attempts.any((attempt) => attempt['quiz_id'] == quiz['id']) ??
            false;
    final maximum = quiz['max_xp'];

    return GestureDetector(
      onTap: () => context.push(
        '/quiz/${Uri.encodeComponent(quiz['content_id']?.toString() ?? media.id)}?type=${Uri.encodeQueryComponent(media.type)}',
        extra: quiz,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(12),
          border: context.palette.isDark
              ? Border.all(color: context.palette.border)
              : null,
        ),
        child: Row(
          children: [
            Icon(
              Icons.quiz_outlined,
              color: context.palette.accentPurple,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Lancer le Quiz',
                    style: TextStyle(
                      color: context.palette.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${quiz['total_questions'] ?? '?'} questions'
                    '${completed ? ' • Déjà validé' : catalog?.attemptsComplete == true && maximum is int && maximum > 0 ? ' • Jusqu’à $maximum XP' : ''}',
                    style: TextStyle(
                      color: context.palette.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: context.palette.textTertiary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

/// « Mon souvenir » — réf. Kotlin `MediaDetailsScreen` memory card.
///
/// Affichée quand l'élément de collection possède une humeur, un souvenir,
/// une review ou des recommandations.
class _MemoryCard extends ConsumerWidget {
  const _MemoryCard({
    required this.contentId,
    required this.contentType,
    required this.media,
  });

  final String contentId;
  final String contentType;
  final MediaDetailsModel media;

  static const _moodEmoji = <String, String>{
    'adoré': '😍 Adoré',
    'aimé': '❤️ Aimé',
    'bof': '😐 Bof',
    'détesté': '💔 Détesté',
  };

  static String _norm(String type) =>
      type == 'series' ? 'tv' : type.toLowerCase();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(collectionProvider).items;
    final wanted = _norm(contentType);
    CollectionItemEntity? item;
    for (final i in items) {
      if (i.contentId == contentId && _norm(i.contentType) == wanted) {
        item = i;
        break;
      }
    }
    if (item == null) return const SizedBox.shrink();
    final it = item;
    final hasData = (it.rating?.isNotEmpty ?? false) ||
        (it.memoryTag?.isNotEmpty ?? false) ||
        (it.review?.isNotEmpty ?? false) ||
        it.recommendations.isNotEmpty;
    if (!hasData) return const SizedBox.shrink();

    final summary = <String>[
      if (it.rating != null) _moodEmoji[it.rating!.toLowerCase()] ?? it.rating!,
      if (it.memoryTag?.isNotEmpty ?? false) it.memoryTag!,
      if (it.recommendations.isNotEmpty) it.recommendations.join(', '),
    ].join('  •  ');

    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(12),
          border:
              Border.all(color: context.palette.surfaceVariant, width: 0.75),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(
                  'Mon souvenir',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: context.palette.textPrimary,
                  ),
                ),
                TextButton(
                  onPressed: () => context.push(
                    AppConstants.routeAddToCollection,
                    extra: {'content': media.content, 'existingItem': it},
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(48, 48),
                  ),
                  child: Text(
                    'Modifier',
                    style:
                        TextStyle(fontSize: 12, color: context.palette.primary),
                  ),
                ),
              ],
            ),
            if (summary.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                summary,
                style: TextStyle(
                  fontSize: 13,
                  color: context.palette.textSecondary,
                ),
              ),
            ],
            if (it.review?.isNotEmpty ?? false) ...[
              const SizedBox(height: 8),
              Text(
                '« ${it.review} »',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: context.palette.textPrimary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(24);
    final foreground = isActive ? Colors.white : context.palette.textPrimary;
    return Semantics(
      label: label,
      button: true,
      selected: isActive,
      enabled: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 200),
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color:
                  isActive ? context.palette.primary : context.palette.surface,
              borderRadius: radius,
              border: Border.all(
                color: isActive
                    ? context.palette.primary
                    : context.palette.surfaceVariant,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: foreground),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 14,
                      fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OverviewSection extends StatefulWidget {
  const _OverviewSection({required this.overview});
  final String overview;

  @override
  State<_OverviewSection> createState() => _OverviewSectionState();
}

class _OverviewSectionState extends State<_OverviewSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Synopsis', style: context.textStyle(AppTextStyles.titleMedium)),
        const SizedBox(height: 10),
        AnimatedCrossFade(
          firstChild: Text(
            widget.overview,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: context.textStyle(
              AppTextStyles.bodyMedium
                  .copyWith(color: context.palette.textSecondary, height: 1.5),
            ),
          ),
          secondChild: Text(
            widget.overview,
            style: context.textStyle(
              AppTextStyles.bodyMedium
                  .copyWith(color: context.palette.textSecondary, height: 1.5),
            ),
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
            style: TextStyle(
              color: context.palette.primary,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }
}

class _CastSection extends StatelessWidget {
  const _CastSection({required this.cast});
  final List<CastMember> cast;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Casting', style: context.textStyle(AppTextStyles.titleMedium)),
        const SizedBox(height: 12),
        SizedBox(
          height: 132,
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
                      backgroundColor: context.palette.surface,
                      backgroundImage: member.profileUrl.isNotEmpty
                          ? CachedNetworkImageProvider(member.profileUrl)
                          : null,
                      child: member.profileUrl.isEmpty
                          ? Text(
                              member.name.isNotEmpty ? member.name[0] : '?',
                              style: TextStyle(
                                color: context.palette.textSecondary,
                                fontSize: 20,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      member.name,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.palette.textPrimary,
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
                        style: TextStyle(
                          color: context.palette.textTertiary,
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

class _TrailersSection extends StatefulWidget {
  const _TrailersSection({required this.videos});
  final Map<String, List<VideoItem>> videos;

  @override
  State<_TrailersSection> createState() => _TrailersSectionState();
}

class _TrailersSectionState extends State<_TrailersSection> {
  late String _selected = widget.videos.keys.first;

  @override
  Widget build(BuildContext context) {
    final tabs =
        widget.videos.entries.where((e) => e.value.isNotEmpty).toList();
    if (tabs.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Bandes-annonces & vidéos',
          style: context.textStyle(AppTextStyles.titleMedium),
        ),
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
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: selected
                          ? context.palette.primary
                          : context.palette.surface,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _categoryLabel(t.key),
                      style: TextStyle(
                        color: selected
                            ? Colors.white
                            : context.palette.textSecondary,
                        fontSize: 12,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w500,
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
                            ColoredBox(color: context.palette.surface),
                        errorWidget: (_, __, ___) =>
                            ColoredBox(color: context.palette.surface),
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

class _RecommendationsSection extends StatelessWidget {
  const _RecommendationsSection({required this.similar});
  final List<ContentEntity> similar;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Recommandations',
          style: context.textStyle(AppTextStyles.titleMedium),
        ),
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
                  posterUrl: item.posterPath,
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

class _InsightsSection extends StatelessWidget {
  const _InsightsSection({required this.insights});
  final List<String> insights;

  @override
  Widget build(BuildContext context) {
    if (insights.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Ton ressenti',
          style: context.textStyle(AppTextStyles.titleMedium),
        ),
        const SizedBox(height: 12),
        ...insights.map(
          (text) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lightbulb,
                  color: context.palette.accentGold,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    style: context.textStyle(
                      AppTextStyles.bodyMedium
                          .copyWith(color: context.palette.textSecondary),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ViewingHistorySection extends ConsumerWidget {
  const _ViewingHistorySection({required this.keyString});
  final String keyString;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(viewingHistoryProvider(keyString));
    if (state.isLoading && state.entries.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(color: context.palette.primary),
        ),
      );
    }
    if (state.entries.isEmpty && state.error == null) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Historique de visionnage',
          style: context.textStyle(AppTextStyles.titleMedium),
        ),
        const SizedBox(height: 12),
        if (state.error != null)
          TextButton.icon(
            onPressed: () =>
                ref.read(viewingHistoryProvider(keyString).notifier).load(),
            icon: const Icon(Icons.refresh),
            label: const Text('Historique non actualisé. Réessayer'),
          ),
        ...state.entries
            .map((entry) => _HistoryCard(entry: entry, keyString: keyString)),
        if (state.truncated)
          Text(
              '${state.entries.length} expériences chargées · historique partiel',
              style: context.textStyle(AppTextStyles.bodySmall),),
        if (state.isLoading) const LinearProgressIndicator(),
        if (state.canLoadMore)
          TextButton.icon(
              onPressed: state.isLoading
                  ? null
                  : () => ref
                      .read(viewingHistoryProvider(keyString).notifier)
                      .loadMore(),
              icon: const Icon(Icons.expand_more),
              label: const Text('Charger les expériences précédentes'),),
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
    final date = DateTime.tryParse(entry.viewingDate ?? '');
    final period = switch (entry.viewingDate) {
      'childhood' => 'Enfance',
      'adolescence' => 'Adolescence',
      'adulthood' => 'Âge adulte',
      _ => 'Date inconnue',
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                date != null ? DateFormat.yMMMd('fr_FR').format(date) : period,
                style: TextStyle(
                  color: context.palette.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (entry.score != null) ...[
                    Icon(
                      Icons.star,
                      color: context.palette.accentGold,
                      size: 16,
                    ),
                    Text(
                      ' ${entry.score}',
                      style: context.textStyle(AppTextStyles.bodyMedium),
                    ),
                  ],
                  IconButton(
                    tooltip: 'Modifier cette expérience',
                    onPressed: () => _onEdit(context, ref),
                    icon: Icon(
                      Icons.edit,
                      color: context.palette.textSecondary,
                      size: 18,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Supprimer cette expérience',
                    onPressed: () => _onDelete(context, ref),
                    icon: Icon(
                      Icons.delete,
                      color: context.palette.error,
                      size: 18,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (entry.viewingContext != null) ...[
            const SizedBox(height: 6),
            Text(
              'Contexte : ${entry.viewingContext}',
              style: context.textStyle(
                AppTextStyles.bodySmall
                    .copyWith(color: context.palette.textSecondary),
              ),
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
              style: context.textStyle(
                AppTextStyles.bodySmall
                    .copyWith(color: context.palette.textSecondary),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _onEdit(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(viewingHistoryProvider(keyString).notifier);
    final updated = await showModalBottomSheet<ViewingHistoryEntryModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ViewingExperienceModal(existingEntry: entry),
    );
    if (updated == null ||
        !context.mounted ||
        !identical(
          notifier,
          ref.read(viewingHistoryProvider(keyString).notifier),
        )) {
      return;
    }
    try {
      await notifier.updateEntry(updated);
    } catch (_) {
      if (context.mounted &&
          identical(
            notifier,
            ref.read(viewingHistoryProvider(keyString).notifier),
          )) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Modification non confirmée. Réessayez.'),
            backgroundColor: context.palette.error,
          ),
        );
      }
    }
  }

  Future<void> _onDelete(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(viewingHistoryProvider(keyString).notifier);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: context.palette.surface,
        title: Text(
          'Supprimer ?',
          style: TextStyle(color: context.palette.textPrimary),
        ),
        content: Text(
          'Cette entrée sera définitivement supprimée.',
          style: TextStyle(color: context.palette.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              'Supprimer',
              style: TextStyle(color: context.palette.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true ||
        !context.mounted ||
        !identical(
          notifier,
          ref.read(viewingHistoryProvider(keyString).notifier),
        )) {
      return;
    }
    try {
      await notifier.deleteEntry(entry.id);
    } catch (_) {
      if (context.mounted &&
          identical(
            notifier,
            ref.read(viewingHistoryProvider(keyString).notifier),
          )) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Modification non confirmée. Réessayez.'),
            backgroundColor: context.palette.error,
          ),
        );
      }
    }
  }
}

class _WatchProvidersSection extends StatelessWidget {
  const _WatchProvidersSection({
    required this.providers,
    required this.verified,
    required this.isLoading,
    this.link,
    this.region,
  });
  final Map<String, List<WatchProvider>> providers;
  final String? link;
  final String? region;
  final bool verified;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final flatrate = providers['flatrate'] ?? [];
    final rent = providers['rent'] ?? [];
    final buy = providers['buy'] ?? [];

    if (flatrate.isEmpty && rent.isEmpty && buy.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            region == null ? 'Où regarder' : 'Où regarder ($region)',
            style: context.textStyle(AppTextStyles.titleMedium),
          ),
          const SizedBox(height: 8),
          Text(
            isLoading && region != null
                ? 'Vérification des plateformes…'
                : verified && region != null
                    ? 'Aucune disponibilité renseignée pour la région $region.'
                    : 'Disponibilité non vérifiée.',
            style: context.textStyle(
              AppTextStyles.bodyMedium
                  .copyWith(color: context.palette.textTertiary),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(
              region == null ? 'Où regarder' : 'Où regarder ($region)',
              style: context.textStyle(AppTextStyles.titleMedium),
            ),
            if (link != null)
              TextButton(
                onPressed: () => _openWatchLink(context, link!),
                child:
                    const Text('Ouvrir TMDb', style: TextStyle(fontSize: 12)),
              ),
          ],
        ),
        if (flatrate.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'Streaming',
            style: TextStyle(
              fontSize: 12,
              color: context.palette.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: flatrate
                .map((p) => _ProviderIcon(provider: p, link: link))
                .toList(),
          ),
        ],
        if (rent.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Louer',
            style: TextStyle(
              fontSize: 12,
              color: context.palette.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: rent
                .map((p) => _ProviderIcon(provider: p, link: link))
                .toList(),
          ),
        ],
        if (buy.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Acheter',
            style: TextStyle(
              fontSize: 12,
              color: context.palette.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children:
                buy.map((p) => _ProviderIcon(provider: p, link: link)).toList(),
          ),
        ],
      ],
    );
  }
}

class _ProviderIcon extends StatelessWidget {
  const _ProviderIcon({required this.provider, this.link});
  final WatchProvider provider;
  final String? link;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: 48,
      height: 48,
      color: context.palette.surface,
      child:
          Icon(Icons.play_arrow, size: 20, color: context.palette.textTertiary),
    );
    return Semantics(
      label: provider.name,
      button: link != null,
      enabled: link != null,
      child: Tooltip(
        message: provider.name,
        child: InkWell(
          onTap: link == null ? null : () => _openWatchLink(context, link!),
          borderRadius: BorderRadius.circular(8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: provider.logoUrl.isEmpty
                ? fallback
                : CachedNetworkImage(
                    imageUrl: provider.logoUrl,
                    width: 48,
                    height: 48,
                    placeholder: (_, __) => fallback,
                    errorWidget: (_, __, ___) => fallback,
                  ),
          ),
        ),
      ),
    );
  }
}

class _MediaDetailsSkeleton extends StatelessWidget {
  const _MediaDetailsSkeleton();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.background,
      body: Shimmer.fromColors(
        baseColor: context.palette.surface,
        highlightColor: context.palette.surfaceVariant,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(height: 300, color: context.palette.surface),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 110,
                          height: 165,
                          color: context.palette.surface,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                height: 24,
                                width: 200,
                                color: context.palette.surface,
                              ),
                              const SizedBox(height: 8),
                              Container(
                                height: 16,
                                width: 150,
                                color: context.palette.surface,
                              ),
                              const SizedBox(height: 16),
                              Container(
                                height: 32,
                                width: 100,
                                color: context.palette.surface,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Container(
                      height: 40,
                      width: double.infinity,
                      color: context.palette.surface,
                    ),
                    const SizedBox(height: 24),
                    Container(
                      height: 20,
                      width: 100,
                      color: context.palette.surface,
                    ),
                    const SizedBox(height: 12),
                    Container(
                      height: 100,
                      width: double.infinity,
                      color: context.palette.surface,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TmdbAttribution extends StatelessWidget {
  const _TmdbAttribution();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          children: [
            Image.asset(
              'assets/logo/tmdb_logo.png',
              width: 60,
              errorBuilder: (_, __, ___) => Icon(
                Icons.movie_creation_outlined,
                color: context.palette.textTertiary,
                size: 24,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'This product uses the TMDb API but is not endorsed or certified by TMDb.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.palette.textTertiary,
                fontSize: 10,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.cloud_off,
              size: 64,
              color: context.palette.textTertiary,
            ),
            const SizedBox(height: 24),
            Text(
              'Oups ! Quelque chose s\'est mal passé',
              style: context.textStyle(AppTextStyles.titleLarge),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.palette.textSecondary),
            ),
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Réessayer'),
              style: FilledButton.styleFrom(
                backgroundColor: context.palette.primary,
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
