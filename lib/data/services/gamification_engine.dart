import 'package:logger/logger.dart';

import '../../domain/entities/user_entity.dart';
import '../datasources/remote/backend_api_service.dart';

/// Client orchestration for server-authoritative gamification.
///
/// This class never writes Firestore and never computes rewards. The backend
/// validates events, applies idempotency and returns the authoritative state.
class GamificationEngine {
  GamificationEngine({
    BackendApiService? api,
    Logger? logger,
  })  : _api = api ?? BackendApiService(),
        _logger = logger ?? Logger();

  final BackendApiService _api;
  
  final Logger _logger;

  Future<Map<String, dynamic>?> onAppOpened(UserEntity user) async {
    try {
      final response = await _api.recordActivity();
      final data = response.data;
      final streak = data?['current_streak'] ?? data?['new_streak'];
      if (response.statusCode != 200 || data == null ||
          data['userId'] != user.id || streak is! int || streak < 0 ||
          (data.containsKey('current_streak') && data.containsKey('new_streak') &&
              data['current_streak'] != data['new_streak']) ||
          data['counted_today'] is! bool) {
        return null;
      }
      return data;
    } catch (_) {
      _logger.w('[GamificationEngine] activity request failed');
      return null;
    }
  }

  Future<Map<String, dynamic>> getAuthoritativeStats() async {
    final response = await _api.getGamificationStats();
    if (response.statusCode != 200 || response.data == null) {
      throw StateError('Progression non confirmée.');
    }
    return response.data!;
  }

  /// The collection endpoint has already created the verified item and
  /// awarded its idempotent server-side XP. Refresh only; never award locally.
  Future<Map<String, dynamic>?> onContentAdded({
    required UserEntity user,
    required String contentType,
    bool hasReview = false,
    bool hasMemoryTag = false,
    bool awardBaseXp = false,
  }) async {
    try {
      return await getAuthoritativeStats();
    } catch (_) {
      _logger.w('[GamificationEngine] stats refresh failed');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> getAvailableQuizzes() async {
    final response = await _api.getAvailableQuizzes();
    final raw = response.data?['quizzes'];
    if (response.statusCode != 200 || raw is! List || response.data?['has_more'] != false) {
      throw StateError('Catalogue incomplet. Utilisez le catalogue associé au compte.');
    }
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map(Map<String, dynamic>.from)
        .toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> getQuizHistory() async {
    final response = await _api.getQuizHistory();
    final raw = response.data?['attempts'];
    if (response.statusCode != 200 || raw is! List || response.data?['has_more'] != false) {
      throw StateError('Historique incomplet. Utilisez le catalogue associé au compte.');
    }
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map(Map<String, dynamic>.from)
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> getQuizDetails(String quizId) async {
    final response = await _api.getQuizDetails(quizId);
    return response.data ?? <String, dynamic>{};
  }

  /// Answers are sent to the backend; score, streak and XP are recomputed there.
  Future<Map<String, dynamic>> onQuizCompleted({
    required String quizId,
    required List<int> answers,
    int timeTaken = 0,
  }) async {
    try {
      final response = await _api.submitQuiz(
        quizId: quizId,
        answers: answers,
        timeTaken: timeTaken,
      );
      return response.data ?? <String, dynamic>{};
    } catch (_) {
      _logger.w('[GamificationEngine] quiz submission failed');
      rethrow;
    }
  }
}
