import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../presentation/providers/collection_provider.dart';
import '../../../../presentation/providers/gamification_provider.dart';
import '../models/progression_insights.dart';
import '../widgets/progression/progression.dart';

class GamificationScreen extends ConsumerStatefulWidget {
  const GamificationScreen({super.key});

  @override
  ConsumerState<GamificationScreen> createState() => _GamificationScreenState();
}

class _GamificationScreenState extends ConsumerState<GamificationScreen> {
  ProgressionTab _tab = ProgressionTab.overview;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(gamificationProvider.notifier).loadUserData();
      ref.read(collectionProvider.notifier).initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    final insights = ref.watch(progressionInsightsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          await ref.read(gamificationProvider.notifier).refresh();
          await ref.read(collectionProvider.notifier).refresh();
        },
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0A0B0E), Color(0xFF090C12), Color(0xFF090A0D)],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 108),
              children: [
                _Header(insights: insights, tab: _tab),
                const SizedBox(height: 10),
                if (_tab == ProgressionTab.overview)
                  IdentityHeader(insights: insights),
                if (_tab == ProgressionTab.overview)
                  const SizedBox(height: 10),
                ProgressionTabs(
                  value: _tab,
                  onChanged: (value) => setState(() => _tab = value),
                ),
                const SizedBox(height: 14),
                _TabContent(tab: _tab, insights: insights),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.insights, required this.tab});

  final ProgressionInsights insights;
  final ProgressionTab tab;

  @override
  Widget build(BuildContext context) {
    final xp = NumberFormat.decimalPattern('fr_FR').format(insights.totalXp);

    return Row(
      children: [
        const Expanded(
          child: Text(
            'Ma Progression',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              height: 1.0,
            ),
          ),
        ),
        if (tab == ProgressionTab.overview)
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFF171A20),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF2D3138)),
            ),
            child: const Icon(
              Icons.notifications_none,
              color: AppColors.textSecondary,
              size: 17,
            ),
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.accentGold,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '★ $xp XP',
              style: const TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }
}

class _TabContent extends StatelessWidget {
  const _TabContent({required this.tab, required this.insights});

  final ProgressionTab tab;
  final ProgressionInsights insights;

  @override
  Widget build(BuildContext context) {
    switch (tab) {
      case ProgressionTab.overview:
        return OverviewTab(insights: insights);
      case ProgressionTab.statistics:
        return StatisticsTab(insights: insights);
      case ProgressionTab.goals:
        return GoalsTab(insights: insights);
      case ProgressionTab.badges:
        return BadgesTab(insights: insights);
      case ProgressionTab.activity:
        return ActivityTab(insights: insights);
    }
  }
}
