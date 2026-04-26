import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../presentation/providers/discovery_provider.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  int _selectedCategory = 0;

  static const _categories = [
    ('Film', Icons.movie, 'movie'),
    ('Série', Icons.tv, 'tv'),
    ('Anime', Icons.animation, 'anime'),
    ('Manga', Icons.menu_book, 'manga'),
  ];

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      final type = _categories[_selectedCategory].$3;
      ref.read(discoveryProvider.notifier).search(value, type: type);
    });
  }

  @override
  Widget build(BuildContext context) {
    final discovery = ref.watch(discoveryProvider);
    final results = discovery.searchResults;
    final isLoading = discovery.isLoading;
    final hasQuery = _searchController.text.isNotEmpty;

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
                    const Text(
                      'Recherche',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 20),
                    PremiumSearchBar(
                      controller: _searchController,
                      onChanged: (value) {
                        setState(() {});
                        _onSearchChanged(value);
                      },
                      onClear: () {
                        _searchController.clear();
                        setState(() {});
                        ref.read(discoveryProvider.notifier).search('');
                      },
                    ),
                    const SizedBox(height: 20),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: List.generate(_categories.length, (i) {
                          return Padding(
                            padding: EdgeInsets.only(
                                right: i < _categories.length - 1 ? 8 : 0,),
                            child: CategoryChip(
                              label: _categories[i].$1,
                              icon: _categories[i].$2,
                              isSelected: _selectedCategory == i,
                              onTap: () {
                                setState(() => _selectedCategory = i);
                                if (hasQuery) {
                                  _onSearchChanged(_searchController.text);
                                }
                              },
                            ),
                          );
                        }),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (isLoading && hasQuery)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                ),
              )
            else if (hasQuery && results.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 80),
                sliver: SliverGrid(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final item = results[index];
                      return GestureDetector(
                        onTap: () => context.push(
                          '${AppConstants.routeDetails}/${item.id}?type=${item.type}',
                        ),
                        child: PosterCard(
                          title: item.title,
                          posterUrl: item.posterPath,
                          rating: item.rating ?? 0.0,
                          subtitle: item.type,
                        ),
                      );
                    },
                    childCount: results.length,
                  ),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.65,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                ),
              )
            else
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
                        Text(
                          hasQuery
                              ? 'Aucun résultat pour "${_searchController.text}"'
                              : 'Recherchez des films, séries, anime...',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        if (!hasQuery)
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
