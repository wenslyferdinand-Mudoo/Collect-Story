import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/premium_features.dart';

/// Billing and server-side entitlement verification are not implemented.
/// A hydrated profile flag (even with a future or absent expiry) is not
/// proof of a paid entitlement. Existing free features are not restricted.
class PremiumStatus {
  const PremiumStatus({
    required this.active,
    this.reported = false,
    this.expiresAt,
  });

  /// Reserved for a future authenticated server entitlement response.
  final bool active;

  /// Legacy profile marker, shown only as unconfirmed information.
  final bool reported;
  final DateTime? expiresAt;

  bool get isLifetime => active && expiresAt == null;
  Duration? get remaining =>
      active ? expiresAt?.difference(DateTime.now()) : null;
}

final premiumStatusProvider = Provider<PremiumStatus>((ref) {
  final user = ref.watch(authProvider).user;
  return PremiumStatus(
    active: false,
    reported: user?.isPremium ?? false,
    expiresAt: user?.premiumExpiryDate,
  );
});

final isPremiumProvider = Provider<bool>((ref) {
  return ref.watch(premiumStatusProvider).active;
});

/// No local marker authorizes a paid feature. A verified backend entitlement
/// contract must be added before using this gate in any newly paid workflow.
bool canAccess(WidgetRef ref, PremiumFeature feature) =>
    ref.watch(isPremiumProvider);
