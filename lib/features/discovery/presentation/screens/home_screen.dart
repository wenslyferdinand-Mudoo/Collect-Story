import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shimmer/shimmer.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/ui_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/tmdb_image.dart';
import '../../../../core/widgets/xp_pill.dart';
import '../../../../domain/entities/collection_item_entity.dart';
import '../../../../domain/entities/content_entity.dart';
import '../../../../features/auth/presentation/providers/auth_provider.dart';
import '../../../../presentation/providers/collection_provider.dart';
import '../../../../presentation/providers/discovery_provider.dart';
import '../../../../presentation/providers/gamification_provider.dart';
import '../../../gamification/presentation/models/progression_insights.dart';
import '../../../gamification/presentation/providers/quiz_catalog_provider.dart';
import '../widgets/cinematic_hero_card.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(discoveryProvider.notifier).loadHomeData();
      ref.read(collectionProvider.notifier).initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(discoveryProvider);
    final hero = state.trending.take(5).toList(growable: false);
    final cachedTrending = state.trending.any((item) => item.isCatalogFallback);
    final cachedPopular = state.popular.any((item) => item.isCatalogFallback);
    final cachedTopRated = state.topRated.any((item) => item.isCatalogFallback);
    final partialTrending = state.trending.any((item) => item.isCatalogPartial);
    final partialPopular = state.popular.any((item) => item.isCatalogPartial);
    final partialTopRated = state.topRated.any((item) => item.isCatalogPartial);

    return Scaffold(
      backgroundColor: context.palette.background,
      body: RefreshIndicator(
        color: context.palette.primary,
        onRefresh: () => ref.read(discoveryProvider.notifier).refresh(),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: _Header()),
            SliverToBoxAdapter(
              child: _HeroSection(items: hero, isLoading: state.isLoading),
            ),
            const SliverToBoxAdapter(child: _Categories()),
            const SliverToBoxAdapter(child: _ProgressionStrip()),
            const SliverToBoxAdapter(child: _PersonalRail()),
            if (cachedTrending || cachedPopular || cachedTopRated)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: Text(
                    'Catalogue temporaire : certains classements ne sont pas actualisés.',
                    style: context.textStyle(AppTextStyles.bodySmall),
                  ),
                ),
              ),
            if (partialTrending || partialPopular || partialTopRated)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: Text(
                    'Catalogue partiel : certains titres n’ont pas pu être vérifiés.',
                    style: context.textStyle(AppTextStyles.bodySmall),
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: cachedTrending || partialTrending
                  ? _ContentRail(
                      title: cachedTrending
                          ? 'Sélection alternative'
                          : 'Tendances disponibles',
                      items: state.trending,
                      isLoading: state.isLoading,
                    )
                  : _RankedRail(
                      title: 'Top tendances',
                      items: state.trending,
                      isLoading: state.isLoading,
                    ),
            ),
            SliverToBoxAdapter(
              child: _ContentRail(
                title: cachedPopular
                    ? 'Catalogue en cache'
                    : partialPopular
                        ? 'Titres populaires disponibles'
                        : 'Populaire',
                items: state.popular,
                isLoading: state.isLoading,
              ),
            ),
            SliverToBoxAdapter(
              child: _ContentRail(
                title: cachedTopRated
                    ? 'Notes en cache'
                    : partialTopRated
                        ? 'Titres notés disponibles'
                        : 'Les mieux notés',
                items: state.topRated,
                isLoading: state.isLoading,
              ),
            ),
            if (state.error != null && !state.hasContent)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _ErrorState(
                  message: state.error!,
                  onRetry: () =>
                      ref.read(discoveryProvider.notifier).loadHomeData(),
                ),
              ),
            const SliverToBoxAdapter(
              child: SizedBox(height: kBottomNavSpace),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Header
// ============================================================================

class _Header extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Collect Story',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: context.palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Découvre ton prochain coup de cœur',
                        style: TextStyle(
                          fontSize: 13,
                          color: context.palette.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                _XpBadge(),
              ],
            ),
            const SizedBox(height: 16),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => context.go(AppConstants.routeSearch),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: context.palette.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color:
                        context.palette.surfaceVariant.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.search,
                      color: context.palette.textTertiary,
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Rechercher films, séries, anime…',
                        style: TextStyle(
                          color: context.palette.textTertiary,
                          fontSize: 14,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _XpBadge extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    return XpPill(xp: user?.totalXp ?? 0);
  }
}

