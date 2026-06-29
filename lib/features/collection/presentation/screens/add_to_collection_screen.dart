import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../data/datasources/remote/backend_api_service.dart';
import '../../../../domain/entities/content_entity.dart';
import '../../../../presentation/providers/collection_provider.dart';
import '../../../../presentation/providers/gamification_provider.dart';

final _backendProvider =
    Provider<BackendApiService>((ref) => BackendApiService());

class AddToCollectionScreen extends ConsumerStatefulWidget {
  const AddToCollectionScreen({
    super.key,
    required this.content,
  });

  final ContentEntity content;

  @override
  ConsumerState<AddToCollectionScreen> createState() =>
      _AddToCollectionScreenState();
}

class _AddToCollectionScreenState extends ConsumerState<AddToCollectionScreen> {
  String? _selectedRating;
  String? _selectedMemoryTag;
  final _reviewController = TextEditingController();
  bool _isSaving = false;

  static const _ratings = [
    ('adoré', '😍', 'Adoré'),
    ('aimé', '❤️', 'Aimé'),
    ('bof', '😐', 'Bof'),
    ('détesté', '💔', 'Détesté'),
  ];

  static const _memoryTags = [
    ('enfance', Icons.child_care_outlined, 'Enfance'),
    ('adolescence', Icons.school_outlined, 'Ado'),
    ('adulte', Icons.person_outlined, 'Adulte'),
    ('voyage', Icons.flight_outlined, 'Voyage'),
    ('famille', Icons.family_restroom_outlined, 'Famille'),
    ('soirée', Icons.nightlife_outlined, 'Soirée'),
  ];

  @override
  void dispose() {
    _reviewController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _isSaving = true);
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      final api = ref.read(_backendProvider);
      await api.addToCollection({
        'userId': uid,
        'contentId': widget.content.id,
        'contentType': widget.content.type,
        'rating': _selectedRating,
        'memoryTag': _selectedMemoryTag,
        'review': _reviewController.text.trim().isEmpty
            ? null
            : _reviewController.text.trim(),
        'title': widget.content.title,
        'posterPath': widget.content.posterPath,
      });
      // Refresh collection and update gamification in parallel
      if (mounted) {
        final collectionNotifier = ref.read(collectionProvider.notifier);
        final gamNotifier = ref.read(gamificationProvider.notifier);
        unawaited(collectionNotifier.loadCollection());
        final newTotal = ref.read(collectionProvider).items.length + 1;
        final movieCount = ref
            .read(collectionProvider)
            .items
            .where((i) => i.contentType == 'movie')
            .length;
        unawaited(
          gamNotifier.onCollectionItemAdded(
            newTotal: newTotal,
            movieCount: movieCount,
            hasReview: _reviewController.text.trim().isNotEmpty,
            hasMemoryTag: _selectedMemoryTag != null,
          ),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '«${widget.content.title}» ajouté à ta collection ! 🎉',
            ),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur : $e'),
            backgroundColor: AppColors.error,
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
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: const Text('Ajouter à ma collection'),
        foregroundColor: AppColors.textPrimary,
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
              children: _ratings.map((r) {
                final isSelected = _selectedRating == r.$1;
                return _ChoiceChip(
                  emoji: r.$2,
                  label: r.$3,
                  selected: isSelected,
                  onTap: () => setState(() => _selectedRating = r.$1),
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
                  icon: m.$2,
                  label: m.$3,
                  selected: isSelected,
                  onTap: () => setState(() => _selectedMemoryTag = m.$1),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),

            // Review
            const _SectionLabel(label: 'Critique (optionnel)'),
            const SizedBox(height: 12),
            TextField(
              controller: _reviewController,
              maxLines: 4,
              maxLength: 500,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: 'Qu\'est-ce qui t\'a marqué ?',
                hintStyle: TextStyle(
                  color: AppColors.textTertiary.withValues(alpha: 0.6),
                ),
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                counterStyle: const TextStyle(color: AppColors.textTertiary),
              ),
            ),
            const SizedBox(height: 32),

            // Submit button
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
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
                        'Ajouter à ma collection',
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
                  color: AppColors.surfaceVariant,
                  child: const Icon(
                    Icons.movie_outlined,
                    color: AppColors.textTertiary,
                  ),
                ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                content.title,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (content.releaseYear != null) ...[
                const SizedBox(height: 4),
                Text(
                  '${content.releaseYear}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  content.type.toUpperCase(),
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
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
      style: const TextStyle(
        color: AppColors.textPrimary,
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
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? emoji;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.15)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.surfaceVariant,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (emoji != null) ...[
              Text(emoji!, style: const TextStyle(fontSize: 16)),
              const SizedBox(width: 6),
            ] else if (icon != null) ...[
              Icon(icon, size: 16, color: AppColors.textSecondary),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? AppColors.primary : AppColors.textSecondary,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
