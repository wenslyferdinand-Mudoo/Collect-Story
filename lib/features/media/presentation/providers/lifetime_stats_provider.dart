import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/datasources/remote/backend_api_service.dart';
import '../models/media_details_model.dart';
import '../../../../domain/entities/collection_item_entity.dart';
import '../../../../presentation/providers/collection_provider.dart';

/// Comprehensive lifetime statistics computed from the user's collection
/// and viewing history.  All numbers are derived client-side from data
/// already loaded by other providers — no extra network round-trip needed.
class LifetimeStats {
  const LifetimeStats({
    this.totalWatchTimeMinutes = 0,
    this.moviesWatched = 0,
    this.seriesFinished = 0,
    this.animeFinished = 0,
    this.mangaRead = 0,
    this.comicsRead = 0,
    this.totalViewings = 0,
    this.averageScore = 0.0,
    this.mostRewatchedTitle,
    this.mostRewatchedCount = 0,
    this.mostActiveDay,
    this.mostActiveYear,
    this.mostActiveYearCount = 0,
    this.favoriteGenre,
    this.favoriteGenreCount = 0,
    this.favoriteStudio,
    this.favoriteStudioCount = 0,
    this.totalItems = 0,
    this.totalFavorites = 0,
    this.totalReviews = 0,
    this.genreBreakdown = const {},
    this.yearlyBreakdown = const {},
    this.weekdayBreakdown = const [0, 0, 0, 0, 0, 0, 0],
    this.contentDistribution = const {},
  });

  final int totalWatchTimeMinutes;
  final int moviesWatched;
  final int seriesFinished;
  final int animeFinished;
  final int mangaRead;
  final int comicsRead;
  final int totalViewings;
  final double averageScore;
  final String? mostRewatchedTitle;
  final int mostRewatchedCount;
  final String? mostActiveDay;
  final int? mostActiveYear;
  final int mostActiveYearCount;
  final String? favoriteGenre;
  final int favoriteGenreCount;
  final String? favoriteStudio;
  final int favoriteStudioCount;
  final int totalItems;
  final int totalFavorites;
  final int totalReviews;
  final Map<String, int> genreBreakdown;
  final Map<int, int> yearlyBreakdown;
  final List<int> weekdayBreakdown;
  final Map<String, int> contentDistribution;

  String get formattedWatchTime {
    if (totalWatchTimeMinutes <= 0) return '0 min';
    final hours = totalWatchTimeMinutes ~/ 60;
    final mins = totalWatchTimeMinutes % 60;
    if (hours <= 0) return '$mins min';
    if (hours < 24) return '${hours}h ${mins}min';
    final days = hours ~/ 24;
    final remHours = hours % 24;
    return '${days}j ${remHours}h';
  }
}

class LifetimeStatsNotifier extends StateNotifier<AsyncValue<LifetimeStats>> {
  LifetimeStatsNotifier(this._ref)
      : super(const AsyncValue.loading()) {
    _ref.listen<CollectionState>(collectionProvider, (_, __) => _compute());
  }

  final Ref _ref;