/// Bandeau de progression — réf. Kotlin `ProgressionEditorialStrip`
/// (« Niveau X • N titres • Score/100 », barre de niveau, CTA Quiz).
class _ProgressionStrip extends ConsumerWidget {
  const _ProgressionStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gState = ref.watch(gamificationProvider);
    final cState = ref.watch(collectionProvider);
    final quizCatalog = ref.watch(quizCatalogProvider).valueOrNull;
    final insights = ProgressionInsights.from(
      items: cState.items,
      confirmedQuizAttempts:
          quizCatalog?.attemptsComplete == true ? quizCatalog!.attempts : null,
      availableQuizCount: quizCatalog?.quizzesComplete == true
          ? quizCatalog!.quizzes.length
          : null,
      gamificationState: gState,
      allBadges: gState.allBadges,
      unlockedBadges: gState.unlockedBadges,
      displayName: ref.watch(authProvider).user?.displayName,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => context.go(AppConstants.routeGamification),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Niveau ${insights.currentLevel}  •  '
                      '${insights.totalItems} ${insights.totalItems == 1 ? 'titre' : 'titres'}  •  '
                      'Score ${insights.collectionScore}/100',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.palette.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: insights.levelProgress.clamp(0.0, 1.0),
                        minHeight: 4,
                        backgroundColor: context.palette.backgroundElevated,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          context.palette.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      gState.error != null
                          ? 'Progression non actualisée'
                          : gState.isLoading && !gState.hasConfirmedStats
                              ? 'Actualisation de la progression…'
                              : '${insights.xpToNextLevel} XP avant le niveau ${insights.currentLevel + 1}',
                      maxLines: 1,
                      style: TextStyle(
                        color: context.palette.textTertiary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => context.push(AppConstants.routeQuiz),
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: context.palette.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: const Text(
                  'Quiz',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rail personnel — réf. Kotlin : « À voir bientôt » (watchlist) ou
/// « Récemment ajoutés » selon l'état de la collection.
class _PersonalRail extends ConsumerWidget {
  const _PersonalRail();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(collectionProvider).items;
    final watchlist = items
        .where((i) => i.isDeclaredWatchlist)
        .take(12)
        .toList(growable: false);
    final recent = [...items]..sort(
        (a, b) =>
            (b.addedAt ?? DateTime(0)).compareTo(a.addedAt ?? DateTime(0)),
      );

    final String title;
    final List<CollectionItemEntity> rail;
    if (watchlist.isNotEmpty) {
      title = 'À voir bientôt';
      rail = watchlist;
    } else if (recent.isNotEmpty) {
      title = 'Récemment ajoutés';
      rail = recent.take(12).toList(growable: false);
    } else {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RailHeader(
          title: title,
          actionLabel: 'Voir tout',
          onAction: () => context.go(AppConstants.routeCollection),
        ),
        SizedBox(
          height: _railHeight(context, 236),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: rail.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) => _CollectionPosterCard(item: rail[i]),
          ),
        ),
      ],
    );
  }
}

class _CollectionPosterCard extends StatelessWidget {
  const _CollectionPosterCard({required this.item});

  final CollectionItemEntity item;

