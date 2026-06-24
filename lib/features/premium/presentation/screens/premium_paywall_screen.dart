import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/premium_features.dart';
import '../providers/premium_provider.dart';

/// Premium subscription paywall.
///
/// Architecture:
/// - UI is fully implemented (plans, features list, CTA, restore).
/// - The `_purchase()` and `_restore()` methods currently surface a
///   "coming soon" state. Plug a real billing SDK (RevenueCat / Stripe
///   Mobile / in-app purchase) by replacing those two methods only.
/// - Premium status flows from `users/{uid}.isPremium` on Firestore which
///   is set by the backend webhook handler. The Flutter app never trusts
///   client-side flags for entitlement.
class PremiumPaywallScreen extends ConsumerStatefulWidget {
  const PremiumPaywallScreen({super.key});

  @override
  ConsumerState<PremiumPaywallScreen> createState() =>
      _PremiumPaywallScreenState();
}

class _PremiumPaywallScreenState extends ConsumerState<PremiumPaywallScreen> {
  _Plan _selected = _Plan.yearly;
  bool _busy = false;

  Future<void> _purchase() async {
    setState(() => _busy = true);
    // TODO(billing): wire RevenueCat / in_app_purchase here.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Les achats in-app seront disponibles à la prochaine mise à jour.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _restore() async {
    // TODO(billing): RevenueCat.restorePurchases() / StoreKit restore.
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Restauration des achats indisponible (à venir).'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(premiumStatusProvider);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: const Text(
          'Premium',
          style: TextStyle(color: AppColors.textPrimary),
        ),
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Hero(active: status.active),
              const SizedBox(height: 24),
              if (status.active)
                _ActiveBanner(expiresAt: status.expiresAt)
              else ...[
                _PlanSelector(
                  selected: _selected,
                  onChanged: (p) => setState(() => _selected = p),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : _purchase,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accentGold,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        )
                      : Text(
                          _selected.cta,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: TextButton(
                    onPressed: _restore,
                    child: const Text('Restaurer mes achats'),
                  ),
                ),
              ],
              const SizedBox(height: 32),
              const _FeaturesList(),
              const SizedBox(height: 24),
              const _LegalNote(),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Hero ────────────────────────────────────────────────────────────────

class _Hero extends StatelessWidget {
  const _Hero({required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.accentGold.withValues(alpha: 0.25),
            AppColors.primary.withValues(alpha: 0.15),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.accentGold.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.workspace_premium_rounded,
            color: AppColors.accentGold,
            size: 56,
          ),
          const SizedBox(height: 12),
          Text(
            active ? 'Tu es Premium 🎉' : 'Passe à Premium',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            active
                ? 'Profite de toutes les fonctionnalités sans limite.'
                : 'Débloque la collection illimitée, les stats avancées, les '
                    'recommandations IA et bien plus.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Active banner (when already subscribed) ─────────────────────────────

class _ActiveBanner extends StatelessWidget {
  const _ActiveBanner({this.expiresAt});
  final DateTime? expiresAt;

  String _expiresIn() {
    if (expiresAt == null) return 'Abonnement actif';
    final d = expiresAt!.difference(DateTime.now()).inDays;
    if (d <= 0) return 'Expire bientôt';
    if (d == 1) return 'Expire demain';
    return 'Expire dans $d jours';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.surfaceVariant),
      ),
      child: Row(
        children: [
          const Icon(Icons.verified_rounded, color: AppColors.accentGold),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _expiresIn(),
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: () {/* manage subscription via store */},
            child: const Text('Gérer'),
          ),
        ],
      ),
    );
  }
}

// ─── Plan selector ───────────────────────────────────────────────────────

enum _Plan { monthly, yearly }

extension on _Plan {
  String get title {
    switch (this) {
      case _Plan.monthly:
        return 'Mensuel';
      case _Plan.yearly:
        return 'Annuel';
    }
  }

  String get price {
    switch (this) {
      case _Plan.monthly:
        return '4,99 €';
      case _Plan.yearly:
        return '39,99 €';
    }
  }

  String get period {
    switch (this) {
      case _Plan.monthly:
        return '/ mois';
      case _Plan.yearly:
        return '/ an';
    }
  }

  String? get badge {
    switch (this) {
      case _Plan.monthly:
        return null;
      case _Plan.yearly:
        return '-33 %';
    }
  }

  String get cta {
    switch (this) {
      case _Plan.monthly:
        return "S'abonner — 4,99 € / mois";
      case _Plan.yearly:
        return "S'abonner — 39,99 € / an";
    }
  }
}

class _PlanSelector extends StatelessWidget {
  const _PlanSelector({required this.selected, required this.onChanged});
  final _Plan selected;
  final ValueChanged<_Plan> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _PlanCard(
            plan: _Plan.yearly,
            selected: selected == _Plan.yearly,
            onTap: () => onChanged(_Plan.yearly),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _PlanCard(
            plan: _Plan.monthly,
            selected: selected == _Plan.monthly,
            onTap: () => onChanged(_Plan.monthly),
          ),
        ),
      ],
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.selected,
    required this.onTap,
  });
  final _Plan plan;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.accentGold : AppColors.surfaceVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  plan.title,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textTertiary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                if (plan.badge != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accentGold,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      plan.badge!,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.black,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              plan.price,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            Text(
              plan.period,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Features list ───────────────────────────────────────────────────────

class _FeaturesList extends StatelessWidget {
  const _FeaturesList();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Inclus avec Premium',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        ...PremiumFeature.values.map(
          (f) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.accentGold,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f.title,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        f.description,
                        style: const TextStyle(
                          color: AppColors.textTertiary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _LegalNote extends StatelessWidget {
  const _LegalNote();

  @override
  Widget build(BuildContext context) {
    return Text(
      "L'abonnement se renouvelle automatiquement. Tu peux résilier à tout "
      'moment depuis les paramètres de ton compte App Store / Play Store. '
      "En t'abonnant tu acceptes les Conditions d'utilisation et la "
      'Politique de confidentialité.',
      style: TextStyle(
        color: AppColors.textTertiary.withValues(alpha: 0.8),
        fontSize: 11,
      ),
      textAlign: TextAlign.center,
    );
  }
}
