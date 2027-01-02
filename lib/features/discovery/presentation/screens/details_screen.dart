import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../domain/entities/content_entity.dart';
import '../providers/content_details_provider.dart';

class DetailsScreen extends ConsumerStatefulWidget {
  const DetailsScreen({
    super.key,
    required this.contentId,
    required this.contentType,
  });
  final String contentId;
  final String contentType;

  @override
  ConsumerState<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends ConsumerState<DetailsScreen> {
  @override
  void initState() {
    super.initState();
    _scheduleLoad();
  }

  @override
  void didUpdateWidget(covariant DetailsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.contentId != widget.contentId || oldWidget.contentType != widget.contentType) {
      _scheduleLoad();
    }
  }

  void _scheduleLoad() {
    final id = widget.contentId;
    final type = widget.contentType;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.contentId != id || widget.contentType != type) return;
      ref.read(contentDetailsProvider('$id:$type').notifier).loadDetails(id, type);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(
      contentDetailsProvider('${widget.contentId}:${widget.contentType}'),
    );

    if (state.isLoading) {
      return Scaffold(
        backgroundColor: context.palette.background,
        body:
            Center(child: CircularProgressIndicator(color: context.palette.primary)),
      );
    }

    if (state.error != null && state.details == null) {
      return Scaffold(
        backgroundColor: context.palette.background,
        appBar: AppBar(backgroundColor: context.palette.background),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline,
                  color: context.palette.error,
                  size: 64,
                ),
                const SizedBox(height: 16),
                Text(
                  state.error!,
                  textAlign: TextAlign.center,
                  style: context.textStyle(AppTextStyles.bodyMedium
                      .copyWith(color: context.palette.textSecondary)),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => ref
                      .read(
                        contentDetailsProvider(
                          '${widget.contentId}:${widget.contentType}',
                        ).notifier,
                      )
                      .loadDetails(widget.contentId, widget.contentType),
                  child: const Text('Réessayer'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (state.details == null) {
      return Scaffold(
        backgroundColor: context.palette.background,
        body: Center(
          child: CircularProgressIndicator(color: context.palette.primary),
        ),
      );
    }

    final d = state.details!;

    return Scaffold(
      backgroundColor: context.palette.background,
      body: CustomScrollView(
        slivers: [
          _BackdropAppBar(details: d),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _HeaderSection(details: d),
                  const SizedBox(height: 16),
                  _GenreChips(genres: d.genres),
                  if (d.overview != null && d.overview!.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _OverviewSection(overview: d.overview!),
                  ],
                  if ({'movie', 'tv', 'anime'}.contains(d.type)) ...[
                    const SizedBox(height: 24),
                    _VideoSection(
                      key: ValueKey('${d.type}:${d.id}'),
                      categories: state.videoCategories,
                      onLoad: (category) => ref.read(
                        contentDetailsProvider('${widget.contentId}:${widget.contentType}').notifier,
                      ).loadVideoCategory(category),
                    ),
                  ],
                  if (d.cast.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    _CastSection(cast: d.cast),
                  ],
                  if (d.similar.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    _SimilarSection(
                      similar: d.similar,
                      contentType: widget.contentType,
                    ),
                  ],
                  const SizedBox(height: 100),
                ],
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(
          AppConstants.routeAddToCollection,
          extra: {'content': d.toContentEntity()},
        ),
        backgroundColor: context.palette.primary,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text(
          'Ma Collection',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class _BackdropAppBar extends StatelessWidget {
  const _BackdropAppBar({required this.details});
  final ContentDetails details;

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      expandedHeight: 280,
      pinned: true,
      backgroundColor: context.palette.background,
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
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            if (details.backdropUrl.isNotEmpty)
              CachedNetworkImage(
                imageUrl: details.backdropUrl,
                fit: BoxFit.cover,
                placeholder: (context, url) =>
                    ColoredBox(color: context.palette.surface),
                errorWidget: (context, url, error) => ColoredBox(
                  color: context.palette.surface,
                  child: Center(
                    child: Icon(
                      Icons.movie,
                      size: 60,
                      color: context.palette.textTertiary,
                    ),
                  ),
                ),
              )
            else
              ColoredBox(
                color: context.palette.surface,
                child: Center(
                  child: Icon(
                    Icons.movie,
                    size: 60,
                    color: context.palette.textTertiary,
                  ),
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, context.palette.background],
                  stops: [0.5, 1.0],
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
  const _HeaderSection({required this.details});
  final ContentDetails details;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (details.posterUrl.isNotEmpty)
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: CachedNetworkImage(
              imageUrl: details.posterUrl,
              width: 100,
              height: 150,
              fit: BoxFit.cover,
              placeholder: (_, __) => Container(
                width: 100,
                height: 150,
                color: context.palette.surface,
              ),
              errorWidget: (_, __, ___) => Container(
                width: 100,
                height: 150,
                color: context.palette.surface,
                child: Icon(Icons.movie, color: context.palette.textTertiary),
              ),
            ),
          ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(details.title,
                  style: context.textStyle(AppTextStyles.headlineMedium)),
              if (details.originalTitle != null &&
                  details.originalTitle != details.title) ...[
                const SizedBox(height: 4),
                Text(
                  details.originalTitle!,
                  style: context.textStyle(AppTextStyles.bodySmall
                      .copyWith(color: context.palette.textSecondary)),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  if (details.rating != null) ...[
                    Icon(
                      Icons.star_rounded,
                      color: context.palette.accentGold,
                      size: 18,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      details.rating!.toStringAsFixed(1),
                      style: context.textStyle(AppTextStyles.bodyMedium.copyWith(
                        fontWeight: FontWeight.bold,
                        color: context.palette.textPrimary,
                      )),
                    ),
                    const SizedBox(width: 12),
                  ],
                  if (details.releaseYear != null)
                    Text(
                      '${details.releaseYear}',
                      style: context.textStyle(AppTextStyles.bodySmall
                          .copyWith(color: context.palette.textSecondary)),
                    ),
                  if (details.runtime != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      '• ${details.runtime}min',
                      style: context.textStyle(AppTextStyles.bodySmall
                          .copyWith(color: context.palette.textSecondary)),
                    ),
                  ],
                ],
              ),
              if (details.tagline != null && details.tagline!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  '"${details.tagline}"',
                  style: context.textStyle(AppTextStyles.bodySmall.copyWith(
                    color: context.palette.primary,
                    fontStyle: FontStyle.italic,
                  )),
                ),
              ],
              if (details.status != null) ...[
                const SizedBox(height: 8),
                _StatusBadge(status: details.status!),
              ],
              const SizedBox(height: 16),
              _AddButton(content: details),
            ],
          ),
        ),
      ],
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.content});
  final ContentDetails content;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push(
        AppConstants.routeAddToCollection,
        extra: {'content': content.toContentEntity()},
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: context.palette.primary,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add, color: Colors.white, size: 18),
            SizedBox(width: 6),
            Text(
              'Ajouter à ma collection',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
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
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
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
      spacing: 8,
      runSpacing: 6,
      children: genres
          .map(
            (g) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: context.palette.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: context.palette.border),
              ),
              child: Text(
                g,
                style: context.textStyle(AppTextStyles.bodySmall
                    .copyWith(color: context.palette.textSecondary)),
              ),
            ),
          )
          .toList(),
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
        Text('Synopsis',
            style: context.textStyle(AppTextStyles.titleMedium)),
        const SizedBox(height: 8),
        AnimatedCrossFade(
          firstChild: Text(
            widget.overview,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: context.textStyle(AppTextStyles.bodyMedium
                .copyWith(color: context.palette.textSecondary, height: 1.5)),
          ),
          secondChild: Text(
            widget.overview,
            style: context.textStyle(AppTextStyles.bodyMedium
                .copyWith(color: context.palette.textSecondary, height: 1.5)),
          ),
          crossFadeState:
              _expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
          duration: const Duration(milliseconds: 200),
        ),
        const SizedBox(height: 4),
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