  @override
  Widget build(BuildContext context) {
    final content = item.content;
    final url = TmdbImage.poster(content?.posterPath ?? item.posterPath);
    final title = (content != null && content.title.isNotEmpty)
        ? content.title
        : item.title;
    return GestureDetector(
      onTap: () => context.push(
        '${AppConstants.routeMedia}/${item.contentType}/${item.contentId}',
      ),
      child: SizedBox(
        width: 140,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 140,
                height: 190,
                child: url == null
                    ? const _PosterFallback()
                    : CachedNetworkImage(
                        imageUrl: url,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => const _PosterFallback(),
                      ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.palette.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Ranked rail — réf. Kotlin RankedContentRail (numéros 1…N + poster)
// ============================================================================

class _RankedRail extends StatelessWidget {
  const _RankedRail({
    required this.title,
    required this.items,
    required this.isLoading,
  });

  final String title;
  final List<ContentEntity> items;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final showSkeleton = items.isEmpty && isLoading;
    if (items.isEmpty && !isLoading) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RailHeader(
          title: title,
          actionLabel: 'Tout voir',
          onAction: () => context.go(AppConstants.routeSearch),
        ),
        SizedBox(
          height: _railHeight(context, 250),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: showSkeleton ? 6 : items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (_, i) => showSkeleton
                ? const _PosterSkeleton()
                : _RankedPosterCard(rank: i + 1, item: items[i]),
          ),
        ),
      ],
    );
  }
}

class _RankedPosterCard extends StatelessWidget {
  const _RankedPosterCard({required this.rank, required this.item});

  final int rank;
  final ContentEntity item;

