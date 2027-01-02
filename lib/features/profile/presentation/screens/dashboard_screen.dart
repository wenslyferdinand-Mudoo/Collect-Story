import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../presentation/providers/collection_provider.dart';
import '../../../../presentation/providers/gamification_provider.dart';

/// Collection counts are measured from the available local snapshot, while
/// progression uses only backend-confirmed statistics. Account counters and
/// estimated viewing time are not substitutes for either source.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(collectionProvider.notifier).initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    final collection = ref.watch(collectionProvider);
    final progression = ref.watch(gamificationProvider);
    final palette = context.palette;
    final items = collection.items;
    final hasAvailableData = collection.hasCompleteSnapshot || items.isNotEmpty;
    final counts = <String, int>{
      'movie': 0,
      'tv': 0,
      'anime': 0,
      'manga': 0,
      'comic': 0,
    };
    var favorites = 0;
    var unknownState = 0;
    var filmMinutes = 0;
    var knownFilmDurations = 0;
    for (final item in items) {
      final type = switch (item.contentType) {
        'series' => 'tv',
        'comics' => 'comic',
        _ => item.contentType,
      };
      if (counts.containsKey(type)) counts[type] = counts[type]! + 1;
      if (item.isFavorite) favorites++;
      if (!item.watchStateKnown) unknownState++;
      final runtime = item.content?.runtime;
      if (type == 'movie' &&
          runtime != null &&
          runtime > 0 &&
          item.content?.isCatalogFallback != true) {
        filmMinutes += runtime;
        knownFilmDurations++;
      }
    }

    String available(int value) => hasAvailableData ? '$value' : '—';
    String verified(int value) =>
        progression.hasConfirmedStats ? '$value' : '—';
    final collectionStatus = !collection.hasCompleteSnapshot
        ? items.isEmpty
            ? 'Collection en attente de synchronisation.'
            : 'Titres disponibles : exhaustivité non confirmée.'
        : collection.isStale || collection.error != null
            ? 'Dernier instantané complet. Synchronisation en attente.'
            : 'Dernier instantané complet de votre collection.';
    final progressionStatus = !progression.hasConfirmedStats
        ? 'Progression non confirmée.'
        : progression.error != null
            ? 'Dernière progression confirmée. Actualisation en attente.'
            : 'Progression confirmée par le serveur.';

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        foregroundColor: palette.textPrimary,
        title: const Text(
          'Tableau de bord',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: RefreshIndicator(
        color: palette.primary,
        onRefresh: () async {
          await Future.wait([
            ref.read(collectionProvider.notifier).refresh(),
            ref.read(gamificationProvider.notifier).refresh(),
          ]);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border:
                    Border.all(color: palette.primary.withValues(alpha: .30)),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    palette.primary.withValues(alpha: .12),
                    palette.surface,
                  ],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.collections_bookmark_outlined,
                    color: palette.primary,
                    size: 25,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    available(items.length),
                    key: const ValueKey('dashboard-total'),
                    style: TextStyle(
                      fontSize: 38,
                      height: 1.12,
                      fontWeight: FontWeight.w800,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    collection.hasCompleteSnapshot
                        ? 'Titres collectionnés'
                        : 'Titres disponibles',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    collectionStatus,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _DashboardCard(
              title: 'Bibliothèque',
              child: _MetricGrid(
                metrics: [
                  _Metric(
                    'Films',
                    available(counts['movie']!),
                    Icons.movie_outlined,
                    palette.statRed,
                  ),
                  _Metric(
                    'Séries',
                    available(counts['tv']!),
                    Icons.live_tv_outlined,
                    palette.statBlue,
                  ),
                  _Metric(
                    'Animes',
                    available(counts['anime']!),
                    Icons.animation_outlined,
                    palette.statPurple,
                  ),
                  _Metric(
                    'Mangas',
                    available(counts['manga']!),
                    Icons.menu_book_outlined,
                    palette.statOrange,
                  ),
                  _Metric(
                    'Comics',
                    available(counts['comic']!),
                    Icons.collections_bookmark_outlined,
                    palette.statCyan,
                  ),
                  _Metric(
                    'Favoris',
                    available(favorites),
                    Icons.favorite_border,
                    palette.statPink,
                  ),
                  if (unknownState > 0)
                    _Metric(
                      'État à préciser',
                      '$unknownState',
                      Icons.help_outline,
                      palette.textSecondary,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _DashboardCard(
              title: 'Progression',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    progressionStatus,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _MetricGrid(
                    metrics: [
                      _Metric(
                        'XP',
                        verified(progression.totalXp),
                        Icons.star_rounded,
                        palette.accentGold,
                      ),
                      _Metric(
                        'Niveau',
                        verified(progression.currentLevel),
                        Icons.military_tech_rounded,
                        palette.primary,
                      ),
                      _Metric(
                        'Jours consécutifs',
                        verified(progression.currentStreak),
                        Icons.local_fire_department_rounded,
                        palette.statOrange,
                      ),
                    ],
                  ),
                  if (progression.hasConfirmedStats) ...[
                    const SizedBox(height: 16),
                    LinearProgressIndicator(
                      value: progression.levelProgress.clamp(0.0, 1.0),
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(12),
                      color: palette.primary,
                      backgroundColor: palette.surfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Encore ${progression.xpToNextLevel} XP avant le niveau ${progression.currentLevel + 1}',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            _DashboardCard(
              title: 'Durée catalogue des films',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    knownFilmDurations > 0 ? _formatDuration(filmMinutes) : '—',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 30,
                      color: palette.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    hasAvailableData
                        ? '$knownFilmDurations/${counts['movie']} films avec durée renseignée.'
                        : 'Durées non confirmées.',
                    style:
                        TextStyle(color: palette.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Somme des durées catalogue, pas le temps réellement visionné.',
                    style: TextStyle(color: palette.textTertiary, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatDuration(int minutes) {
    final hours = minutes ~/ 60;
    final remaining = minutes % 60;
    return hours == 0
        ? '${remaining}m'
        : remaining == 0
            ? '${hours}h'
            : '${hours}h ${remaining}m';
  }
}

class _DashboardCard extends StatelessWidget {
  const _DashboardCard({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: context.palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: context.palette.textPrimary,
              ),
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      );
}

class _Metric {
  const _Metric(this.label, this.value, this.icon, this.color);
  final String label;
  final String value;
  final IconData icon;
  final Color color;
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.metrics});
  final List<_Metric> metrics;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final large = MediaQuery.textScalerOf(context).scale(16) > 21;
        final columns = large
            ? (constraints.maxWidth >= 360 ? 2 : 1)
            : (constraints.maxWidth >= 310 ? 3 : 2);
        final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
        return Column(
          children: [
            for (var start = 0; start < metrics.length; start += columns) ...[
              if (start > 0) const SizedBox(height: 8),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = start;
                        i < metrics.length && i < start + columns;
                        i++) ...[
                      if (i > start) const SizedBox(width: 8),
                      SizedBox(
                        width: width,
                        child: _MetricTile(metric: metrics[i]),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.metric});
  final _Metric metric;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.palette.surfaceVariant.withValues(alpha: .45),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(metric.icon, color: metric.color, size: 20),
            const SizedBox(height: 7),
            Text(
              metric.value,
              key: ValueKey('dashboard-metric-${metric.label}'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: context.palette.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              metric.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.palette.textSecondary,
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
}
