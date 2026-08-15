import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/entities/collection_item_entity.dart';
import '../../../../presentation/providers/collection_provider.dart';

class CategoryFilterRow extends ConsumerWidget {
  const CategoryFilterRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(collectionProvider);
    final all = state.items;

    final tabs = [
      CategoryTabData('Films', Icons.movie_creation_outlined, 'movie', all),
      CategoryTabData('Séries', Icons.live_tv_outlined, 'tv', all),
      CategoryTabData('Animes', Icons.animation_outlined, 'anime', all),
      CategoryTabData('Mangas', Icons.menu_book_outlined, 'manga', all),
      CategoryTabData('Comics', Icons.collections_bookmark_outlined, 'comic', all),
    ];

    return SizedBox(
      height: 66,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        scrollDirection: Axis.horizontal,
        itemCount: tabs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final t = tabs[i];
          final selected = state.selectedType == t.filterType;
          return CategoryPill(
            data: t,
            selected: selected,
            onTap: () {
              HapticFeedback.lightImpact();
              ref
                  .read(collectionProvider.notifier)
                  .setTypeFilter(selected ? null : t.filterType);
            },
          );
        },
      ),
    );
  }
}

class CategoryTabData {
  const CategoryTabData(this.label, this.icon, this.filterType, this.items);

  final String label;
  final IconData icon;
  final String filterType;
  final List<CollectionItemEntity> items;

  int get count {
    return items.where((e) {
      if (filterType == 'tv') {
        return e.contentType == 'tv' || e.contentType == 'series';
      }
      return e.contentType == filterType;
    }).length;
  }
}

class CategoryPill extends StatelessWidget {
  const CategoryPill({
    super.key,
    required this.data,
    required this.selected,
    required this.onTap,
  });

  final CategoryTabData data;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: selected
            ? const LinearGradient(
                colors: [Color(0xFFFF2A2A), Color(0xFF9C1D1D)],
              )
            : null,
        color: selected ? null : const Color(0xFF0E131D),
        border: Border.all(
          color: selected ? const Color(0xFFFF6666) : const Color(0xFF1A2232),
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: const Color(0xFFFF1F1F).withValues(alpha: 0.3),
                  blurRadius: 16,
                ),
              ]
            : null,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Icon(
                data.icon,
                size: 18,
                color: selected ? Colors.white : AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    data.label,
                    style: TextStyle(
                      color: selected ? Colors.white : AppColors.textPrimary,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    '${data.count}',
                    style: TextStyle(
                      color: selected ? Colors.white70 : AppColors.textTertiary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