  @override
  Widget build(BuildContext context) {
    final url = TmdbImage.poster(item.posterPath);
    return GestureDetector(
      onTap: () => context.push(
        '${AppConstants.routeMedia}/${_routeType(item.type)}/${item.id}',
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 2),
            child: Text(
              '$rank',
              style: TextStyle(
                color: context.palette.isDark
                    ? const Color(0xFF343440)
                    : context.palette.backgroundElevated,
                fontSize: 72,
                fontWeight: FontWeight.w800,
                height: 0.95,
              ),
            ),
          ),
          SizedBox(
            width: 120,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 120,
                    height: 174,
                    decoration: BoxDecoration(
                      color: context.palette.surfaceVariant,
                      border: context.palette.isDark
                          ? Border.all(
                              color: context.palette.surfaceVariant,
                              width: 0.5,
                            )
                          : null,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: url == null
                        ? const SizedBox.expand()
                        : CachedNetworkImage(
                            imageUrl: url,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) =>
                                const SizedBox.expand(),
                          ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: context.palette.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Hero Carousel
// ============================================================================

class _HeroSection extends StatefulWidget {
  const _HeroSection({required this.items, required this.isLoading});
  final List<ContentEntity> items;
  final bool isLoading;

  @override
  State<_HeroSection> createState() => _HeroSectionState();
}

class _HeroSectionState extends State<_HeroSection> {
  final _controller = PageController(viewportFraction: 0.92);
  int _index = 0;

  @override
  void didUpdateWidget(covariant _HeroSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_index >= widget.items.length) {
      _index = widget.items.isEmpty ? 0 : widget.items.length - 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.hasClients && widget.items.isNotEmpty) {
          _controller.jumpToPage(_index);
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height = CinematicHeroCard.recommendedHeight(
      MediaQuery.sizeOf(context).width,
      MediaQuery.textScalerOf(context),
    );
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (widget.items.isEmpty) {
      if (!widget.isLoading) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: context.palette.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: context.palette.surfaceVariant.withValues(alpha: 0.4),
              ),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.live_tv_rounded,
                    color: context.palette.textTertiary,
                    size: 36,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Aucune tendance disponible',
                    style: TextStyle(
                      color: context.palette.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: _ShimmerBox(
          height: height,
          borderRadius: BorderRadius.circular(20),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Column(
        children: [
          SizedBox(
            height: height,
            child: PageView.builder(
              controller: _controller,
              itemCount: widget.items.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) {
                final item = widget.items[i];
                return _HeroCard(
                  key: ValueKey(
                    '${_canonicalCatalogType(item.type)}:${item.id}',
                  ),
                  item: item,
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              widget.items.length,
              (i) => AnimatedContainer(
                duration: reducedMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _index ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == _index
                      ? context.palette.primary
                      : context.palette.surfaceVariant,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroCard extends ConsumerStatefulWidget {
  const _HeroCard({super.key, required this.item});
  final ContentEntity item;

  @override
  ConsumerState<_HeroCard> createState() => _HeroCardState();
}

class _HeroCardState extends ConsumerState<_HeroCard> {
  bool _adding = false;

  Future<void> _addToMyList() async {
    if (_adding) return;
    final item = widget.item;
    final canonical = _canonicalCatalogType(item.type);
    if (canonical == null) return;
    final user = ref.read(authProvider).user;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Connectez-vous pour ajouter ce titre à votre liste.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() => _adding = true);
    try {
      await ref.read(collectionProvider.notifier).addToCollection(
            CollectionItemEntity(
              id: '',
              userId: user.id,
              contentId: item.id,
              contentType: canonical,
              title: item.title,
              posterPath: item.posterPath,
              watchlist: true,
              addedAt: DateTime.now(),
            ),
          );
      if (mounted && ref.read(authProvider).user?.id == user.id) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('«${item.title}» ajouté à votre liste.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      if (mounted && ref.read(authProvider).user?.id == user.id) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ajout impossible. Réessayez dans un instant.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final canonical = _canonicalCatalogType(item.type);
    final collected = ref.watch(
      collectionProvider.select(
        (state) =>
            canonical != null &&
            state.items.any(
              (i) =>
                  i.contentId == item.id &&
                  _canonicalCatalogType(i.contentType) == canonical,
            ),
      ),
    );
    return CinematicHeroCard(
      item: item,
      collected: collected,
      isAdding: _adding,
      onDetails: () => context.push(
        '${AppConstants.routeMedia}/${_routeType(item.type)}/${item.id}',
      ),
      onAdd: canonical == null ? null : _addToMyList,
    );
  }
}

/// The same numeric provider ID can identify completely unrelated media.
String? _canonicalCatalogType(String type) => switch (type) {
      'movie' => 'movie',
      'series' || 'tv' => 'tv',
      'anime' => 'anime',
      'manga' => 'manga',
      'comic' || 'comics' => 'comic',
      _ => null,
    };

double _railHeight(BuildContext context, double base) {
  final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
  return base + ((scale - 1) * 50).clamp(0.0, 150.0);
}

class _RailHeader extends StatelessWidget {
  const _RailHeader({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });
  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final heading = Semantics(
      header: true,
      child: Text(
        title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: context.palette.textPrimary,
        ),
      ),
    );
    final action = TextButton(
      onPressed: onAction,
      style: TextButton.styleFrom(
        textStyle: Theme.of(context)
            .textTheme
            .labelLarge
            ?.copyWith(fontWeight: FontWeight.w600),
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      child: Text(actionLabel),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
          if (scale > 1.35 && constraints.maxWidth < 430) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading,
                Align(alignment: Alignment.centerRight, child: action),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: heading),
              const SizedBox(width: 8),
              action,
            ],
          );
        },
      ),
    );
  }
}

// ============================================================================
// Categories
// ============================================================================

class _Categories extends StatelessWidget {
  const _Categories();

  @override
  Widget build(BuildContext context) {
    const items = [
      _CatData(Icons.movie_rounded, 'Films', 'movie'),
      _CatData(Icons.tv_rounded, 'Séries', 'series'),
      _CatData(Icons.animation, 'Anime', 'anime'),
      _CatData(Icons.menu_book_rounded, 'Manga', 'manga'),
      _CatData(Icons.favorite_rounded, 'Favoris', 'favorites'),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: SizedBox(
        height: _railHeight(context, 88),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) => _CategoryChip(data: items[i]),
        ),
      ),
    );
  }
}

class _CatData {
  const _CatData(this.icon, this.label, this.type);
  final IconData icon;
  final String label;
  final String type;
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.data});
  final _CatData data;

  void _onTap(BuildContext context) {
    // 'favorites' has no search analog yet → fall back to collection.
    if (data.type == 'favorites') {
      context.go(AppConstants.routeCollection);
      return;
    }
    final type = data.type == 'series' ? 'tv' : data.type;
    context.go(
      Uri(
        path: AppConstants.routeSearch,
        queryParameters: {'type': type},
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(11) / 11;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _onTap(context),
      child: SizedBox(
        width: (72 * scale).clamp(72.0, 144.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: context.palette.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: context.palette.surfaceVariant.withValues(alpha: 0.35),
                ),
              ),
              child: Icon(data.icon, color: context.palette.primary, size: 26),
            ),
            const SizedBox(height: 6),
            Text(
              data.label,
              style: TextStyle(
                fontSize: 11,
                color: context.palette.textSecondary,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Content rail (Trending / Popular / Top rated)
// ============================================================================

class _ContentRail extends StatelessWidget {
  const _ContentRail({
    required this.title,
    required this.items,
    required this.isLoading,
  });

  final String title;
  final List<ContentEntity> items;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final showSkeleton = items.isEmpty && isLoading;
    final empty = items.isEmpty && !isLoading;
    if (empty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RailHeader(
          title: title,
          actionLabel: 'Voir tout',
          onAction: () => context.go(AppConstants.routeSearch),
        ),
        SizedBox(
          height: _railHeight(context, 250),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: showSkeleton ? 6 : items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) => showSkeleton
                ? const _PosterSkeleton()
                : _PosterCard(item: items[i]),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// Poster card (real data)
// ============================================================================

class _PosterCard extends StatelessWidget {
  const _PosterCard({required this.item});
  final ContentEntity item;

  static const double _w = 140;
  static const double _imgH = 190;

  @override
  Widget build(BuildContext context) {
    final url = TmdbImage.poster(item.posterPath);
    return GestureDetector(
      onTap: () => context.push(
        '${AppConstants.routeMedia}/${_routeType(item.type)}/${item.id}',
      ),
      child: SizedBox(
        width: _w,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: _w,
                height: _imgH,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (url != null)
                      CachedNetworkImage(
                        imageUrl: url,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => const _ShimmerFill(),
                        errorWidget: (_, __, ___) => const _PosterFallback(),
                      )
                    else
                      const _PosterFallback(),
                    if (item.rating != null && item.rating! > 0)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.star,
                                size: 11,
                                color: context.palette.accentGold,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                item.rating!.toStringAsFixed(1),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              item.title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.palette.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (item.releaseYear != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '${item.releaseYear}',
                  style: TextStyle(
                    fontSize: 11,
                    color: context.palette.textTertiary,
                  ),
                  maxLines: 1,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Skeletons / fallbacks
// ============================================================================

class _PosterSkeleton extends StatelessWidget {
  const _PosterSkeleton();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 140,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _ShimmerBox(
            height: 190,
            width: 140,
            borderRadius: BorderRadius.circular(12),
          ),
          const SizedBox(height: 6),
          _ShimmerBox(
            height: 12,
            width: 110,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 4),
          _ShimmerBox(
            height: 10,
            width: 60,
            borderRadius: BorderRadius.circular(4),
          ),
        ],
      ),
    );
  }
}

class _ShimmerBox extends StatelessWidget {
  const _ShimmerBox({
    required this.height,
    this.width,
    required this.borderRadius,
  });
  final double height;
  final double? width;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return Container(
        height: height,
        width: width,
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: borderRadius,
        ),
      );
    }
    return Shimmer.fromColors(
      baseColor: context.palette.surface,
      highlightColor: context.palette.surfaceVariant,
      child: Container(
        height: height,
        width: width,
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: borderRadius,
        ),
      ),
    );
  }
}

class _ShimmerFill extends StatelessWidget {
  const _ShimmerFill();

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return ColoredBox(color: context.palette.surface);
    }
    return Shimmer.fromColors(
      baseColor: context.palette.surface,
      highlightColor: context.palette.surfaceVariant,
      child: Container(color: context.palette.surface),
    );
  }
}

class _PosterFallback extends StatelessWidget {
  const _PosterFallback();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.palette.surfaceVariant,
      child: Center(
        child: Icon(
          Icons.movie_outlined,
          size: 36,
          color: context.palette.textTertiary,
        ),
      ),
    );
  }
}

String _routeType(String type) {
  switch (type) {
    case 'series':
    case 'tv':
      return 'tv';
    case 'anime':
      return 'anime';
    case 'manga':
      return 'manga';
    case 'comic':
      return 'comic';
    default:
      return 'movie';
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.cloud_off_rounded,
            size: 48,
            color: context.palette.textTertiary,
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.palette.textSecondary,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Réessayer'),
          ),
        ],
      ),
    );
  }
}
