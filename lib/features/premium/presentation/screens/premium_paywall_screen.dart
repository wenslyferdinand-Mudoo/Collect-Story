import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/premium_features.dart';
import '../providers/premium_provider.dart';

/// Preview of Premium, not a purchase surface. Billing, verified entitlements,
/// approved plans and prices must exist before any checkout can be enabled.
class PremiumPaywallScreen extends ConsumerWidget {
  const PremiumPaywallScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(premiumStatusProvider);
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        title: Text('Premium', style: TextStyle(color: palette.textPrimary)),
        iconTheme: IconThemeData(color: palette.textPrimary),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      palette.accentGold.withValues(alpha: .25),
                      palette.primary.withValues(alpha: .15),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: palette.accentGold.withValues(alpha: .4),),
                ),
                child: Column(
                  children: [
                    Icon(Icons.workspace_premium_rounded,
                        color: palette.accentGold, size: 56,),
                    const SizedBox(height: 12),
                    Text('Collect Story Premium',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: palette.textPrimary,),),
                    const SizedBox(height: 8),
                    Text('Une expérience en préparation',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 14, color: palette.textSecondary,),),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: palette.border),),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline, color: palette.accentGold),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Text(
                                    status.reported
                                        ? 'Statut Premium non confirmé'
                                        : 'Abonnements à venir',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: palette.textPrimary,),),),
                          ],),
                      const SizedBox(height: 10),
                      Text(
                          status.reported
                              ? 'Un ancien statut figure dans ce profil. Aucun droit payant n’est confirmé par le serveur.'
                              : 'Les formules, tarifs et modalités seront annoncés après validation.',
                          style: TextStyle(color: palette.textSecondary),),
                      const SizedBox(height: 8),
                      Text(
                          'Les fonctionnalités gratuites existantes restent accessibles.',
                          style: TextStyle(color: palette.textSecondary),),
                    ],),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: null,
                style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12,),),
                child: const Text('Achats non disponibles',
                    textAlign: TextAlign.center,),
              ),
              const SizedBox(height: 8),
              Text('Restauration et gestion d’abonnement non disponibles.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: palette.textTertiary, fontSize: 12),),
              const SizedBox(height: 28),
              Text('Fonctionnalités à l’étude',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: palette.textPrimary,),),
              const SizedBox(height: 12),
              for (final feature in PremiumFeature.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.circle_outlined,
                            color: palette.accentGold, size: 18,),
                        const SizedBox(width: 10),
                        Expanded(
                            child: Text(feature.title,
                                style: TextStyle(
                                    color: palette.textSecondary,
                                    fontWeight: FontWeight.w600,),),),
                      ],),
                ),
              const SizedBox(height: 16),
              Text(
                  'Aucun achat ni renouvellement ne peut être effectué depuis cette version. Les avantages et conditions ne sont pas finalisés.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: palette.textTertiary, fontSize: 12),),
            ],
          ),
        ),
      ),
    );
  }
}
