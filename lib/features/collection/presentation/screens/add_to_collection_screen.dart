import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/entities/collection_item_entity.dart';
import '../../../../domain/entities/content_entity.dart';
import '../../../../presentation/providers/auth_provider.dart';
import '../../../../presentation/providers/collection_provider.dart';

class AddToCollectionScreen extends ConsumerStatefulWidget {
  const AddToCollectionScreen({
    super.key,
    required this.content,
    this.existingItem,
  });

  final ContentEntity content;
  final CollectionItemEntity? existingItem;

  @override
  ConsumerState<AddToCollectionScreen> createState() =>
      _AddToCollectionScreenState();
}

class _AddToCollectionScreenState extends ConsumerState<AddToCollectionScreen> {
  late final String? _ownerId;

  @override
  void initState() {
    super.initState();
    _ownerId = ref.read(authProvider).user?.id;
  }

  // A title already in the collection is edited: the server keeps the stored
  // values when the same content is added a second time.
  late final CollectionItemEntity? _existing = widget.existingItem ??
      ref
          .read(collectionProvider)
          .items
          .where(
            (i) =>
                i.contentId == widget.content.id &&
                _normalizeType(i.contentType) ==
                    _normalizeType(widget.content.type),
          )
          .firstOrNull;
  late String? _selectedRating = _existing?.rating;
  late String? _selectedMemoryTag = _existing?.memoryTag;
  late final TextEditingController _reviewController =
      TextEditingController(text: _existing?.review ?? '');
  late bool _isFavorite = _existing?.isFavorite ?? false;
  late bool? _watchlist = _existing == null
      ? false
      : _existing!.watchStateKnown
          ? _existing!.watchlist
          : null;
  late final Set<String> _selectedRecommendations = {
    ...?_existing?.recommendations,
  };
  bool _isSaving = false;

  static const _ratings = [
    ('adoré', '😍', 'Adoré'),
    ('aimé', '❤️', 'Aimé'),
    ('bof', '😐', 'Bof'),
    ('détesté', '💔', 'Détesté'),
  ];

  static const _memoryTags = [
    ('enfance', 'Enfance'),
    ('adolescence', 'Ado'),
    ('adulte', 'Adulte'),
    ('voyage', 'Voyage'),
    ('famille', 'Famille'),
    ('soirée', 'Soirée'),
    ('récemment', 'Récemment'),
  ];

  static const _recommendationOptions = [
    'à conseiller',
    'pour amis',
    'pour enfants',
    'privé',
  ];

  bool get _isEdit => _existing != null;

  static String _normalizeType(String type) => type == 'series' ? 'tv' : type;

