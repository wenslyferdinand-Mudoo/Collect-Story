import 'package:equatable/equatable.dart';

import 'badge_entity.dart';

class UserEntity extends Equatable {
  const UserEntity({
    required this.id,
    required this.email,
    this.displayName,
    this.photoUrl,
    required this.createdAt,
    this.lastLoginAt,
    this.totalXp = 0,
    this.currentLevel = 1,
    this.levelTitle = 'Beginner Watcher',
    this.badges = const [],
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.lastActivityDate,
    this.totalMovies = 0,
    this.totalSeries = 0,
    this.totalAnime = 0,
    this.totalManga = 0,
    this.totalComics = 0,
    this.totalWatchTimeMinutes = 0,
    this.favoriteGenres = const [],
    this.isPremium = false,
    this.premiumExpiryDate,
    this.preferences = const {},
  });
  final String id;
  final String email;
  final String? displayName;
  final String? photoUrl;
  final DateTime createdAt;
  final DateTime? lastLoginAt;

  // Gamification
  final int totalXp;
  final int currentLevel;
  final String levelTitle;
  final List<BadgeEntity> badges;
  final int currentStreak;
  final int longestStreak;
  final DateTime? lastActivityDate;

  // Stats
  final int totalMovies;
  final int totalSeries;
  final int totalAnime;
  final int totalManga;
  final int totalComics;
  final int totalWatchTimeMinutes; // Estimated

  // Preferences
  final List<String> favoriteGenres;
  final bool isPremium;
  final DateTime? premiumExpiryDate;
  final Map<String, dynamic> preferences;

  @override
  List<Object?> get props => [
        id,
        email,
        totalXp,
        currentLevel,
      ];

  // Linear cumulative level threshold: XP(n) = round(100 × n × 1.5)
  int get xpForNextLevel {
    final nextLevel = currentLevel + 1;
    return (100 * nextLevel * 1.5).round();
  }

  int get xpForCurrentLevel {
    if (currentLevel <= 1) return 0;
    return (100 * currentLevel * 1.5).round();
  }

  double get levelProgress {
    final xpForNext = xpForNextLevel;
    final xpForCurrent = xpForCurrentLevel;
    final xpInLevel = totalXp - xpForCurrent;
    final xpNeeded = xpForNext - xpForCurrent;
    if (xpNeeded <= 0) return 1.0;
    return (xpInLevel / xpNeeded).clamp(0.0, 1.0);
  }

  int get xpToNextLevel {
    return xpForNextLevel - totalXp;
  }

  int get totalItems {
    return totalMovies + totalSeries + totalAnime + totalManga + totalComics;
  }

  String get formattedWatchTime {
    final hours = totalWatchTimeMinutes ~/ 60;
    final days = hours ~/ 24;

    if (days > 0) {
      final remainingHours = hours % 24;
      return '${days}j ${remainingHours}h';
    } else if (hours > 0) {
      final minutes = totalWatchTimeMinutes % 60;
      return '${hours}h ${minutes}m';
    } else {
      return '${totalWatchTimeMinutes}m';
    }
  }

  bool get shouldCheckStreak {
    if (lastActivityDate == null) return true;
    final now = DateTime.now();
    final lastActivity = DateTime(
      lastActivityDate!.year,
      lastActivityDate!.month,
      lastActivityDate!.day,
    );
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    return lastActivity.isAtSameMomentAs(yesterday);
  }

  bool get hasStreakToday {
    if (lastActivityDate == null) return false;
    final now = DateTime.now();
    final lastActivity = DateTime(
      lastActivityDate!.year,
      lastActivityDate!.month,
      lastActivityDate!.day,
    );
    final today = DateTime(now.year, now.month, now.day);

    return lastActivity.isAtSameMomentAs(today);
  }

  UserEntity copyWith({
    String? id,
    String? email,
    String? displayName,
    String? photoUrl,
    bool clearPhotoUrl = false,
    DateTime? createdAt,
    DateTime? lastLoginAt,
    int? totalXp,
    int? currentLevel,
    String? levelTitle,
    List<BadgeEntity>? badges,
    int? currentStreak,
    int? longestStreak,
    DateTime? lastActivityDate,
    int? totalMovies,
    int? totalSeries,
    int? totalAnime,
    int? totalManga,
    int? totalComics,
    int? totalWatchTimeMinutes,
    List<String>? favoriteGenres,
    bool? isPremium,
    DateTime? premiumExpiryDate,
    Map<String, dynamic>? preferences,
  }) {
    return UserEntity(
      id: id ?? this.id,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      photoUrl: clearPhotoUrl ? null : (photoUrl ?? this.photoUrl),
      createdAt: createdAt ?? this.createdAt,
      lastLoginAt: lastLoginAt ?? this.lastLoginAt,
      totalXp: totalXp ?? this.totalXp,
      currentLevel: currentLevel ?? this.currentLevel,
      levelTitle: levelTitle ?? this.levelTitle,
      badges: badges ?? this.badges,
      currentStreak: currentStreak ?? this.currentStreak,
      longestStreak: longestStreak ?? this.longestStreak,
      lastActivityDate: lastActivityDate ?? this.lastActivityDate,
      totalMovies: totalMovies ?? this.totalMovies,
      totalSeries: totalSeries ?? this.totalSeries,
      totalAnime: totalAnime ?? this.totalAnime,
      totalManga: totalManga ?? this.totalManga,
      totalComics: totalComics ?? this.totalComics,
      totalWatchTimeMinutes:
          totalWatchTimeMinutes ?? this.totalWatchTimeMinutes,
      favoriteGenres: favoriteGenres ?? this.favoriteGenres,
      isPremium: isPremium ?? this.isPremium,
      premiumExpiryDate: premiumExpiryDate ?? this.premiumExpiryDate,
      preferences: preferences ?? this.preferences,
    );
  }
}
