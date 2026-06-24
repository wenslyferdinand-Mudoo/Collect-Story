import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/premium_features.dart';

/// `true` if the currently logged-in user has an active premium subscription.
///
/// Reads from the live `UserEntity.isPremium` flag (hydrated from Firestore,
/// which itself is updated by the in-app purchase webhook handler — see
/// `backend/app/api/v1/endpoints/billing.py` once RevenueCat / Stripe are
/// wired in).
final isPremiumProvider = Provider<bool>((ref) {
  final user = ref.watch(authProvider).user;
  return user?.isPremium ?? false;
});

/// Premium status with optional expiry date (so the UI can show "expires in
/// X days").
class PremiumStatus {
  const PremiumStatus({required this.active, this.expiresAt});
  final bool active;
  final DateTime? expiresAt;

  bool get isLifetime => active && expiresAt == null;
  Duration? get remaining =>
      expiresAt?.difference(DateTime.now());
}

final premiumStatusProvider = Provider<PremiumStatus>((ref) {
  final user = ref.watch(authProvider).user;
  if (user == null) return const PremiumStatus(active: false);
  return PremiumStatus(
    active: user.isPremium,
    expiresAt: user.premiumExpiryDate,
  );
});

/// Helper used by feature-gated UI: returns `true` if the user can access
/// a given premium feature (or always `true` for non-premium features that
/// the caller forgot to remove from this enum — fail-open by design).
bool canAccess(WidgetRef ref, PremiumFeature feature) {
  // Today, every PremiumFeature requires the same flag. If we ever introduce
  // tiers (silver / gold / family), branch here.
  return ref.watch(isPremiumProvider);
}
