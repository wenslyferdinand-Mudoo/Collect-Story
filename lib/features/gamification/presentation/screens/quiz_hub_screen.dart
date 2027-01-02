import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_theme.dart';
import '../providers/quiz_catalog_provider.dart';

const _supportedQuizTypes = {'movie', 'tv', 'anime', 'manga', 'comic'};
String? _nonEmptyText(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;
int? _nonNegativeInt(Object? value) =>
    value is int && value >= 0 ? value : null;
bool _canOpenQuiz(QuizEntry quiz) =>
    quiz['available'] == true &&
    _nonEmptyText(quiz['id']) != null &&
    _nonEmptyText(quiz['content_id']) != null &&
    _supportedQuizTypes.contains(canonicalQuizType(quiz['content_type']));

/// Quiz Studio — catalogue des quiz avec historique (réf. Kotlin
/// `QuizHubContent`).
class QuizHubScreen extends ConsumerStatefulWidget {
  const QuizHubScreen({super.key});

  @override
  ConsumerState<QuizHubScreen> createState() => _QuizHubScreenState();
}

class _QuizHubScreenState extends ConsumerState<QuizHubScreen> {
  static const _filters = [
    ('Tout', ''),
    ('Films', 'movie'),
    ('Séries', 'tv'),
    ('Anime', 'anime'),
    ('Manga', 'manga'),
    ('Comics', 'comic'),
  ];

  String _selectedType = '';

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(quizCatalogProvider);

    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: AppBar(
        backgroundColor: context.palette.background,
        title: const Text('Quiz Studio'),
      ),
      body: catalogAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Impossible de charger les quiz.',
                  style: TextStyle(color: context.palette.textSecondary),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () =>
                      ref.read(quizCatalogProvider.notifier).refresh(),
                  child: const Text('Réessayer'),
                ),
              ],
            ),
          ),
        ),
        data: (catalog) {
          final attempts = catalog.attempts;
          final avg = catalog.hasConfirmedScores && attempts.isNotEmpty
              ? (attempts.fold<int>(0, (sum, a) => sum + (a['score'] as int)) /
                      attempts.length)
                  .round()
              : null;
          final perfect = catalog.hasConfirmedScores
              ? attempts.where((a) => a['score'] == 100).length
              : null;
          final totalXp = catalog.hasConfirmedXp
              ? attempts.fold<int>(0, (sum, a) => sum + (a['xp_earned'] as int))
              : null;
          final quizzes = _selectedType.isEmpty
              ? catalog.quizzes
              : catalog.quizzes
                  .where(
                    (q) =>
                        canonicalQuizType(q['content_type']) == _selectedType,
                  )
                  .toList();

          return RefreshIndicator(
            onRefresh: () => ref.read(quizCatalogProvider.notifier).refresh(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.palette.surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final scale =
                          MediaQuery.textScalerOf(context).scale(16) / 16;
                      final columns =
                          constraints.maxWidth >= 300 && scale <= 1.3 ? 4 : 2;
                      const gap = 8.0;
                      final width =
                          (constraints.maxWidth - gap * (columns - 1)) /
                              columns;
                      final metrics = [
                        (
                          'Joués',
                          catalog.attemptsComplete
                              ? '${attempts.length}'
                              : '${attempts.length}+'
                        ),
                        ('Précision', avg == null ? '—' : '$avg%'),
                        ('Parfaits', perfect == null ? '—' : '$perfect'),
                        ('XP Quiz', totalXp == null ? '—' : '+$totalXp'),
                      ];
                      return Wrap(
                        spacing: gap,
                        runSpacing: 12,
                        children: [
                          for (final (label, value) in metrics)
                            SizedBox(
                              width: width,
                              child: _Kpi(label: label, value: value),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                if (!catalog.quizzesComplete ||
                    !catalog.attemptsComplete ||
                    !catalog.hasConfirmedScores ||
                    !catalog.hasConfirmedXp)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      'Catalogue ou historique partiellement confirmé. Les totaux non confirmés ne sont pas affichés.',
                      style: TextStyle(color: context.palette.textSecondary),
                    ),
                  ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final (label, type) in _filters)
                      ChoiceChip(
                        label: Text(label),
                        selected: _selectedType == type,
                        showCheckmark: false,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        visualDensity: VisualDensity.standard,
                        onSelected: (_) => setState(() => _selectedType = type),
                        selectedColor: context.palette.primary,
                        backgroundColor: context.palette.surface,
                        labelStyle: TextStyle(
                          color: _selectedType == type
                              ? Colors.white
                              : context.palette.textSecondary,
                          fontSize: 13,
                          fontWeight: _selectedType == type
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                if (quizzes.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: Text(
                        catalog.quizzesComplete
                            ? 'Aucun quiz dans cette catégorie.'
                            : 'Aucun quiz chargé dans cette catégorie.',
                        style: TextStyle(color: context.palette.textTertiary),
                      ),
                    ),
                  )
                else
                  ...quizzes.map(
                    (quiz) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _QuizCard(
                        quiz: quiz,
                        bestScore:
                            catalog.bestScoreFor(quiz['id']?.toString() ?? ''),
                        attemptKnown: attempts
                            .any((attempt) => attempt['quiz_id'] == quiz['id']),
                        historyComplete: catalog.attemptsComplete,
                        onTap: !_canOpenQuiz(quiz)
                            ? null
                            : () => context.push(
                                  '/quiz/${Uri.encodeComponent(quiz['content_id'].toString())}?type=${Uri.encodeQueryComponent(canonicalQuizType(quiz['content_type'])!)}',
                                  extra: quiz,
                                ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: context.palette.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(color: context.palette.textTertiary, fontSize: 11),
        ),
      ],
    );
  }
}

class _QuizCard extends StatelessWidget {
  const _QuizCard({
    required this.quiz,
    required this.bestScore,
    required this.attemptKnown,
    required this.historyComplete,
    required this.onTap,
  });

  final QuizEntry quiz;
  final int? bestScore;
  final bool attemptKnown;
  final bool historyComplete;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final typeColors = {
      'movie': context.palette.primary,
      'tv': context.palette.accentBlue,
      'anime': context.palette.accentPurple,
      'manga': context.palette.accentPink,
      'comic': context.palette.accentOrange,
    };
    final type = canonicalQuizType(quiz['content_type']) ?? '';
    final accent = typeColors[type] ?? context.palette.accentCyan;
    final total = _nonNegativeInt(quiz['total_questions']);
    final difficulty = _nonEmptyText(quiz['difficulty_level']);
    final minutes = _nonNegativeInt(quiz['estimated_minutes']);
    final category = _nonEmptyText(quiz['category_label']) ??
        (type.isEmpty ? 'Type non renseigné' : type.toUpperCase());

    final (badgeText, badgeColor) = onTap == null
        ? ('Indisponible', context.palette.textTertiary)
        : switch (bestScore) {
            null => (
                attemptKnown
                    ? 'Résultat enregistré'
                    : historyComplete
                        ? 'Nouveau'
                        : 'À confirmer',
                context.palette.primary
              ),
            100 => ('100% ★', context.palette.accentGreen),
            final score => ('Record $score%', context.palette.accentGold),
          };

    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Material(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 78,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: accent.withValues(alpha: 0.4)),
                  ),
                  child: Icon(_typeIcon(type), color: accent, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(
                            category,
                            style: TextStyle(
                              color: context.palette.textTertiary,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            badgeText,
                            style: TextStyle(
                              color: badgeColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _nonEmptyText(quiz['title']) ?? 'Quiz sans titre',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.palette.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _nonEmptyText(quiz['description']) ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.palette.textSecondary,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${total ?? '—'} questions'
                        '${difficulty != null ? '  •  $difficulty' : ''}'
                        '${minutes != null ? '  •  ~$minutes min' : ''}',
                        style: TextStyle(
                          color: context.palette.textTertiary,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static IconData _typeIcon(String type) => switch (type) {
        'movie' => Icons.movie_outlined,
        'tv' => Icons.tv_outlined,
        'anime' => Icons.animation_outlined,
        'manga' => Icons.menu_book_outlined,
        'comic' => Icons.auto_stories_outlined,
        _ => Icons.quiz_outlined,
      };
}
