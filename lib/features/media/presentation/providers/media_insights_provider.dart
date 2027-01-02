import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/media_details_model.dart';

/// Rule-based MVP insights for the personal experience section.
/// AI-ready: replace with a future ML model without changing the UI.
class MediaInsightsProvider {
  List<String> buildInsights({
    required MediaDetailsModel media,
    required List<ViewingHistoryEntryModel> history,
    bool historyComplete = true,
  }) {
    final insights = <String>[];
    final reactions = <String>{};
    var totalScore = 0;
    var scoredCount = 0;
    for (final entry in history) {
      reactions.addAll(entry.emotionalReactions);
      if (entry.score != null) {
        totalScore += entry.score!;
        scoredCount++;
      }
    }

    final avgScore = scoredCount > 0 ? totalScore / scoredCount : null;
    final genres = media.genres.map((g) => g.toLowerCase()).toSet();

    if (history.isEmpty) {
      insights.add(
          'Ajoute une première expérience pour obtenir des insights personnalisés.',);
      return insights;
    }

    if (avgScore != null) {
      if (avgScore >= 8) {
        insights
            .add('Tu aimes énormément ce contenu. C’est un coup de cœur ❤️');
      } else if (avgScore >= 6) {
        insights.add('Tu as apprécié ce contenu dans l’ensemble.');
      } else if (avgScore < 5) {
        insights.add('Ce contenu ne semble pas t’avoir convaincu.');
      }
    }

    if (reactions.contains('masterpiece') || reactions.contains('loved')) {
      insights.add('Tu as été marqué par cette œuvre.');
    }
    if (reactions.contains('rewatch')) {
      insights.add('Tu aimes le revoir/réécouter.');
    }
    if (reactions.contains('recommend to friends')) {
      insights.add('Tu le recommandes à ton entourage.');
    }

    if (genres.contains('adventure') || genres.contains('action')) {
      insights.add('Les aventures et l’action te plaisent.');
    }
    if (genres.contains('drama') || genres.contains('thriller')) {
      insights.add('Tu apprécies les récits intenses et émotionnels.');
    }
    if (genres.contains('romance')) {
      insights.add('Tu es sensible aux histoires romantiques.');
    }
    if (genres.contains('science fiction') || genres.contains('sci-fi')) {
      insights.add('Tu aimes la science-fiction et les univers futuristes.');
    }

    if (history.length > 1) {
      insights.add(historyComplete
          ? 'Tu as ${history.length} expériences enregistrées pour ce contenu.'
          : 'Au moins ${history.length} expériences chargées pour ce contenu.',);
    }

    return insights;
  }
}

final mediaInsightsProvider = Provider<MediaInsightsProvider>(
  (ref) => MediaInsightsProvider(),
);
