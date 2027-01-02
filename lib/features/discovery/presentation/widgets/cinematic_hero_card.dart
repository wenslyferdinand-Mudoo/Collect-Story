import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/tmdb_image.dart';
import '../../../../domain/entities/content_entity.dart';

/// A cinematic editorial card using Collect Story's existing palette.
class CinematicHeroCard extends StatelessWidget {
  const CinematicHeroCard({
    super.key,
    required this.item,
    required this.collected,
    required this.isAdding,
    required this.onDetails,
    required this.onAdd,
  });

  final ContentEntity item;
  final bool collected;
  final bool isAdding;
  final VoidCallback onDetails;
  final VoidCallback? onAdd;

  static double recommendedHeight(double width, TextScaler scaler) {
    final scale = scaler.scale(16) / 16;
    final base = (width * 0.66).clamp(252.0, 390.0).toDouble();
    return base + (width < 360 ? 30 : 0) + math.max(0, scale - 1) * 145;
  }

  String get _typeLabel => switch (item.type) {
        'movie' => 'Film',
        'tv' || 'series' => 'Série',
        'anime' => 'Anime',
        'manga' => 'Manga',
        'comic' || 'comics' => 'BD',
        _ => 'Découverte',
      };

  @override
  Widget build(BuildContext context) {
    final url = TmdbImage.backdrop(item.backdropPath) ??
        TmdbImage.poster(item.posterPath);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
              color: AppColors.shadowMedium,
              blurRadius: 16,
              offset: Offset(0, 6),),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final decodedWidth =
                (constraints.maxWidth * MediaQuery.devicePixelRatioOf(context))
                    .round()
                    .clamp(320, 1280)
                    .toInt();
            final compact = constraints.maxWidth < 320;
            final inset = compact ? 16.0 : 20.0;
            return Material(
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (url != null)
                    CachedNetworkImage(
                      imageUrl: url,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      memCacheWidth: decodedWidth,
                      fadeInDuration: reducedMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 250),
                      placeholder: (_, __) => const _HeroFallback(),
                      errorWidget: (_, __, ___) => const _HeroFallback(),
                    )
                  else
                    const _HeroFallback(),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x26000000),
                          Color(0x66000000),
                          Color(0xF2000000),
                        ],
                        stops: [0.0, 0.36, 1.0],
                      ),
                    ),
                  ),
                  // The artwork remains tappable, independently of the two
                  // focusable actions in the foreground.
                  Positioned.fill(
                    child: Semantics(
                      container: true,
                      button: true,
                      onTap: onDetails,
                      label: 'Découvrir ${item.title}',
                      child:
                          InkWell(onTap: onDetails, excludeFromSemantics: true),
                    ),
                  ),
                  Positioned(
                    left: inset,
                    right: inset,
                    bottom: inset,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5,),
                          decoration: BoxDecoration(
                            color: context.palette.primary,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'TENDANCE',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0,),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Semantics(
                          header: true,
                          child: Text(
                            item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: compact ? 23 : 26,
                              height: 1.12,
                              letterSpacing: -0.4,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 9),
                        Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(_typeLabel,
                                style: const TextStyle(
                                    color: Colors.white70, fontSize: 12,),),
                            if (item.releaseYear != null)
                              Text('${item.releaseYear}',
                                  style: const TextStyle(
                                      color: Colors.white70, fontSize: 12,),),
                            if (item.rating != null && item.rating! > 0)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.star_rounded,
                                      size: 17,
                                      color: context.palette.accentGold,),
                                  const SizedBox(width: 4),
                                  Text(item.rating!.toStringAsFixed(1),
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,),),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: onDetails,
                              icon: const Icon(Icons.play_arrow_rounded,
                                  size: 19,),
                              label: const Text('Découvrir'),
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: Colors.black,
                                minimumSize: const Size(48, 48),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 12,),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),),
                                textStyle: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: collected || isAdding ? null : onAdd,
                              icon: isAdding
                                  ? reducedMotion
                                      ? const Icon(Icons.hourglass_top_rounded,
                                          size: 19,)
                                      : const SizedBox(
                                          width: 17,
                                          height: 17,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white70,),)
                                  : Icon(
                                      collected
                                          ? Icons.check_rounded
                                          : Icons.add_rounded,
                                      size: 19,),
                              label: Text(isAdding
                                  ? 'Ajout…'
                                  : (collected ? 'Dans ma liste' : 'Ma liste'),),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                disabledForegroundColor: Colors.white70,
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.12),
                                minimumSize: const Size(48, 48),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 15, vertical: 12,),
                                side: BorderSide(
                                    color:
                                        Colors.white.withValues(alpha: 0.34),),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),),
                                textStyle: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HeroFallback extends StatelessWidget {
  const _HeroFallback();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF30303D), Color(0xFF181822), Color(0xFF08080A)],
        ),
      ),
      child: Align(
        alignment: Alignment(0.65, -0.58),
        child: Icon(Icons.movie_creation_outlined,
            size: 68, color: Color(0x36FFFFFF),),
      ),
    );
  }
}
