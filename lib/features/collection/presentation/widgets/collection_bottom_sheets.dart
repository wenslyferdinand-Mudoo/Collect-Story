import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../presentation/providers/collection_provider.dart';
import 'collection_shared.dart';

class FilterBottomSheet {
  const FilterBottomSheet._();

  static Future<void> show(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(collectionProvider.notifier);
    final state = ref.read(collectionProvider);
    final tags = ref
        .read(collectionProvider)
        .items
        .map((e) => e.memoryTag)
        .whereType<String>()
        .toSet()
        .toList()
      ..sort();

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0E131D),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2A2E35),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const Text(
                  'Filtres',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Type',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilterChoice(
                      label: 'Tous',
                      selected: state.selectedType == null,
                      onTap: () {
                        notifier.setTypeFilter(null);
                        Navigator.of(sheetCtx).pop();
                      },
                    ),
                    for (final t in const [
                      ('Films', 'movie'),
                      ('Séries', 'tv'),
                      ('Animes', 'anime'),
                      ('Mangas', 'manga'),
                      ('Comics', 'comic'),
                    ])
                      FilterChoice(
                        label: t.$1,
                        selected: state.selectedType == t.$2,
                        onTap: () {
                          notifier.setTypeFilter(t.$2);
                          Navigator.of(sheetCtx).pop();
                        },
                      ),
                  ],
                ),
                if (tags.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Souvenir',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilterChoice(
                        label: 'Tous',
                        selected: state.selectedMemoryTag == null,
                        onTap: () {
                          notifier.setMemoryTagFilter(null);
                          Navigator.of(sheetCtx).pop();
                        },
                      ),
                      for (final tag in tags)
                        FilterChoice(
                          label: tag,
                          selected: state.selectedMemoryTag == tag,
                          onTap: () {
                            notifier.setMemoryTagFilter(tag);
                            Navigator.of(sheetCtx).pop();
                          },
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () {
                      notifier
                        ..setTypeFilter(null)
                        ..setMemoryTagFilter(null);
                      Navigator.of(sheetCtx).pop();
                    },
                    child: const Text(
                      'Réinitialiser les filtres',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class OptionsBottomSheet {
  const OptionsBottomSheet._();

  static Future<void> show(BuildContext context, WidgetRef ref) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0E131D),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        Future<void> close() async => Navigator.of(sheetCtx).maybePop();

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF2A2E35),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.refresh, color: AppColors.primary),
                title: const Text(
                  'Synchroniser',
                  style: TextStyle(color: AppColors.textPrimary),
                ),
                onTap: () async {
                  await close();
                  if (context.mounted) {
                    await ref.read(collectionProvider.notifier).refresh();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Collection synchronisée'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.dashboard_outlined,
                    color: AppColors.textPrimary),
                title: const Text(
                  'Tableau de bord',
                  style: TextStyle(color: AppColors.textPrimary),
                ),
                onTap: () async {
                  await close();
                  if (context.mounted) {
                    context.push(AppConstants.routeDashboard);
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.emoji_events_outlined,
                    color: AppColors.accentGold),
                title: const Text(
                  'Progression & badges',
                  style: TextStyle(color: AppColors.textPrimary),
                ),
                onTap: () async {
                  await close();
                  if (context.mounted) {
                    context.push(AppConstants.routeGamification);
                  }
                },
              ),
              ListTile(
                leading:
                    const Icon(Icons.settings_outlined, color: AppColors.textSecondary),
                title: const Text(
                  'Paramètres',
                  style: TextStyle(color: AppColors.textPrimary),
                ),
                onTap: () async {
                  await close();
                  if (context.mounted) {
                    context.push(AppConstants.routeSettings);
                  }
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }
}
