/// Catalog of features that are gated behind a Premium subscription.
///
/// Adding a new gated feature is a one-liner here: declare it, then call
/// `PremiumGate.requires(...)` (or `user.isPremium` directly) at the
/// relevant call site. This file is the **single source of truth** so we
/// never end up with feature flags duplicated across screens.
enum PremiumFeature {
  /// Unlimited collection slots (free tier capped by
  /// [AppConstants.freeCollectionLimit]).
  unlimitedCollection,

  /// More than 30 days of historical stats.
  advancedStats,

  /// AI-powered personalized recommendations.
  aiRecommendations,

  /// Exclusive premium-only badges and emblems.
  exclusiveBadges,

  /// Offline mode (cached images + downloaded data).
  offlineMode,

  /// Early access to new features (beta channel).
  earlyAccess,

  /// Premium customer support priority queue.
  prioritySupport,
}

extension PremiumFeatureMeta on PremiumFeature {
  String get title {
    switch (this) {
      case PremiumFeature.unlimitedCollection:
        return 'Collection illimitée';
      case PremiumFeature.advancedStats:
        return 'Statistiques avancées';
      case PremiumFeature.aiRecommendations:
        return 'Recommandations IA';
      case PremiumFeature.exclusiveBadges:
        return 'Badges exclusifs';
      case PremiumFeature.offlineMode:
        return 'Mode hors-ligne';
      case PremiumFeature.earlyAccess:
        return 'Accès anticipé';
      case PremiumFeature.prioritySupport:
        return 'Support prioritaire';
    }
  }

  String get description {
    switch (this) {
      case PremiumFeature.unlimitedCollection:
        return "Plus de limite sur le nombre d'éléments dans ta collection.";
      case PremiumFeature.advancedStats:
        return 'Historique illimité, comparaisons, graphiques détaillés.';
      case PremiumFeature.aiRecommendations:
        return 'Suggestions personnalisées basées sur ton profil.';
      case PremiumFeature.exclusiveBadges:
        return 'Débloque des badges réservés aux membres Premium.';
      case PremiumFeature.offlineMode:
        return 'Consulte ta collection sans connexion internet.';
      case PremiumFeature.earlyAccess:
        return 'Découvre les nouveautés en avant-première.';
      case PremiumFeature.prioritySupport:
        return 'Réponse en moins de 24h, par email dédié.';
    }
  }
}
