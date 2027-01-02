import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/router/router_providers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/collect_story_brand_mark.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  bool _advancing = false;
  bool _finishing = false;

  final List<Map<String, dynamic>> _pages = [
    {
      'title': 'Ta collection cinématographique',
      'description':
          'Rassemble tes films, séries, anime et mangas dans un espace personnel.',
      'icon': Icons.movie_creation,
    },
    {
      'title': 'Mémoires & émotions',
      'description':
          'Ajoute des tags mémoire, des notes et des recommandations personnalisées.',
      'icon': Icons.favorite,
    },
    {
      'title': 'Fais évoluer ta progression',
      'description':
          'Gagne de l\'XP pour tes visionnages et tes quiz, puis débloque des badges.',
      'icon': Icons.emoji_events,
    },
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _completeOnboarding() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    var persisted = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      persisted = await prefs.setBool('has_seen_onboarding', true);
    } catch (_) {
      // The session can continue even if local preferences are unavailable.
    }
    if (!mounted) return;
    ref.read(hasSeenOnboardingProvider.notifier).state = true;
    if (!persisted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text(
            "L'introduction n'a pas pu être enregistrée sur cet appareil.",),
      ),);
    }
    context.go(AppConstants.routeLogin);
  }

  Future<void> _nextPage() async {
    if (_advancing || _finishing) return;
    if (_currentPage == _pages.length - 1) {
      await _completeOnboarding();
      return;
    }
    final target = _currentPage + 1;
    setState(() => _advancing = true);
    try {
      if (MediaQuery.disableAnimationsOf(context)) {
        _pageController.jumpToPage(target);
      } else {
        await _pageController.animateToPage(
          target,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      }
    } finally {
      if (mounted) setState(() => _advancing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.background,
      body: SafeArea(
        child: Column(
          children: [
            // Skip button
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
              child: Row(
                children: [
                  const CollectStoryBrandMark(size: 40),
                  const Spacer(),
                  TextButton(
                    onPressed: _finishing ? null : _completeOnboarding,
                    child: const Text('Passer'),
                  ),
                ],
              ),
            ),

            // Page content
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                onPageChanged: (index) {
                  setState(() {
                    _currentPage = index;
                  });
                },
                itemCount: _pages.length,
                itemBuilder: (context, index) {
                  final page = _pages[index];
                  return _buildPage(page);
                },
              ),
            ),

            // Page indicators and button
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                children: [
                  // Page indicators
                  Semantics(
                    label: 'Étape ${_currentPage + 1} sur ${_pages.length}',
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(
                        _pages.length,
                        (index) => Container(
                          width: 8,
                          height: 8,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _currentPage == index
                                ? context.palette.primary
                                : context.palette.surfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Next/Get Started button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _advancing || _finishing ? null : _nextPage,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.palette.primary,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        _currentPage == _pages.length - 1
                            ? 'Commencer'
                            : 'Suivant',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPage(Map<String, dynamic> page) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final iconSize = (constraints.maxHeight * .28).clamp(76.0, 150.0);
        return SingleChildScrollView(
          key: PageStorageKey(page['title'] as String),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (constraints.maxHeight - 32).clamp(0, double.infinity),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: iconSize,
                  height: iconSize,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        context.palette.primary,
                        context.palette.primaryDark,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(iconSize * .2),
                  ),
                  child: Icon(
                    page['icon'] as IconData,
                    size: iconSize * .53,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  page['title'] as String,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: context.palette.textPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  page['description'] as String,
                  style: TextStyle(
                    fontSize: 16,
                    color: context.palette.textSecondary,
                    height: 1.5,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