  Future<void> _compute() async {
    try {
      final collection = _ref.read(collectionProvider);
      final items = collection.items;

      // Load all viewing history from backend
      List<ViewingHistoryEntryModel> entries = [];
      try {
        final api = BackendApiService();
        final res = await api.getViewingHistory(limit: 500);
        entries = (res.data ?? [])
            .whereType<Map<String, dynamic>>()
            .map(ViewingHistoryEntryModel.fromJson)
            .toList();
      } catch (e) {
        if (kDebugMode) print('[LifetimeStats] viewing history load failed: $e');
      }

      var totalWatchTime = 0;
      var moviesWatched = 0;
      var seriesFinished = 0;
      var animeFinished = 0;
      var mangaRead = 0;
      var comicsRead = 0;
      var totalFavorites = 0;
      var totalReviews = 0;

      final genreCount = <String, int>{};
      final yearCount = <int, int>{};
      final weekdayCount = List<int>.filled(7, 0);
      final rewatchCount = <String, int>{};
      final rewatchTitles = <String, String>{};
      final scores = <double>[];

      // Process collection items
      for (final item in items) {
        final type = _normalizeType(item.contentType);

        switch (type) {
          case 'movie':
            moviesWatched++;
            totalWatchTime += 120;
            break;
          case 'series':
            seriesFinished++;
            totalWatchTime += 480;
            break;
          case 'anime':
            animeFinished++;
            totalWatchTime += 300;
            break;
          case 'manga':
            mangaRead++;
            break;
          case 'comic':
            comicsRead++;
            break;
        }

        if (item.isFavorite) totalFavorites++;
        if (item.hasReview) totalReviews++;

        for (final genre in item.content?.genres ?? const <String>[]) {
          final g = genre.trim();
          if (g.isEmpty) continue;
          genreCount[g] = (genreCount[g] ?? 0) + 1;
        }

        final sourceDate = item.watchedDate ?? item.addedAt;
        if (sourceDate != null) {
          yearCount[sourceDate.year] =
              (yearCount[sourceDate.year] ?? 0) + 1;
          weekdayCount[sourceDate.weekday - 1] += 1;
        }

        if (item.isRewatched || (item.rewatchCount ?? 0) > 0) {
          final count = (item.rewatchCount ?? 1) + 1;
          rewatchCount[item.contentId] = count;
          rewatchTitles[item.contentId] = item.title;
        }
      }

      // Process viewing history entries
      for (final entry in entries) {
        final type = _normalizeType(entry.contentType);
        switch (type) {
          case 'movie':
            totalWatchTime += 120;
            break;
          case 'series':
            totalWatchTime += 480;
            break;
          case 'anime':
            totalWatchTime += 300;
            break;
        }

        if (entry.score != null && entry.score! > 0) {
          scores.add(entry.score!.toDouble());
        }

        if (entry.viewingDate != null) {
          final parsed = DateTime.tryParse(entry.viewingDate!);
          if (parsed != null) {
            weekdayCount[parsed.weekday - 1] += 1;
            yearCount[parsed.year] =
                (yearCount[parsed.year] ?? 0) + 1;
          }
        }
      }

      // Compute aggregates
      final avgScore = scores.isEmpty
          ? 0.0
          : scores.reduce((a, b) => a + b) / scores.length;

      // Most rewatched
      String? mostRewatchedTitle;
      var mostRewatchedCount = 0;
      for (final entry in rewatchCount.entries) {
        if (entry.value > mostRewatchedCount) {
          mostRewatchedCount = entry.value;
          mostRewatchedTitle = rewatchTitles[entry.key];
        }
      }

      // Most active day (weekday)
      const dayNames = [
        'Lundi',
        'Mardi',
        'Mercredi',
        'Jeudi',
        'Vendredi',
        'Samedi',
        'Dimanche',
      ];
      var maxDayIdx = 0;
      for (var i = 1; i < 7; i++) {
        if (weekdayCount[i] > weekdayCount[maxDayIdx]) maxDayIdx = i;
      }
      final mostActiveDay =
          weekdayCount[maxDayIdx] > 0 ? dayNames[maxDayIdx] : null;

      // Most active year
      int? mostActiveYear;
      var mostActiveYearCount = 0;
      for (final entry in yearCount.entries) {
        if (entry.value > mostActiveYearCount) {
          mostActiveYearCount = entry.value;
          mostActiveYear = entry.key;
        }
      }

      // Favorite genre
      String? favGenre;
      var favGenreCount = 0;
      for (final entry in genreCount.entries) {
        if (entry.value > favGenreCount) {
          favGenreCount = entry.value;
          favGenre = entry.key;
        }
      }

      final contentDistribution = <String, int>{
        'Films': moviesWatched,
        'Séries': seriesFinished,
        'Animes': animeFinished,
        'Mangas': mangaRead,
        'Comics': comicsRead,
      };

      state = AsyncValue.data(LifetimeStats(
        totalWatchTimeMinutes: totalWatchTime,
        moviesWatched: moviesWatched,
        seriesFinished: seriesFinished,
        animeFinished: animeFinished,
        mangaRead: mangaRead,
        comicsRead: comicsRead,
        totalViewings: entries.length,
        averageScore: avgScore,
        mostRewatchedTitle: mostRewatchedTitle,
        mostRewatchedCount: mostRewatchedCount,
        mostActiveDay: mostActiveDay,
        mostActiveYear: mostActiveYear,
        mostActiveYearCount: mostActiveYearCount,
        favoriteGenre: favGenre,
        favoriteGenreCount: favGenreCount,
        totalItems: items.length,
        totalFavorites: totalFavorites,
        totalReviews: totalReviews,
        genreBreakdown: genreCount,
        yearlyBreakdown: yearCount,
        weekdayBreakdown: weekdayCount,
        contentDistribution: contentDistribution,
      ));
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  String _normalizeType(String type) {
    final t = type.toLowerCase();
    if (t == 'tv' || t == 'series') return 'series';
    return t;
  }
}

final lifetimeStatsProvider =
    StateNotifierProvider<LifetimeStatsNotifier, AsyncValue<LifetimeStats>>(
  (ref) => LifetimeStatsNotifier(ref),
);
