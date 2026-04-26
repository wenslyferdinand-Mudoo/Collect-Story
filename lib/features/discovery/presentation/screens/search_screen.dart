import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _searchController = TextEditingController();
  int _selectedCategory = 1; // Film selected by default

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Search Title
                    const Text(
                      'Recherche',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Search Bar
                    PremiumSearchBar(
                      controller: _searchController,
                      onChanged: (value) {
                        setState(() {});
                      },
                      onClear: () {
                        _searchController.clear();
                        setState(() {});
                      },
                    ),
                    const SizedBox(height: 20),
                    // Category Filters
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          CategoryChip(
                            label: 'Film',
                            icon: Icons.movie,
                            isSelected: _selectedCategory == 0,
                            onTap: () => setState(() => _selectedCategory = 0),
                          ),
                          const SizedBox(width: 8),
                          CategoryChip(
                            label: 'Série',
                            icon: Icons.tv,
                            isSelected: _selectedCategory == 1,
                            onTap: () => setState(() => _selectedCategory = 1),
                          ),
                          const SizedBox(width: 8),
                          CategoryChip(
                            label: 'Anime',
                            icon: Icons.animation,
                            isSelected: _selectedCategory == 2,
                            onTap: () => setState(() => _selectedCategory = 2),
                          ),
                          const SizedBox(width: 8),
                          CategoryChip(
                            label: 'Manga',
                            icon: Icons.menu_book,
                            isSelected: _selectedCategory == 3,
                            onTap: () => setState(() => _selectedCategory = 3),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Empty State
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(40),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 100,
                        height: 100,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(
                          Icons.movie_filter_outlined,
                          size: 50,
                          color: AppColors.textTertiary,
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        'Recherchez des films, séries, anime...',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Commencez à taper pour découvrir votre prochain coup de cœur',
                        style: TextStyle(
                          fontSize: 14,
                          color: AppColors.textTertiary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
