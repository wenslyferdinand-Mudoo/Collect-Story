/// Candidate feature catalogue, not an approved commercial offer.
/// No feature may be gated or promised before server entitlements, billing,
/// user authorization and feature acceptance tests are in place.
enum PremiumFeature {
  /// Potential larger collection capacity, subject to approved offer.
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
        return 'Assistance prioritaire envisagée, délais non définis.';
    }
  }
}
