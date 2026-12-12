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
      return response.data;
    } catch (error) {
      _logger.w('[GamificationEngine] activity request failed: $error');
      return null;
    }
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
      final response = await _api.getGamificationStats();
      return response.data;
    } catch (error) {
      _logger.w('[GamificationEngine] stats refresh failed: $error');
      return null;
    }
  }

  /// Quiz answers are sent to the backend; score and XP are recomputed there.
  Future<Map<String, dynamic>?> onQuizCompleted({
    required String quizId,
    required List<int> answers,
  }) async {
    try {
      final response = await _api.completeQuiz(
        quizId: quizId,
        answers: answers,
      );
      return response.data;
    } catch (error) {
      _logger.w('[GamificationEngine] quiz submission failed: $error');
      return null;
    }
  }
}
