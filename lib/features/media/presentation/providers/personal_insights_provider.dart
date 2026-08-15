import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/datasources/remote/backend_api_service.dart';
import '../models/media_details_model.dart';

/// Generates real, data-driven insights from the user's entire viewing
/// history — never fake or hardcoded.
class PersonalInsightsNotifier
    extends StateNotifier<AsyncValue<List<PersonalInsight>>> {
  PersonalInsightsNotifier() : super(const AsyncValue.loading()) {
    load();
  }

  final BackendApiService _api = BackendApiService();

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final res = await _api.getViewingHistory(limit: 500);
      final entries = (res.data ?? [])
          .whereType<Map<String, dynamic>>()
          .map(ViewingHistoryEntryModel.fromJson)
          .toList();

      final insights = _buildInsights(entries);
      state = AsyncValue.data(insights);
    } catch (e) {
      if (kDebugMode) print('[PersonalInsights] load failed: $e');
      state = AsyncValue.error(e, StackTrace.current);
    }
  }

  List<PersonalInsight> _buildInsights(List<ViewingHistoryEntryModel> entries) {
    if (entries.isEmpty) return [];

    final insights = <PersonalInsight>[];

    // 1. Total content watched
    final uniqueContent = entries.map((e) => '${e.contentId}:${e.contentType}').toSet();
    insights.add(PersonalInsight(
      icon: '🎬',
      title: '${uniqueContent.length} contenus visionnés',
      description: 'Tu as enregistré ${entries.length} expériences au total.',
    ));

    // 2. Genre preferences from scores
    final genreScores = <String, List<int>>{};
    for (final entry in entries) {
      if (entry.score != null) {
        final key = entry.contentType;
        genreScores.putIfAbsent(key, () => []);
        genreScores[key]!.add(entry.score!);
      }
    }

    // 3. Average score
    final allScores = entries.where((e) => e.score != null).map((e) => e.score!).toList();
    if (allScores.isNotEmpty) {
      final avg = allScores.reduce((a, b) => a + b) / allScores.length;
      if (avg >= 8) {
        insights.add(PersonalInsight(
          icon: '⭐',
          title: 'Très exigeant',
          description: 'Ta note moyenne est ${avg.toStringAsFixed(1)}/10 — tu es un passionné !',
        ));
      } else if (avg >= 6) {
        insights.add(PersonalInsight(
          icon: '👍',
          title: 'Appréciateur',
          description: 'Ta note moyenne est ${avg.toStringAsFixed(1)}/10 — tu sais apprécier.',
        ));
      } else if (avg < 5) {
        insights.add(PersonalInsight(
          icon: '🤔',
          title: 'Critique exigeant',
          description: 'Ta note moyenne est ${avg.toStringAsFixed(1)}/10 — difficile à impressionner !',
        ));
      }
    }

    // 4. Content type distribution
    final typeCount = <String, int>{};
    for (final entry in entries) {
      typeCount[entry.contentType] = (typeCount[entry.contentType] ?? 0) + 1;
    }
    final topType = typeCount.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (topType.isNotEmpty && topType.first.value >= 3) {
      final typeLabel = _typeLabel(topType.first.key);
      insights.add(PersonalInsight(
        icon: '📊',
        title: 'Fan de $typeLabel',
        description: 'Tu as enregistré ${topType.first.value} expériences de type $typeLabel.',
      ));
    }

    // 5. Emotional patterns
    final emotionCount = <String, int>{};
    for (final entry in entries) {
      for (final emotion in entry.emotionalReactions) {
        emotionCount[emotion] = (emotionCount[emotion] ?? 0) + 1;
      }
    }
    final topEmotions = emotionCount.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (topEmotions.isNotEmpty && topEmotions.first.value >= 2) {
      insights.add(PersonalInsight(
        icon: '💭',
        title: 'Émotion récurrente',
        description: 'Tu ressuis souvent : « ${topEmotions.first.key} » (${topEmotions.first.value} fois).',
      ));
    }

    // 6. Memory periods
    final memoryCount = <String, int>{};
    for (final entry in entries) {
      if (entry.memoryTag != null) {
        memoryCount[entry.memoryTag!] = (memoryCount[entry.memoryTag!] ?? 0) + 1;
      }
    }
    if (memoryCount.isNotEmpty) {
      final topMemory = memoryCount.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      insights.add(PersonalInsight(
        icon: '🕰️',
        title: 'Mémoire de ${_memoryLabel(topMemory.first.key)}',
        description: 'Tu as ${topMemory.first.value} souvenirs de cette période.',
      ));
    }

    // 7. Impact score
    final impacts = entries.where((e) => e.impactScore != null).map((e) => e.impactScore!).toList();
    if (impacts.isNotEmpty) {
      final avgImpact = impacts.reduce((a, b) => a + b) / impacts.length;
      if (avgImpact >= 70) {
        insights.add(PersonalInsight(
          icon: '💥',
          title: 'Fort impact émotionnel',
          description: 'Tes contenus t\'ont profondément marqué (impact moyen : ${avgImpact.round()}/100).',
        ));
      } else if (avgImpact >= 40) {
        insights.add(PersonalInsight(
          icon: '✨',
          title: 'Impact modéré',
          description: 'Tes contenus laissent une trace (impact moyen : ${avgImpact.round()}/100).',
        ));
      }
    }

    // 8. Re-watchers
    final contentViewingCount = <String, int>{};
    for (final entry in entries) {
      final key = '${entry.contentId}:${entry.contentType}';
      contentViewingCount[key] = (contentViewingCount[key] ?? 0) + 1;
    }
    final rewatched = contentViewingCount.entries.where((e) => e.value > 1).toList();
    if (rewatched.isNotEmpty) {
      insights.add(PersonalInsight(
        icon: '🔁',
        title: 'Tu aimes revoir',
        description: 'Tu as revu ${rewatched.length} contenu(s) plusieurs fois.',
      ));
    }

    return insights;
  }

  String _typeLabel(String type) {
    switch (type) {
      case 'movie':
        return 'films';
      case 'tv':
      case 'series':
        return 'séries';
      case 'anime':
        return 'animes';
      case 'manga':
        return 'mangas';
      case 'comic':
        return 'comics';
      default:
        return type;
    }
  }

  String _memoryLabel(String tag) {
    switch (tag) {
      case 'childhood':
        return 'l\'enfance';
      case 'adolescence':
        return 'l\'adolescence';
      case 'adulthood':
        return 'l\'âge adulte';
      case 'recent':
        return 'récemment';
      default:
        return tag;
    }
  }
}

class PersonalInsight {
  const PersonalInsight({
    required this.icon,
    required this.title,
    required this.description,
  });
  final String icon;
  final String title;
  final String description;
}

final personalInsightsProvider = StateNotifierProvider<
    PersonalInsightsNotifier, AsyncValue<List<PersonalInsight>>>(
  (ref) => PersonalInsightsNotifier(),
);
