import 'package:equatable/equatable.dart';

class BadgeEntity extends Equatable {

  const BadgeEntity({
    required this.id,
    required this.name,
    required this.description,
    required this.iconPath,
    this.rarity = BadgeRarity.common,
    this.isUnlocked = false,
    this.unlockedAt,
    this.xpBonus,
    this.criteria,
  });
  final String id;
  final String name;
  final String description;
  final String iconPath;
  final BadgeRarity rarity;
  final bool isUnlocked;
  final DateTime? unlockedAt;
  final int? xpBonus;
  final Map<String, dynamic>? criteria;

  @override
  List<Object?> get props => [id, isUnlocked, unlockedAt];

  BadgeEntity copyWith({
    String? id,
    String? name,
    String? description,
    String? iconPath,
    BadgeRarity? rarity,
    bool? isUnlocked,
    DateTime? unlockedAt,
    int? xpBonus,
    Map<String, dynamic>? criteria,
  }) {
    return BadgeEntity(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      iconPath: iconPath ?? this.iconPath,
      rarity: rarity ?? this.rarity,
      isUnlocked: isUnlocked ?? this.isUnlocked,
      unlockedAt: unlockedAt ?? this.unlockedAt,
      xpBonus: xpBonus ?? this.xpBonus,
      criteria: criteria ?? this.criteria,
    );
  }

  // Predefined badges
  static const List<BadgeEntity> predefinedBadges = [
    // Common
    BadgeEntity(
      id: 'first_watch',
      name: 'Premier Pas',
      description: 'Ajoute ton premier contenu à ta collection',
      iconPath: 'assets/badges/first_watch.png',
      xpBonus: 10,
    ),
    BadgeEntity(
      id: 'cinema_explorer',
      name: 'Explorateur',
      description: 'Ajoute 5 films à ta collection',
      iconPath: 'assets/badges/explorer.png',
      xpBonus: 25,
    ),
    BadgeEntity(
      id: 'anime_starter',
      name: 'Otaku Débutant',
      description: 'Ajoute ton premier anime',
      iconPath: 'assets/badges/anime_starter.png',
      xpBonus: 15,
    ),
    
    // Uncommon
    BadgeEntity(
      id: 'memory_builder',
      name: 'Architecte de Mémoires',
      description: 'Ajoute 10 tags mémoire à ta collection',
      iconPath: 'assets/badges/memory_builder.png',
      rarity: BadgeRarity.uncommon,
      xpBonus: 50,
    ),
    BadgeEntity(
      id: 'critic',
      name: 'Critique',
      description: 'Écris 10 reviews',
      iconPath: 'assets/badges/critic.png',
      rarity: BadgeRarity.uncommon,
      xpBonus: 50,
    ),
    BadgeEntity(
      id: 'streak_7',
      name: 'Semaine Parfaite',
      description: 'Maintiens une streak de 7 jours',
      iconPath: 'assets/badges/streak_7.png',
      rarity: BadgeRarity.uncommon,
      xpBonus: 75,
    ),
    
    // Rare
    BadgeEntity(
      id: '100_collection_club',
      name: 'Club des 100',
      description: 'Atteins 100 items dans ta collection',
      iconPath: 'assets/badges/100_club.png',
      rarity: BadgeRarity.rare,
      xpBonus: 150,
    ),
    BadgeEntity(
      id: 'consistency_master',
      name: 'Maître de la Consistance',
      description: 'Maintiens une streak de 30 jours',
      iconPath: 'assets/badges/consistency_master.png',
      rarity: BadgeRarity.rare,
      xpBonus: 200,
    ),
    BadgeEntity(
      id: 'quiz_wizard',
      name: 'Sorcier du Quiz',
      description: 'Complète 10 quizzes avec un score parfait',
      iconPath: 'assets/badges/quiz_wizard.png',
      rarity: BadgeRarity.rare,
      xpBonus: 100,
    ),
    
    // Epic
    BadgeEntity(
      id: 'level_20',
      name: 'Maître Collectionneur',
      description: 'Atteins le niveau 20',
      iconPath: 'assets/badges/level_20.png',
      rarity: BadgeRarity.epic,
      xpBonus: 300,
    ),
    BadgeEntity(
      id: '500_collection_club',
      name: 'Club des 500',
      description: 'Atteins 500 items dans ta collection',
      iconPath: 'assets/badges/500_club.png',
      rarity: BadgeRarity.epic,
      xpBonus: 400,
    ),
    BadgeEntity(
      id: 'genre_diversifier',
      name: 'Diversificateur',
      description: 'Collectionne dans 15 genres différents',
      iconPath: 'assets/badges/diversifier.png',
      rarity: BadgeRarity.epic,
      xpBonus: 250,
    ),
    
    // Legendary
    BadgeEntity(
      id: 'legendary_collector',
      name: 'Collectionneur Légendaire',
      description: 'Atteins 1000 items dans ta collection',
      iconPath: 'assets/badges/legendary.png',
      rarity: BadgeRarity.legendary,
      xpBonus: 1000,
    ),
    BadgeEntity(
      id: 'level_50',
      name: 'Immortel du Cinéma',
      description: 'Atteins le niveau 50',
      iconPath: 'assets/badges/level_50.png',
      rarity: BadgeRarity.legendary,
      xpBonus: 2000,
    ),
    BadgeEntity(
      id: 'streak_365',
      name: 'Année Parfaite',
      description: 'Maintiens une streak de 365 jours',
      iconPath: 'assets/badges/streak_365.png',
      rarity: BadgeRarity.legendary,
      xpBonus: 5000,
    ),
  ];

  static BadgeEntity? getById(String id) {
    try {
      return predefinedBadges.firstWhere((b) => b.id == id);
    } catch (_) {
      return null;
    }
  }
}

enum BadgeRarity {
  common,
  uncommon,
  rare,
  epic,
  legendary,
}

extension BadgeRarityExtension on BadgeRarity {
  String get displayName {
    switch (this) {
      case BadgeRarity.common:
        return 'Commun';
      case BadgeRarity.uncommon:
        return 'Peu Commun';
      case BadgeRarity.rare:
        return 'Rare';
      case BadgeRarity.epic:
        return 'Épique';
      case BadgeRarity.legendary:
        return 'Légendaire';
    }
  }

  String get color {
    switch (this) {
      case BadgeRarity.common:
        return '#9E9E9E';
      case BadgeRarity.uncommon:
        return '#4CAF50';
      case BadgeRarity.rare:
        return '#2196F3';
      case BadgeRarity.epic:
        return '#9C27B0';
      case BadgeRarity.legendary:
        return '#FFD700';
    }
  }
}
