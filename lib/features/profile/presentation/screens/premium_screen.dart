import 'package:flutter/material.dart';

import '../../../premium/presentation/screens/premium_paywall_screen.dart';

/// Backward-compatible alias kept so the existing GoRouter route
/// (`AppConstants.routePremium`) keeps importing the same symbol.
/// The actual UI lives in `lib/features/premium/...`.
class PremiumScreen extends StatelessWidget {
  const PremiumScreen({super.key});

  @override
  Widget build(BuildContext context) => const PremiumPaywallScreen();
}
