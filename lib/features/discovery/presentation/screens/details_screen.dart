import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';

class DetailsScreen extends ConsumerWidget {

  const DetailsScreen({
    super.key,
    required this.contentId,
    required this.contentType,
  });
  final String contentId;
  final String contentType;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 300,
            pinned: true,
            flexibleSpace: FlexibleSpaceBar(
              background: ColoredBox(
                color: AppColors.surface,
                child: const Center(
                  child: Icon(Icons.movie,
                      size: 80, color: AppColors.textTertiary,),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Text(
                  'Content #$contentId',
                  style: AppTextStyles.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Type: $contentType',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () {
                    // TODO: Add to collection
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Ajouter à ma collection'),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}