class _VideoSection extends StatefulWidget {
  const _VideoSection({super.key, required this.categories, required this.onLoad});
  final Map<String, AsyncValue<List<VideoItem>>> categories;
  final Future<void> Function(String) onLoad;

  @override
  State<_VideoSection> createState() => _VideoSectionState();
}

class _VideoSectionState extends State<_VideoSection> {
  static const _tabs = [
    ('trailer', 'Bandes-annonces', Icons.play_circle_outline),
    ('interview', 'Interviews', Icons.mic_outlined),
    ('making-of', 'Making-of', Icons.movie_creation_outlined),
    ('fan', 'Fan content', Icons.favorite_border),
  ];

  String _selected = 'trailer';

  @override
  Widget build(BuildContext context) {
    final state = widget.categories[_selected];
    final videos = state?.valueOrNull ?? const <VideoItem>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Vidéos',
            style: context.textStyle(AppTextStyles.titleMedium)),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _tabs.map((t) {
              final isSelected = _selected == t.$1;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () {
                    setState(() => _selected = t.$1);
                    widget.onLoad(t.$1);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected ? context.palette.primary : context.palette.surface,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          t.$3,
                          size: 14,
                          color: isSelected
                              ? Colors.white
                              : context.palette.textSecondary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          t.$2,
                          style: TextStyle(
                            color: isSelected
                                ? Colors.white
                                : context.palette.textSecondary,
                            fontSize: 12,
                            fontWeight:
                                isSelected ? FontWeight.w600 : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 12),
        if (state == null || state.hasError)
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: context.palette.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: context.palette.border),
            ),
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Icon(Icons.play_circle_outline, size: 28, color: context.palette.textSecondary),
                const SizedBox(height: 8),
                Text(state?.hasError == true
                    ? 'Vidéos temporairement indisponibles.'
                    : 'Explorez les vidéos associées à ce titre.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.palette.textSecondary),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => widget.onLoad(_selected),
                  child: Text(state?.hasError == true ? 'Réessayer' : 'Charger les vidéos'),
                ),
              ],
            ),
          )
        else if (state.isLoading)
          const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
        else if (videos.isEmpty)
          SizedBox(
            height: 120,
            child: Center(
              child: Text(
                'Aucune vidéo disponible',
                style: TextStyle(color: context.palette.textTertiary),
              ),
            ),
          )
        else
          SizedBox(
            height: 220,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: videos.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) => _VideoCard(video: videos[i]),
            ),
          ),
      ],
    );
  }
}

