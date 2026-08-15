import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/datasources/remote/backend_api_service.dart';
import '../../../../presentation/providers/discovery_provider.dart';
import '../providers/search_history_provider.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _searchController = TextEditingController();
  final _focusNode = FocusNode();
  Timer? _debounce;
  List<String> _suggestions = [];
  bool _isSuggesting = false;
  int _selectedCategory = 0;
  bool _showFilters = false;
  String? _selectedGenre;
  int? _selectedYear;
  double? _selectedMinRating;
  bool _unifiedMode = true;

  static const _categories = [
    ('Tout', Icons.search, 'all'),
    ('Film', Icons.movie, 'movie'),
    ('Série', Icons.tv, 'tv'),
    ('Anime', Icons.animation, 'anime'),
    ('Manga', Icons.menu_book, 'manga'),
  ];

  static const _genreOptions = [
    'Action', 'Aventure', 'Comédie', 'Drame', 'Fantastique',
    'Horreur', 'Romance', 'Science-fiction', 'Thriller', 'Animation',
  ];

  static const _yearOptions = [2024, 2023, 2022, 2021, 2020, 2019, 2018, 2015, 2010, 2005, 2000];

  static const _ratingOptions = [7.0, 8.0, 9.0];

  @override
  void dispose() {
    _debounce?.cancel();
    _focusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _submitSearch(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    _focusNode.unfocus();
    ref.read(searchHistoryProvider.notifier).add(trimmed);
    final type = _categories[_selectedCategory].$3;
    if (_unifiedMode) {
      ref.read(discoveryProvider.notifier).unifiedSearch(
        trimmed,
        type: type,
        genre: _selectedGenre,
        year: _selectedYear,
        minRating: _selectedMinRating,
      );
    } else {
      ref.read(discoveryProvider.notifier).search(trimmed, type: type == 'all' ? 'movie' : type);
    }
  }

  void _clearSearch() {
    _searchController.clear();
    _suggestions = [];
    _isSuggesting = false;
    _selectedGenre = null;
    _selectedYear = null;
    _selectedMinRating = null;
    ref.read(discoveryProvider.notifier).search('');
    _focusNode.requestFocus();
    setState(() {});
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() {
        _suggestions = [];
        _isSuggesting = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      await _loadSuggestions(value.trim());
    });
  }

  Future<void> _loadSuggestions(String query) async {
    if (query.isEmpty) return;
    setState(() => _isSuggesting = true);
    try {
      final api = BackendApiService();
      final res = await api.getSearchSuggestions(query, limit: 8);
      final raw = (res.data?['suggestions'] as List?)
              ?.whereType<String>()
              .where((s) => s.trim().isNotEmpty)
              .toList() ??
          [];
      if (mounted) {
        setState(() => _suggestions = raw.take(8).toList());
      }
    } catch (e) {
      if (mounted) {
        setState(() => _suggestions = []);
      }
    } finally {
      if (mounted) setState(() => _isSuggesting = false);
    }
  }

  void _selectCategory(int index) {
    setState(() => _selectedCategory = index);
    if (_searchController.text.trim().isNotEmpty) {
      _submitSearch(_searchController.text);
    }
  }

  void _toggleFilters() {
    setState(() => _showFilters = !_showFilters);
  }

  void _applyFilters() {
    if (_searchController.text.trim().isNotEmpty) {
      _submitSearch(_searchController.text);
    }
  }

  void _clearFilters() {
    setState(() {
      _selectedGenre = null;
      _selectedYear = null;
      _selectedMinRating = null;
    });
    if (_searchController.text.trim().isNotEmpty) {
      _submitSearch(_searchController.text);
    }
  }

  bool get _hasActiveFilters =>
      _selectedGenre != null || _selectedYear != null || _selectedMinRating != null;

  Widget _buildFilterPanel() {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.surfaceVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Genre filter
          const Text(
            'Genre',
            style: TextStyle(
              color: AppColors.textTertiary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _genreOptions.map((genre) {
              final isSelected = _selectedGenre == genre;
              return GestureDetector(
                onTap: () {
                  setState(() {
                    _selectedGenre = isSelected ? null : genre;
                  });
                  _applyFilters();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primary
                        : AppColors.surfaceVariant.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    genre,
                    style: TextStyle(
                      color: isSelected
                          ? Colors.white
                          : AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          // Year filter
          const Text(
            'Année',
            style: TextStyle(
              color: AppColors.textTertiary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _yearOptions.map((year) {
                final isSelected = _selectedYear == year;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _selectedYear = isSelected ? null : year;
                      });
                      _applyFilters();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.primary
                            : AppColors.surfaceVariant.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '$year',
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : AppColors.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),
          // Min rating filter
          const Text(
            'Note minimum',
            style: TextStyle(
              color: AppColors.textTertiary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: _ratingOptions.map((rating) {
              final isSelected = _selectedMinRating == rating;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedMinRating = isSelected ? null : rating;
                    });
                    _applyFilters();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primary
                          : AppColors.surfaceVariant.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star, size: 14, color: AppColors.accentGold),
                        const SizedBox(width: 4),
                        Text(
                          '${rating.toStringAsFixed(1)}+',
                          style: TextStyle(
                            color: isSelected
                                ? Colors.white
                                : AppColors.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          if (_hasActiveFilters) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _clearFilters,
                child: const Text(
                  'Réinitialiser',
                  style: TextStyle(color: AppColors.primary, fontSize: 13),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final discovery = ref.watch(discoveryProvider);
    final results = discovery.searchResults;
    final isLoading = discovery.isLoading;
    final hasQuery = _searchController.text.isNotEmpty;
    final history = ref.watch(searchHistoryProvider);
    final trending = ref.watch(trendingSearchesProvider);
    final showResults = hasQuery && results.isNotEmpty;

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
                      focusNode: _focusNode,
                      hintText: 'Films, séries, anime, manga...',
                      onSubmitted: _submitSearch,
                      onChanged: (value) {
                        setState(() {});
                        _onSearchChanged(value);
                      },
                      onClear: _clearSearch,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: List.generate(_categories.length, (i) {
                                return Padding(
                                  padding: EdgeInsets.only(
                                    right: i < _categories.length - 1 ? 8 : 0,
                                  ),
                                  child: CategoryChip(
                                    label: _categories[i].$1,
                                    icon: _categories[i].$2,
                                    isSelected: _selectedCategory == i,
                                    onTap: () => _selectCategory(i),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: _toggleFilters,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: _hasActiveFilters
                                  ? AppColors.primary.withValues(alpha: 0.15)
                                  : AppColors.surface,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: _hasActiveFilters
                                    ? AppColors.primary
                                    : AppColors.surfaceVariant,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.tune,
                                  size: 16,
                                  color: _hasActiveFilters
                                      ? AppColors.primary
                                      : AppColors.textSecondary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Filtres',
                                  style: TextStyle(
                                    color: _hasActiveFilters
                                        ? AppColors.primary
                                        : AppColors.textSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (_hasActiveFilters) ...[
                                  const SizedBox(width: 4),
                                  Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: const BoxDecoration(
                                      color: AppColors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Text(
                                      '',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 8,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_showFilters) _buildFilterPanel(),
                  ],
                ),
              ),
            ),
            if (hasQuery && _suggestions.isNotEmpty && !showResults)
              SliverToBoxAdapter(
                child: _SearchSuggestions(
                  suggestions: _suggestions,
                  query: _searchController.text,
                  isLoading: _isSuggesting,
                  onTap: (suggestion) {
                    _searchController.text = suggestion;
                    _searchController.selection = TextSelection.fromPosition(
                      TextPosition(offset: suggestion.length),
                    );
                    _submitSearch(suggestion);
                  },
                ),
              )
            else if (hasQuery && !showResults)
              SliverToBoxAdapter(
                child: _SearchBody(
                  child: isLoading
                      ? const Padding(
                          padding: EdgeInsets.all(40),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: AppColors.primary,
                            ),
                          ),
                        )
                      : _EmptyState(
                          icon: Icons.search_off,
                          title:
                              'Aucun résultat pour "${_searchController.text}"',
                          subtitle:
                              'Essayez une autre recherche ou changez de catégorie.',
                        ),
                ),
              )
            else if (!hasQuery && history.isNotEmpty)
              SliverToBoxAdapter(
                child: _SearchSection(
                  title: 'Recherches récentes',
                  trailing: history.isNotEmpty
                      ? TextButton(
                          onPressed: () => ref
                              .read(searchHistoryProvider.notifier)
                              .clear(),
                          child: const Text('Effacer'),
                        )
                      : null,
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: history.map((query) {
                      return _SuggestionChip(
                        icon: Icons.history,
                        label: query,
                        onTap: () => _submitSearch(query),
                        onDelete: () => ref
                            .read(searchHistoryProvider.notifier)
                            .remove(query),
                      );
                    }).toList(),
                  ),
                ),
              )
            else if (!hasQuery)
              SliverToBoxAdapter(
                child: _SearchSection(
                  title: 'Tendances',
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: trending.map((query) {
                      return _SuggestionChip(
                        icon: Icons.trending_up,
                        label: query,
                        onTap: () => _submitSearch(query),
                      );
                    }).toList(),
                  ),
                ),
              ),
            if (showResults)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 80),
                sliver: SliverGrid(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final item = results[index];
                      return GestureDetector(
                        onTap: () => context.push(
                          '${AppConstants.routeMedia}/${item.type}/${item.id}',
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
              ),
          ],
        ),
      ),
    );
  }
}

class _SearchBody extends StatelessWidget {
  const _SearchBody({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
      child: child,
    );
  }
}

class _SearchSection extends StatelessWidget {
  const _SearchSection({
    required this.title,
    required this.child,
    this.trailing,
  });
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _SearchSuggestions extends StatelessWidget {
  const _SearchSuggestions({
    required this.suggestions,
    required this.query,
    required this.isLoading,
    required this.onTap,
  });

  final List<String> suggestions;
  final String query;
  final bool isLoading;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                isLoading ? 'Suggestions...' : 'Suggestions',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              if (isLoading) ...[
                const SizedBox(width: 12),
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          ...suggestions.map((suggestion) {
            return _SuggestionTile(
              query: query,
              suggestion: suggestion,
              onTap: () => onTap(suggestion),
            );
          }),
        ],
      ),
    );
  }
}

class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({
    required this.query,
    required this.suggestion,
    required this.onTap,
  });

  final String query;
  final String suggestion;
  final VoidCallback onTap;

  TextSpan _highlight(String text, String match) {
    final lowerText = text.toLowerCase();
    final lowerMatch = match.toLowerCase();
    final index = lowerText.indexOf(lowerMatch);
    if (index < 0) {
      return TextSpan(text: text);
    }
    return TextSpan(
      children: [
        TextSpan(text: text.substring(0, index)),
        TextSpan(
          text: text.substring(index, index + match.length),
          style: const TextStyle(
            color: AppColors.primary,
            fontWeight: FontWeight.bold,
          ),
        ),
        TextSpan(text: text.substring(index + match.length)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.search, color: AppColors.textTertiary),
      title: RichText(text: _highlight(suggestion, query)),
      trailing: const Icon(Icons.north_west, color: AppColors.textTertiary),
      onTap: onTap,
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.onDelete,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.surfaceVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: AppColors.textSecondary),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (onDelete != null) ...[
              const SizedBox(width: 6),
              GestureDetector(
                onTap: onDelete,
                child: const Icon(
                  Icons.close,
                  size: 16,
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 100,
          height: 100,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Icon(icon, size: 50, color: AppColors.textTertiary),
        ),
        const SizedBox(height: 24),
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: const TextStyle(
            fontSize: 14,
            color: AppColors.textTertiary,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
