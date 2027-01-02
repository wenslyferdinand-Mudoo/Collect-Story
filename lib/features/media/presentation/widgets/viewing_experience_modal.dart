import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../models/media_details_model.dart';

class ViewingExperienceModal extends StatefulWidget {
  const ViewingExperienceModal({
    super.key,
    this.contentId,
    this.contentType,
    this.title,
    this.posterPath,
    this.existingEntry,
  });

  final String? contentId;
  final String? contentType;
  final String? title;
  final String? posterPath;
  final ViewingHistoryEntryModel? existingEntry;

  @override
  State<ViewingExperienceModal> createState() => _ViewingExperienceModalState();
}

class _ViewingExperienceModalState extends State<ViewingExperienceModal> {
  String? _selectedDateMode;
  DateTime? _exactDate;
  String? _context;
  final Set<String> _emotions = {};
  final _noteController = TextEditingController();
  int? _score;
  double? _impact = 50;
  bool _viewingDateChanged = false;
  bool _isSaving = false;

  static const _dateModes = [
    ('exact', 'Date exacte'),
    ('childhood', 'Enfance'),
    ('adolescence', 'Adolescence'),
    ('adulthood', 'Adulte'),
    ('unknown', 'Inconnue'),
  ];

  static const _contexts = [
    'À la maison',
    'Cinéma',
    'Avec des amis',
    'En famille',
    'En couple',
    'Seul',
    'En voyage',
    'J\'ai oublié',
  ];

  static const _emotionsList = [
    'J\'ai aimé',
    'J\'ai adoré',
    'Chef-d\'œuvre',
    'J\'ai détesté',
    'Surcoté',
    'Sous-coté',
    'Inspirant',
    'Traumatique',
    'Confus',
    'À revoir',
    'À recommander',
    'Pour les enfants',
  ];

