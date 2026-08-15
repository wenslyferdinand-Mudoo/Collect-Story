import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/tmdb_image.dart';
import '../../../../domain/entities/collection_item_entity.dart';
import '../../../../presentation/providers/collection_provider.dart';
import '../widgets/collection.dart';

class CollectionScreen extends ConsumerStatefulWidget {
  const CollectionScreen({super.key});

  @override
  ConsumerState<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends ConsumerState<CollectionScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(collectionProvider.notifier).initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(collectionProvider);
    final all = state.items;

    final isBusy = state.isLoading && all.isEmpty;
    final hasError = state.error != null && all.isEmpty;
    final isEmpty = !isBusy && !hasError && all.isEmpty;

    final kpis = _kpis(state, all);
    final progress = _progressCounts(all);
    final smart = _smartCollections(all);
    final recent = _recentItems(all);
    final genres = _topGenres(all);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          const SliverToBoxAdapter(child: CollectionHeader()),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
          const SliverToBoxAdapter(child: CategoryFilterRow()),
          if (isBusy) _loadingSliver(),
          if (hasError)
            CollectionError(
              message: state.error!,
              onRetry: () => ref.read(collectionProvider.notifier).refresh(),
            ),
          if (!isBusy && !hasError && !isEmpty) ...[
            KpiGrid(
              total: kpis.total,
              avgRating: kpis.avgRating,
              totalWatchMinutes: kpis.totalWatchMinutes,
              activeDays: kpis.activeDays,
              favorites: kpis.favorites,
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
            CollectionProgressCard(
              watched: progress.watched,
              toWatch: progress.toWatch,
              abandoned: progress.abandoned,
              customList: progress.customList,
              total: progress.total,
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 26)),
            const SectionTitleSliver(
              title: 'Collections intelligentes',
              cta: 'Voir tout',
              onTap: _stub,
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 10)),
            SliverToBoxAdapter(child: SmartCollectionsRow(smart: smart)),
            const SliverToBoxAdapter(child: SizedBox(height: 26)),
            const SectionTitleSliver(
              title: 'Récents',
              cta: 'Voir tout',
              onTap: _stub,
            ),
            SliverToBoxAdapter(child: RecentItemsRow(recent: recent)),
            const SliverToBoxAdapter(child: SizedBox(height: 26)),
            const SectionTitleSliver(
              title: 'Genres les plus regardés',
              cta: 'Voir tout',
              onTap: _stub,
            ),
            SliverToBoxAdapter(child: TopGenresRow(genres: genres)),
            const SliverToBoxAdapter(child: SizedBox(height: 108)),
          ],
          if (isEmpty) const CollectionEmpty(),
          const SliverToBoxAdapter(child: SizedBox(height: 108)),
        ],
      ),
    );
  }

  Widget _loadingSliver() {
    return SliverToBoxAdapter(
      child: Container(
        height: 200,
        alignment: Alignment.center,
        child: const CircularProgressIndicator(color: AppColors.primary),
      ),
    );
  }

  static void _stub() {}

  _KpiResult _kpis(CollectionState state, List<CollectionItemEntity> items) {
    final ratings = items
        .where((i) => i.content?.rating != null && i.content!.rating! > 0)
        .map((i) => i.content!.rating!)
        .toList();
    final avgRating = ratings.isEmpty
        ? 0.0
        : ratings.reduce((a, b) => a + b) / ratings.length;
    final totalWatchMinutes = items.fold<int>(
      0,
      (sum, i) => sum + (i.content?.runtime ?? 0) ~/ math.max(1, 60),
    );
    final activeDays = items
        .where((i) => i.watchedDate != null)
        .map((i) => i.watchedDate!.toIso8601String().split('T').first)
        .toSet()
        .length;

    return _KpiResult(
      total: items.length,
      avgRating: avgRating,
      totalWatchMinutes: totalWatchMinutes,
      activeDays: activeDays,
      favorites: state.favorites.length,
    );
  }

  _ProgressResult _progressCounts(List<CollectionItemEntity> items) {
    return _ProgressResult(
      watched: items.where((i) => i.watchedDate != null).length,
      toWatch: items.where((i) => i.watchlist).length,
      abandoned: items.where(_isAbandoned).length,
      customList: items.where((i) => i.hasMemoryTag).length,
      total: math.max(1, items.length),
    );
  }

  bool _isAbandoned(CollectionItemEntity item) {
    if (item.watchedDate != null) return false;
    if (item.updatedAt == null || item.addedAt == null) return false;
    final age = DateTime.now().difference(item.updatedAt!).inDays;
    final noProgress = item.rating == null || item.rating!.isEmpty;
    return age > 90 && noProgress;
  }

  List<SmartCollectionData> _smartCollections(List<CollectionItemEntity> items) {
    final favorites = items.where((i) => i.isFavorite).toList();
    final top = items.toList()
      ..sort((a, b) {
        final ar = a.content?.rating ?? 0;
        final br = b.content?.rating ?? 0;
        return br.compareTo(ar);
      });
    final recents = items.toList()
      ..sort((a, b) {
        final ad = a.addedAt;
        final bd = b.addedAt;
        if (ad == null && bd == null) return 0;
        if (ad == null) return 1;
        if (bd == null) return -1;
        return bd.compareTo(ad);
      });
    final rewatches = items.where((i) => (i.rewatchCount ?? 0) > 1).toList();

    return [
      SmartCollectionData(
        title: 'Favoris',
        subtitle: '${favorites.length} contenus',
        count: favorites.length,
        coverUrl: TmdbImage.poster(
          favorites.isEmpty ? null : favorites.first.content?.posterPath,
        ),
        accent: const Color(0xFFFF445A),
      ),
      SmartCollectionData(
        title: 'Top notés',
        subtitle: 'Les mieux notés',
        count: top.take(5).length,
        coverUrl: TmdbImage.poster(
          top.isEmpty ? null : top.first.content?.posterPath,
        ),
        accent: const Color(0xFFFCC419),
      ),
      SmartCollectionData(
        title: 'Récents',
        subtitle: 'Ajoutés récemment',
        count: recents.take(12).length,
        coverUrl: TmdbImage.poster(
          recents.isEmpty ? null : recents.first.content?.posterPath,
        ),
        accent: const Color(0xFFFF3B30),
      ),
      SmartCollectionData(
        title: 'À revoir',
        subtitle: 'Mes rewatches',
        count: rewatches.length,
        coverUrl: TmdbImage.poster(
          rewatches.isEmpty ? null : rewatches.first.content?.posterPath,
        ),
        accent: const Color(0xFF00C2FF),
      ),
    ];
  }

  List<CollectionItemEntity> _recentItems(List<CollectionItemEntity> items) {
    return items.toList()
      ..sort((a, b) {
        final ad = a.addedAt;
        final bd = b.addedAt;
        if (ad == null && bd == null) return 0;
        if (ad == null) return 1;
        if (bd == null) return -1;
        return bd.compareTo(ad);
      });
  }

  List<GenreData> _topGenres(List<CollectionItemEntity> items) {
    final counts = <String, int>{};
    for (final item in items) {
      for (final genre in item.content?.genres ?? const <String>[]) {
        final key = genre.trim();
        if (key.isEmpty) continue;
        counts[key] = (counts[key] ?? 0) + 1;
      }
    }
    if (counts.isEmpty) {
      return const [
        GenreData('Action', 0.0, Color(0xFFFF375F)),
        GenreData('Thriller', 0.0, Color(0xFFFF9F0A)),
        GenreData('Science-fiction', 0.0, Color(0xFF32D74B)),
        GenreData('Aventure', 0.0, Color(0xFF0A84FF)),
        GenreData('Drame', 0.0, Color(0xFFBF5AF2)),
      ];
    }
    final total = counts.values.fold<int>(0, (a, b) => a + b);
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    const palette = [
      Color(0xFFFF375F),
      Color(0xFFFF9F0A),
      Color(0xFF32D74B),
      Color(0xFF0A84FF),
      Color(0xFFBF5AF2),
    ];
    return List.generate(
      sorted.take(5).length,
      (i) => GenreData(
        sorted[i].key,
        total == 0 ? 0 : sorted[i].value / total,
        palette[i % palette.length],
      ),
    );
  }
}

class _KpiResult {
  const _KpiResult({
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
}

class _ProgressResult {
  const _ProgressResult({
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
}
