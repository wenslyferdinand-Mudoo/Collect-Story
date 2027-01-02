import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../presentation/providers/discovery_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/search_history_provider.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initialType});

  final String? initialType;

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
  int _suggestionEpoch = 0;

  static const _categories = [
    ('Film', Icons.movie, 'movie'),
    ('Série', Icons.tv, 'tv'),
    ('Anime', Icons.animation, 'anime'),
    ('Manga', Icons.menu_book, 'manga'),
  ];

  @override
  void initState() {
    super.initState();
    final initial = widget.initialType == 'series' ? 'tv' : widget.initialType;
    final index = _categories.indexWhere((category) => category.$3 == initial);
    _selectedCategory = index < 0 ? 0 : index;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    ++_suggestionEpoch;
    _focusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _invalidateSuggestions() {
    _debounce?.cancel();
    ++_suggestionEpoch;
    _suggestions = [];
    _isSuggesting = false;
  }

  void _submitSearch(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    if (trimmed.length < 2 || trimmed.length > 100) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saisissez entre 2 et 100 caractères.')),
      );
      return;
    }
    _focusNode.unfocus();
    setState(() {
      _invalidateSuggestions();
      _searchController.value = TextEditingValue(
        text: trimmed,
        selection: TextSelection.collapsed(offset: trimmed.length),
      );
    });
    ref.read(searchHistoryProvider.notifier).add(trimmed);
    final type = _categories[_selectedCategory].$3;
    ref.read(discoveryProvider.notifier).search(trimmed, type: type);
  }

  void _clearSearch({bool focus = true}) {
    setState(() {
      _searchController.clear();
      _invalidateSuggestions();
    });
    ref.read(discoveryProvider.notifier).clearSearch();
    if (focus) _focusNode.requestFocus();
  }

  void _onSearchChanged(String value) {
    setState(_invalidateSuggestions);
    ref.read(discoveryProvider.notifier).clearSearch();
    final query = value.trim();
    if (query.isEmpty || query.length > 50) return;
    final epoch = _suggestionEpoch;
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      await _loadSuggestions(query, epoch);
    });
  }

  bool _currentSuggestion(String query, int epoch) =>
      mounted && epoch == _suggestionEpoch && _searchController.text.trim() == query;

  Future<void> _loadSuggestions(String query, int epoch) async {
    if (!_currentSuggestion(query, epoch)) return;
    setState(() => _isSuggesting = true);
    try {
      final api = ref.read(backendApiServiceProvider);
      final res = await api.getSearchSuggestions(
        query,
        limit: 8,
        mediaType: _categories[_selectedCategory].$3,
      );
      final raw = (res.data?['suggestions'] as List?)
              ?.whereType<String>()
              .where((s) => s.trim().isNotEmpty)
              .toList() ??
          [];
      if (_currentSuggestion(query, epoch)) {
        setState(() => _suggestions = raw.take(8).toList());
      }
    } catch (_) {
      if (_currentSuggestion(query, epoch)) {
        setState(() => _suggestions = []);
      }
    } finally {
      if (_currentSuggestion(query, epoch)) {
        setState(() => _isSuggesting = false);
      }
    }
  }

  void _selectCategory(int index) {
    if (_selectedCategory == index) return;
    setState(() => _selectedCategory = index);
    if (_searchController.text.trim().isNotEmpty) {
      _submitSearch(_searchController.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authProvider.select((auth) => auth.user?.id), (_, __) {
      if (mounted) _clearSearch(focus: false);
    });
    final discovery = ref.watch(discoveryProvider);
    final results = discovery.searchResults;
    final query = _searchController.text.trim();
    final hasQuery = query.isNotEmpty;
    final submitted = hasQuery && discovery.searchQuery == query &&
        discovery.searchType == _categories[_selectedCategory].$3;
    final isLoading = submitted && discovery.isSearching;
    final history = ref.watch(searchHistoryProvider);
    final trending = ref.watch(trendingSearchesProvider);
    final showResults = submitted && !isLoading && results.isNotEmpty;

    return Scaffold(
      backgroundColor: context.palette.background,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Recherche',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: context.palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 20),
                    PremiumSearchBar(
                      controller: _searchController,
                      focusNode: _focusNode,
                      hintText: 'Films, séries, anime, manga...',
                      onSubmitted: _submitSearch,
                      onChanged: _onSearchChanged,
                      onClear: _clearSearch,
                    ),
                    const SizedBox(height: 20),
                    SingleChildScrollView(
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
                  ],
                ),
              ),
            ),
            if (hasQuery && !submitted && (_suggestions.isNotEmpty || _isSuggesting))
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
                      ? Padding(
                          padding: const EdgeInsets.all(40),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: context.palette.primary,
                            ),
                          ),
                        )
                      : submitted && discovery.searchError != null
                          ? Column(
                              children: [
                                const Text('Recherche indisponible.'),
                                TextButton.icon(
                                  onPressed: () => _submitSearch(query),
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Réessayer'),
                                ),
                              ],
                            )
                          : _EmptyState(
                              icon: submitted ? Icons.search_off : Icons.search,
                              title: submitted
                                  ? 'Aucun résultat pour "$query"'
                                  : 'Rechercher un titre',
                              subtitle: submitted
                                  ? 'Essayez une autre recherche ou catégorie.'
                                  : 'Validez votre recherche pour afficher les résultats.',
                            ),
                ),
              )
            else if (!hasQuery && history.isNotEmpty)
              SliverToBoxAdapter(
                child: _SearchSection(
                  title: 'Recherches récentes',
                  trailing: history.isNotEmpty
                      ? TextButton(
                          onPressed: () =>
                              ref.read(searchHistoryProvider.notifier).clear(),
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
                  title: 'Idées de recherche',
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
            if (showResults && results.any((item) => item.isCatalogPartial))
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Text(
                    'Résultats partiels : certains titres n’ont pas pu être vérifiés. Réessayez plus tard.',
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
                          '${AppConstants.routeMedia}/${item.type == 'series' ? 'tv' : item.type}/${item.id}',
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
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: context.palette.textPrimary,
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
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: context.palette.textPrimary,
                ),
              ),
              if (isLoading) ...[
                const SizedBox(width: 12),
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: context.palette.primary,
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

  TextSpan _highlight(BuildContext context, String text, String match) {
    final style = DefaultTextStyle.of(context).style.copyWith(
      color: context.palette.textPrimary,
    );
    final found = match.isEmpty
        ? null
        : RegExp(RegExp.escape(match), caseSensitive: false, unicode: true)
            .firstMatch(text);
    if (found == null) {
      return TextSpan(text: text, style: style);
    }
    return TextSpan(
      style: style,
      children: [
        TextSpan(text: text.substring(0, found.start)),
        TextSpan(
          text: text.substring(found.start, found.end),
          style: TextStyle(
            color: context.palette.primary,
            fontWeight: FontWeight.bold,
          ),
        ),
        TextSpan(text: text.substring(found.end)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(Icons.search, color: context.palette.textTertiary),
      title: RichText(text: _highlight(context, suggestion, query)),
      trailing: Icon(Icons.north_west, color: context.palette.textTertiary),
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
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: context.palette.surfaceVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: context.palette.textSecondary),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: context.palette.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (onDelete != null) ...[
              const SizedBox(width: 6),
              GestureDetector(
                onTap: onDelete,
                child: Icon(
                  Icons.close,
                  size: 16,
                  color: context.palette.textTertiary,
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
            color: context.palette.surface,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Icon(icon, size: 50, color: context.palette.textTertiary),
        ),
        const SizedBox(height: 24),
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: context.palette.textPrimary,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 14,
            color: context.palette.textTertiary,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