  @override
  void initState() {
    super.initState();
    final existing = widget.existingEntry;
    if (existing != null) {
      _exactDate = DateTime.tryParse(existing.viewingDate ?? '');
      _selectedDateMode = _exactDate != null
          ? 'exact'
          : (_dateModes.any((mode) => mode.$1 == existing.viewingDate)
              ? existing.viewingDate
              : null);
      _context = existing.viewingContext;
      _emotions.addAll(existing.emotionalReactions);
      _noteController.text = existing.personalNote ?? '';
      _score = existing.score;
      _impact = existing.impactScore?.toDouble();
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final firstDate = DateTime(1950);
    final lastDate = DateTime.now();
    final existingDate = _exactDate;
    final initialDate = existingDate != null &&
            !existingDate.isBefore(firstDate) &&
            !existingDate.isAfter(lastDate)
        ? existingDate
        : lastDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: 'Sélectionner une date',
      cancelText: 'Annuler',
      confirmText: 'Confirmer',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: context.palette.primary,
              ),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _exactDate = picked;
        _selectedDateMode = 'exact';
        _viewingDateChanged = true;
      });
    }
  }

  String? _buildViewingDate() {
    if (widget.existingEntry != null && !_viewingDateChanged) {
      return widget.existingEntry!.viewingDate;
    }
    if (_selectedDateMode == 'exact') {
      return _exactDate != null
          ? DateFormat('yyyy-MM-dd').format(_exactDate!)
          : null;
    }
    return _selectedDateMode;
  }

  Future<void> _save() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    final date = _buildViewingDate();
    final entry = ViewingHistoryEntryModel(
      id: widget.existingEntry?.id ?? '',
      contentId: widget.existingEntry?.contentId ?? widget.contentId ?? '',
      contentType:
          widget.existingEntry?.contentType ?? widget.contentType ?? '',
      title: widget.existingEntry?.title ?? widget.title ?? '',
      posterPath: widget.existingEntry?.posterPath ?? widget.posterPath,
      viewingDate: date,
      viewingContext: _context,
      emotionalReactions: _emotions.toList(),
      personalNote: _noteController.text.trim().isEmpty
          ? null
          : _noteController.text.trim(),
      score: _score,
      impactScore: _impact?.round(),
      createdAt: widget.existingEntry?.createdAt,
    );
    Navigator.pop(context, entry);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.palette.background,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: DraggableScrollableSheet(
            initialChildSize: 0.85,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            expand: false,
            builder: (context, scrollController) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Column(
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: context.palette.surfaceVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: ListView(
                        controller: scrollController,
                        children: [
                          Text(
                            widget.existingEntry == null
                                ? 'Enregistrer une expérience'
                                : 'Modifier l\'expérience',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: context.palette.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 20),
                          const _SectionTitle('Quand as-tu vu ce contenu ?'),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _dateModes.map((m) {
                              final selected = _selectedDateMode == m.$1;
                              return ChoiceChip(
                                label: Text(m.$2),
                                selected: selected,
                                onSelected: (_) {
                                  if (m.$1 == 'exact') {
                                    _pickDate();
                                  } else {
                                    setState(() {
                                      _selectedDateMode = m.$1;
                                      _viewingDateChanged = true;
                                    });
                                  }
                                },
                                selectedColor: context.palette.primary,
                                labelStyle: TextStyle(
                                  color: selected
                                      ? Colors.white
                                      : context.palette.textSecondary,
                                ),
                                backgroundColor: context.palette.surface,
                              );
                            }).toList(),
                          ),
                          if (_selectedDateMode == 'exact' &&
                              _exactDate != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                DateFormat.yMMMMd('fr_FR').format(_exactDate!),
                                style: TextStyle(
                                  color: context.palette.textSecondary,
                                ),
                              ),
                            ),
                          if (_selectedDateMode == null &&
                              widget.existingEntry?.viewingDate != null &&
                              !_viewingDateChanged)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                widget.existingEntry!.viewingDate!,
                                style: TextStyle(
                                  color: context.palette.textSecondary,
                                ),
                              ),
                            ),
                          const SizedBox(height: 24),
                          const _SectionTitle('Dans quel contexte ?'),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _contexts.map((c) {
                              final selected = _context == c;
                              return ChoiceChip(
                                label: Text(c),
                                selected: selected,
                                onSelected: (_) => setState(() => _context = c),
                                selectedColor: context.palette.primary,
                                labelStyle: TextStyle(
                                  color: selected
                                      ? Colors.white
                                      : context.palette.textSecondary,
                                ),
                                backgroundColor: context.palette.surface,
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 24),
                          const _SectionTitle('Ton ressenti'),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _emotionsList.map((e) {
                              final selected = _emotions.contains(e);
                              return FilterChip(
                                label: Text(e),
                                selected: selected,
                                onSelected: (_) => setState(() {
                                  if (selected) {
                                    _emotions.remove(e);
                                  } else {
                                    _emotions.add(e);
                                  }
                                }),
                                selectedColor: context.palette.primary,
                                labelStyle: TextStyle(
                                  color: selected
                                      ? Colors.white
                                      : context.palette.textSecondary,
                                ),
                                backgroundColor: context.palette.surface,
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 24),
                          const _SectionTitle('Note'),
                          const SizedBox(height: 10),
                          Wrap(
                            children: List.generate(10, (i) {
                              final value = i + 1;
                              final selected = (_score ?? 0) >= value;
                              return Semantics(
                                selected: _score == value,
                                child: IconButton(
                                  tooltip: '$value sur 10',
                                  onPressed: () =>
                                      setState(() => _score = value),
                                  constraints: const BoxConstraints(
                                    minWidth: 48,
                                    minHeight: 48,
                                  ),
                                  padding: const EdgeInsets.all(8),
                                  icon: Icon(
                                    selected ? Icons.star : Icons.star_border,
                                    color: selected
                                        ? context.palette.accentGold
                                        : context.palette.textTertiary,
                                    size: 24,
                                  ),
                                ),
                              );
                            }),
                          ),
                          const SizedBox(height: 24),
                          const _SectionTitle('Impact sur ta vie'),
                          if (_impact == null)
                            Text(
                              'Non renseigné',
                              style: TextStyle(
                                color: context.palette.textSecondary,
                              ),
                            ),
                          const SizedBox(height: 10),
                          Slider(
                            value: (_impact ?? 50).clamp(0, 100).toDouble(),
                            min: 0,
                            max: 100,
                            divisions: 10,
                            activeColor: context.palette.primary,
                            inactiveColor: context.palette.surfaceVariant,
                            label: _impact == null
                                ? 'Non renseigné'
                                : '${_impact!.round()}',
                            semanticFormatterCallback: (v) => _impact == null
                                ? 'Non renseigné'
                                : '${v.round()} sur 100',
                            onChanged: (v) => setState(() => _impact = v),
                            onChangeEnd: (v) {
                              if (_impact == null) setState(() => _impact = v);
                            },
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Text(
                                  'Très faible',
                                  style: context.textStyle(
                                    AppTextStyles.bodySmall.copyWith(
                                      color: context.palette.textTertiary,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Très fort',
                                  textAlign: TextAlign.end,
                                  style: context.textStyle(
                                    AppTextStyles.bodySmall.copyWith(
                                      color: context.palette.textTertiary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          const _SectionTitle('Note personnelle'),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _noteController,
                            maxLines: 4,
                            maxLength: 500,
                            style:
                                TextStyle(color: context.palette.textPrimary),
                            decoration: InputDecoration(
                              hintText: 'Qu\'est-ce qui t\'a marqué ?',
                              hintStyle: TextStyle(
                                color: context.palette.textTertiary
                                    .withValues(alpha: 0.6),
                              ),
                              filled: true,
                              fillColor: context.palette.surface,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                              counterStyle: TextStyle(
                                color: context.palette.textTertiary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _isSaving ? null : _save,
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(0, 52),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                  horizontal: 12,
                                ),
                                backgroundColor: context.palette.primary,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: _isSaving
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2.5,
                                      ),
                                    )
                                  : const Text(
                                      'Enregistrer',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        color: context.palette.textPrimary,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
