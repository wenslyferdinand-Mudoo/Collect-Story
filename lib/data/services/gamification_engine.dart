import 'package:logger/logger.dart';

import '../../domain/entities/user_entity.dart';
import '../datasources/remote/backend_api_service.dart';

/// Client facade for gamification commands.
///
/// Authoritative XP, streak, counters, and badges are written by FastAPI.
/// This class intentionally contains no Firestore write path.
class GamificationEngine {
  GamificationEngine({
    BackendApiService? api,
    Logger? logger,
  })  : _api = api ?? BackendApiService(),
        _logger = logger ?? Logger();

  final BackendApiService _api;
  final Logger _logger;

  /// Ask the backend to record today's activity for the authenticated user.
  Future<StreakDelta?> onAppOpened(UserEntity user) async {
    try {
      final response = await _api.recordActivity();
      final data = response.data ?? const <String, dynamic>{};
      return StreakDelta(
        previousStreak: (data['previous_streak'] as num?)?.toInt() ?? 0,
        newStreak: (data['new_streak'] as num?)?.toInt() ?? 0,
        longestStreak: (data['longest_streak'] as num?)?.toInt() ?? 0,
        countedToday: data['counted_today'] == true,
      );
    } catch (error) {
      _logger.w('[GamificationEngine] backend activity recording failed: $error');
      return null;
    }
  }
}

/// Backend result used by the authentication flow for streak feedback.
class StreakDelta {
  const StreakDelta({
    required this.previousStreak,
    required this.newStreak,
    required this.longestStreak,
    required this.countedToday,
  });

  final int previousStreak;
  final int newStreak;
  final int longestStreak;
  final bool countedToday;

  bool get extended => newStreak > previousStreak && !countedToday;
}