  @override
  void dispose() {
    _reviewController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _isSaving = true);
    try {
      final uid = _ownerId;
      if (uid == null ||
          uid.isEmpty ||
          ref.read(authProvider).user?.id != uid ||
          FirebaseAuth.instance.currentUser?.uid != uid) {
        throw StateError('Le compte a changé.');
      }
      if (_existing != null && _existing!.userId != uid) {
        throw StateError('Le compte a changé.');
      }
      final review = _reviewController.text.trim();
      final existing = _existing;
      final item = CollectionItemEntity(
        id: existing?.id ?? '',
        userId: uid,
        contentId: widget.content.id,
        contentType: _normalizeType(widget.content.type),
        title: widget.content.title,
        posterPath: widget.content.posterPath,
        content: existing?.content,
        rating: _selectedRating,
        memoryTag: _selectedMemoryTag,
        review: review.isEmpty ? null : review,
        recommendations: _selectedRecommendations.toList(),
        isFavorite: _isFavorite,
        watchlist: _watchlist ?? false,
        watchStateKnown: _watchlist != null,
        // Editing or archiving metadata is not a dated viewing declaration.
        // Preserve only the previously recorded date; history has its own flow.
        watchedDate: existing?.watchedDate,
        isRewatched: existing?.isRewatched ?? false,
        rewatchCount: existing?.rewatchCount ?? 0,
        xpEarned: existing?.xpEarned ?? 0,
        addedAt: existing?.addedAt ?? DateTime.now(),
        quizCompleted: existing?.quizCompleted ?? false,
        quizScore: existing?.quizScore,
      );
      final notifier = ref.read(collectionProvider.notifier);
      if (_isEdit) {
        await notifier.updateItem(item);
      } else {
        await notifier.addToCollection(item);
      }
      if (mounted && ref.read(authProvider).user?.id == _ownerId) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ref.read(collectionProvider).error ==
                  collectionProgressionPendingMessage
                  ? collectionProgressionPendingMessage
                  : _isEdit
                      ? '«${widget.content.title}» mis à jour ! 🎉'
                      : '«${widget.content.title}» ajouté à ta collection ! 🎉',
            ),
            backgroundColor: context.palette.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted && ref.read(authProvider).user?.id == _ownerId) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Modification non confirmée. Réessayez.'),
            backgroundColor: context.palette.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ownerId == null || ref.watch(authProvider).user?.id != _ownerId) {
      return Scaffold(
        appBar: AppBar(title: const Text('Collection')),
        body: const Center(
          child: Text('Le compte a changé. Rouvrez cette page.'),
        ),
      );
    }
    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: AppBar(
        backgroundColor: context.palette.background,
        title: Text(_isEdit ? 'Modifier le souvenir' : 'Ajouter à ma liste'),
        foregroundColor: context.palette.textPrimary,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Content preview
            _ContentPreview(content: widget.content),
            const SizedBox(height: 28),

            // Rating
            const _SectionLabel(label: 'Ton ressenti'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: _ratings.map((r) {
                final isSelected = _selectedRating == r.$1;
                return _ChoiceChip(
                  emoji: r.$2,
                  label: r.$3,
                  selected: isSelected,
                  onTap: () => setState(
                    () => _selectedRating = isSelected ? null : r.$1,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),

            // Memory tag
            const _SectionLabel(label: 'Souvenir associé'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: _memoryTags.map((m) {
                final isSelected = _selectedMemoryTag == m.$1;
                return _ChoiceChip(
                  label: m.$2,
                  selected: isSelected,
                  onTap: () => setState(
                    () => _selectedMemoryTag = isSelected ? null : m.$1,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),

            // Recommendations
            const _SectionLabel(label: 'Recommandation'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: _recommendationOptions.map((opt) {
                final isSelected = _selectedRecommendations.contains(opt);
                return _ChoiceChip(
                  label: opt[0].toUpperCase() + opt.substring(1),
                  selected: isSelected,
                  onTap: () => setState(() {
                    if (isSelected) {
                      _selectedRecommendations.remove(opt);
                    } else {
                      _selectedRecommendations.add(opt);
                    }
                  }),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),

            // Favorite switch
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                    child: Text(
                  'Marquer en favori',
                  style: TextStyle(
                    color: context.palette.textPrimary,
                    fontSize: 15,
                  ),
                ),),
                Switch(
                  value: _isFavorite,
                  onChanged: (v) => setState(() => _isFavorite = v),
                  activeThumbColor: Colors.white,
                  activeTrackColor: context.palette.primary,
                ),
              ],
            ),

            // Legacy items with no state stay unknown until an explicit choice.
            if (_watchlist == null) ...[
              const _SectionLabel(label: 'État non renseigné'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                      label: const Text('Marquer visionné'),
                      selected: false,
                      onSelected: (_) => setState(() => _watchlist = false),),
                  ChoiceChip(
                      label: const Text('À voir'),
                      selected: false,
                      onSelected: (_) => setState(() => _watchlist = true),),
                ],
              ),
            ] else
              Row(
                children: [
                  Checkbox(
                    value: _watchlist,
                    onChanged: (v) => setState(() => _watchlist = v ?? false),
                    activeColor: context.palette.primary,
                    side: BorderSide(color: context.palette.textTertiary),
                  ),
                  Expanded(
                      child: Text(
                    'Ajouter à « À regarder »',
                    style: TextStyle(
                      color: context.palette.textPrimary,
                      fontSize: 14,
                    ),
                  ),),
                ],
              ),
            const SizedBox(height: 12),

            // Review
            const _SectionLabel(label: 'Critique (optionnel)'),
            const SizedBox(height: 12),
            TextField(
              controller: _reviewController,
              maxLines: 4,
              maxLength: 500,
              style: TextStyle(color: context.palette.textPrimary),
              decoration: InputDecoration(
                hintText: 'Qu\'est-ce qui t\'a marqué ?',
                hintStyle: TextStyle(
                  color: context.palette.textTertiary.withValues(alpha: 0.6),
                ),
                filled: true,
                fillColor: context.palette.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                counterStyle: TextStyle(color: context.palette.textTertiary),
              ),
            ),
            const SizedBox(height: 32),

            // Submit button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.palette.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 52),
                  padding:
                      const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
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
                    : Text(
                        _isEdit ? 'Mettre à jour' : 'Enregistrer',
                        style: const TextStyle(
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
    );
  }
}

class _ContentPreview extends StatelessWidget {
  const _ContentPreview({required this.content});
  final ContentEntity content;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: content.posterPath != null
              ? Image.network(
                  'https://image.tmdb.org/t/p/w154${content.posterPath}',
                  width: 64,
                  height: 96,
                  fit: BoxFit.cover,
                )
              : Container(
                  width: 64,
                  height: 96,
                  color: context.palette.surfaceVariant,
                  child: Icon(
                    Icons.movie_outlined,
                    color: context.palette.textTertiary,
                  ),
                ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                content.type.toUpperCase(),
                style: TextStyle(
                  color: context.palette.textTertiary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.7,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                content.title,
                style: TextStyle(
                  color: context.palette.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (content.releaseYear != null) ...[
                const SizedBox(height: 4),
                Text(
                  '${content.releaseYear}',
                  style: TextStyle(
                    color: context.palette.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        color: context.palette.textPrimary,
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.emoji,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? emoji;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 150),
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? context.palette.primary.withValues(alpha: 0.15)
                : context.palette.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected
                  ? context.palette.primary
                  : context.palette.surfaceVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (emoji != null) ...[
                Text(emoji!, style: const TextStyle(fontSize: 16)),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    color: selected
                        ? context.palette.primary
                        : context.palette.textSecondary,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 13,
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