class _VideoCard extends StatelessWidget {
  const _VideoCard({required this.video});
  final VideoItem video;

  static String _formatViewCount(String raw) {
    final n = int.tryParse(raw) ?? 0;
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M vues';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(0)}K vues';
    return '$n vues';
  }

  Future<void> _open() async {
    final uri = Uri.parse(video.youtubeUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _open,
      child: SizedBox(
        width: 260,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            alignment: Alignment.center,
            fit: StackFit.expand,
            children: [
              CachedNetworkImage(
                imageUrl: video.thumbnailUrl,
                fit: BoxFit.cover,
                placeholder: (_, __) =>
                    ColoredBox(color: context.palette.surface),
                errorWidget: (_, __, ___) =>
                    ColoredBox(color: context.palette.surface),
              ),
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black87, Colors.transparent],
                    stops: [0.0, 0.55],
                  ),
                ),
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
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        video.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          if (video.channelTitle != null) ...[
                            const Icon(
                              Icons.verified,
                              color: Color(0xFFAAAAAA),
                              size: 11,
                            ),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                video.channelTitle!,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFAAAAAA),
                                  fontSize: 10,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          if (video.duration != null &&
                              video.duration!.isNotEmpty) ...[
                            const Icon(
                              Icons.access_time,
                              color: Color(0xFFAAAAAA),
                              size: 11,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              video.duration!,
                              style: const TextStyle(
                                color: Color(0xFFAAAAAA),
                                fontSize: 10,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          if (video.viewCount != null)
                            Text(
                              _formatViewCount(video.viewCount!),
                              style: const TextStyle(
                                color: Color(0xFFAAAAAA),
                                fontSize: 10,
                              ),
                            ),
                        ],
                      ),
                    ],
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

class _CastSection extends StatelessWidget {
  const _CastSection({required this.cast});
  final List<CastMember> cast;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Casting',
            style: context.textStyle(AppTextStyles.titleMedium)),
        const SizedBox(height: 12),
        SizedBox(
          height: 120,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: cast.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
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

class _SimilarSection extends StatelessWidget {
  const _SimilarSection({required this.similar, required this.contentType});
  final List<ContentEntity> similar;
  final String contentType;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Dans le même style',
            style: context.textStyle(AppTextStyles.titleMedium)),
        const SizedBox(height: 12),
        SizedBox(
          height: 200,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: similar.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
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
