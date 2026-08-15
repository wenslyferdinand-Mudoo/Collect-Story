import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../media/presentation/providers/lifetime_stats_provider.dart';

class LifetimeDashboardScreen extends ConsumerWidget {
  const LifetimeDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(lifetimeStatsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: const Text(
          'Tableau de bord Lifetime',
          style: TextStyle(color: AppColors.textPrimary),
        ),
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
      ),
      body: statsAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
        error: (e, _) => Center(
          child: Text(
            'Erreur: $e',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ),
        data: (stats) => RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () async => ref.invalidate(lifetimeStatsProvider),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _HeroCard(stats: stats),
              const SizedBox(height: 16),
              _SectionTitle(label: 'Mes contenus'),
              const SizedBox(height: 10),
              _ContentGrid(stats: stats),
              const SizedBox(height: 16),
              _SectionTitle(label: 'Visionnage'),
              const SizedBox(height: 10),
              _ViewingRow(stats: stats),
              const SizedBox(height: 16),
              _SectionTitle(label: 'Notes & Avis'),
              const SizedBox(height: 10),
              _RatingsRow(stats: stats),
              const SizedBox(height: 16),
              _SectionTitle(label: 'Préférences'),
              const SizedBox(height: 10),
              _PreferenceCards(stats: stats),
              const SizedBox(height: 16),
              _SectionTitle(label: 'Activité'),
              const SizedBox(height: 10),
              _ActivityCards(stats: stats),
              const SizedBox(height: 16),
              _SectionTitle(label: 'Répartition par genre'),
              const SizedBox(height: 10),
              _GenreBreakdown(stats: stats),
              const SizedBox(height: 16),
              _SectionTitle(label: 'Évolution par année'),
              const SizedBox(height: 10),
              _YearBreakdown(stats: stats),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Hero Card — total watch time
// ─────────────────────────────────────────────────────────────────────────

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.stats});
  final LifetimeStats stats;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, Color(0xFF7C4DFF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Temps total regardé',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            stats.formattedWatchTime,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 36,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _HeroPill(label: '${stats.totalItems} éléments'),
              _HeroPill(label: '${stats.totalViewings} visionnages'),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroPill extends StatelessWidget {
  const _HeroPill({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Content Grid — movies, series, anime, manga, comics
// ─────────────────────────────────────────────────────────────────────────

class _ContentGrid extends StatelessWidget {
  const _ContentGrid({required this.stats});
  final LifetimeStats stats;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 3,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 1.0,
      children: [
        _StatTile(
          icon: Icons.movie,
          color: const Color(0xFFE50914),
          value: stats.moviesWatched,
          label: 'Films vus',
        ),
        _StatTile(
          icon: Icons.tv,
          color: const Color(0xFF2196F3),
          value: stats.seriesFinished,
          label: 'Séries terminées',
        ),
        _StatTile(
          icon: Icons.animation,
          color: const Color(0xFFFF6D00),
          value: stats.animeFinished,
          label: 'Animés terminés',
        ),
        _StatTile(
          icon: Icons.menu_book,
          color: const Color(0xFF4CAF50),
          value: stats.mangaRead,
          label: 'Mangas lus',
        ),
        _StatTile(
          icon: Icons.book,
          color: const Color(0xFF9C27B0),
          value: stats.comicsRead,
          label: 'Comics lus',
        ),
        _StatTile(
          icon: Icons.favorite,
          color: const Color(0xFFFF4081),
          value: stats.totalFavorites,
          label: 'Favoris',
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });
  final IconData icon;
  final Color color;
  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.surfaceVariant),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 8),
          Text(
            '$value',
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textTertiary,
              fontSize: 11,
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
// Viewing Row — total viewings, average score
// ─────────────────────────────────────────────────────────────────────────

class _ViewingRow extends StatelessWidget {
  const _ViewingRow({required this.stats});
  final LifetimeStats stats;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _InfoCard(
            icon: Icons.visibility,
            color: AppColors.primary,
            value: '${stats.totalViewings}',
            label: 'Nombre total de visionnages',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _InfoCard(
            icon: Icons.star,
            color: AppColors.accentGold,
            value: stats.averageScore > 0
                ? stats.averageScore.toStringAsFixed(1)
                : 'N/A',
            label: 'Moyenne des notes',
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Ratings Row — reviews, favorites
// ─────────────────────────────────────────────────────────────────────────

class _RatingsRow extends StatelessWidget {
  const _RatingsRow({required this.stats});
  final LifetimeStats stats;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _InfoCard(
            icon: Icons.rate_review,
            color: const Color(0xFF00BCD4),
            value: '${stats.totalReviews}',
            label: 'Reviews écrites',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _InfoCard(
            icon: Icons.repeat,
            color: const Color(0xFFFF9800),
            value: stats.mostRewatchedCount > 0
                ? '${stats.mostRewatchedCount}x'
                : '0',
            label: stats.mostRewatchedTitle ?? 'Œuvre la plus revue',
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Preference Cards — favorite genre, favorite studio
// ─────────────────────────────────────────────────────────────────────────

class _PreferenceCards extends StatelessWidget {
  const _PreferenceCards({required this.stats});
  final LifetimeStats stats;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _PreferenceCard(
          icon: Icons.category,
          color: const Color(0xFF4CAF50),
          title: 'Genre préféré',
          value: stats.favoriteGenre ?? 'Aucun',
          subtitle: stats.favoriteGenreCount > 0
              ? '${stats.favoriteGenreCount} éléments'
              : null,
        ),
        const SizedBox(height: 10),
        if (stats.favoriteStudio != null)
          _PreferenceCard(
            icon: Icons.business,
            color: const Color(0xFF607D8B),
            title: 'Studio préféré',
            value: stats.favoriteStudio!,
            subtitle: '${stats.favoriteStudioCount} éléments',
          ),
      ],
    );
  }
}

class _PreferenceCard extends StatelessWidget {
  const _PreferenceCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
    this.subtitle,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String value;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.surfaceVariant),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      color: color,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Activity Cards — most active day, most active year
// ─────────────────────────────────────────────────────────────────────────

class _ActivityCards extends StatelessWidget {
  const _ActivityCards({required this.stats});
  final LifetimeStats stats;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _InfoCard(
            icon: Icons.calendar_today,
            color: const Color(0xFFE91E63),
            value: stats.mostActiveDay ?? 'N/A',
            label: 'Jour le plus actif',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _InfoCard(
            icon: Icons.date_range,
            color: const Color(0xFF3F51B5),
            value: stats.mostActiveYear != null
                ? '${stats.mostActiveYear}'
                : 'N/A',
            label: stats.mostActiveYearCount > 0
                ? 'Année la plus active (${stats.mostActiveYearCount})'
                : 'Année la plus active',
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Genre Breakdown — horizontal bars
// ─────────────────────────────────────────────────────────────────────────

class _GenreBreakdown extends StatelessWidget {
  const _GenreBreakdown({required this.stats});
  final LifetimeStats stats;

  @override
  Widget build(BuildContext context) {
    final sorted = stats.genreBreakdown.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = sorted.take(6).toList();
    if (top.isEmpty) {
      return const _EmptyHint(text: 'Aucun genre disponible');
    }
    final maxCount = top.first.value;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.surfaceVariant),
      ),
      child: Column(
        children: top.map((e) {
          final pct = (e.value / maxCount).clamp(0.0, 1.0);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 80,
                  child: Text(
                    e.key,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: pct,
                      minHeight: 8,
                      backgroundColor: AppColors.surfaceVariant,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColors.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 28,
                  child: Text(
                    '${e.value}',
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.right,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Year Breakdown — horizontal bars
// ─────────────────────────────────────────────────────────────────────────

class _YearBreakdown extends StatelessWidget {
  const _YearBreakdown({required this.stats});
  final LifetimeStats stats;

  @override
  Widget build(BuildContext context) {
    final sorted = stats.yearlyBreakdown.entries.toList()
      ..sort((a, b) => b.key.compareTo(a.key));
    final top = sorted.take(6).toList();
    if (top.isEmpty) {
      return const _EmptyHint(text: 'Aucune donnée annuelle');
    }
    final maxCount = top.first.value;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.surfaceVariant),
      ),
      child: Column(
        children: top.map((e) {
          final pct = (e.value / maxCount).clamp(0.0, 1.0);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 50,
                  child: Text(
                    '${e.key}',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: pct,
                      minHeight: 8,
                      backgroundColor: AppColors.surfaceVariant,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        Color(0xFF7C4DFF),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 28,
                  child: Text(
                    '${e.value}',
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.right,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Shared widgets
// ─────────────────────────────────────────────────────────────────────────

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: AppColors.textPrimary,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });
  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.surfaceVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textTertiary,
              fontSize: 11,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.surfaceVariant),
      ),
      child: Center(
        child: Text(
          text,
          style: const TextStyle(color: AppColors.textTertiary, fontSize: 13),
        ),
      ),
    );
  }
}
