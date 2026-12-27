import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../constants/env_config.dart';
import '../errors/exceptions.dart';
import '../services/token_manager.dart';

/// Dio client with authentication interceptors
class DioClient {
  DioClient({TokenManager? tokenManager})
      : _tokenManager = tokenManager ?? TokenManager() {
    _dio = Dio(
      BaseOptions(
        baseUrl: EnvConfig.fastApiBaseUrl,
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    _setupInterceptors();
  }
  late final Dio _dio;
  final TokenManager _tokenManager;

  Dio get dio => _dio;

  void _setupInterceptors() {
    // Request interceptor - add auth token
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          // Content providers are proxied only with a Firebase ID token.
          // Other legacy API routes keep their existing backend JWT contract.
          if (_requiresFirebaseAuthentication(options.path)) {
            try {
              final firebaseUser = FirebaseAuth.instance.currentUser;
              final firebaseToken = await firebaseUser?.getIdToken();
              if (firebaseToken != null && firebaseToken.isNotEmpty) {
                options.headers['Authorization'] = 'Bearer $firebaseToken';
              } else {
                options.headers.remove('Authorization');
              }
            } catch (_) {
              options.headers.remove('Authorization');
            }
          } else {
            final token = await _tokenManager.getAccessToken();
            if (token != null) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          }

          if (kDebugMode) {
            print('➡️  REQUEST: ${options.method} ${options.path}');
          }

          return handler.next(options);
        },
        onResponse: (response, handler) {
          if (kDebugMode) {
            print(
              '⬅️  RESPONSE: ${response.statusCode} ${response.requestOptions.path}',
            );
          }
          return handler.next(response);
        },
        onError: (error, handler) async {
          if (kDebugMode) {
            print(
              '❌ ERROR: ${error.response?.statusCode} ${error.requestOptions.path}',
            );
            print('   Message: ${error.message}');
          }

          // Handle 401 - Token expired, try to refresh. A single retry is
          // allowed per request to avoid refresh loops.
          if (error.response?.statusCode == 401 &&
              error.requestOptions.extra['_retriedAfterAuth'] != true) {
            if (_requiresFirebaseAuthentication(error.requestOptions.path)) {
              // The cached Firebase ID token may be stale or revoked
              // server-side: force-refresh it and retry once.
              final firebaseUser = FirebaseAuth.instance.currentUser;
              final freshToken =
                  await firebaseUser?.getIdToken(true).catchError((_) => null);
              if (freshToken != null && freshToken.isNotEmpty) {
                error.requestOptions.headers['Authorization'] =
                    'Bearer $freshToken';
                error.requestOptions.extra['_retriedAfterAuth'] = true;
                try {
                  final response = await _dio.fetch(error.requestOptions);
                  return handler.resolve(response);
                } catch (e) {
                  return handler.next(error);
                }
              }
            } else {
              final refreshed = await _handleTokenRefresh();
              if (refreshed) {
                // Retry request with new token
                final token = await _tokenManager.getAccessToken();
                error.requestOptions.headers['Authorization'] =
                    'Bearer $token';
                error.requestOptions.extra['_retriedAfterAuth'] = true;

                try {
                  final response = await _dio.fetch(error.requestOptions);
                  return handler.resolve(response);
                } catch (e) {
                  return handler.next(error);
                }
              } else {
                // Refresh failed, clear tokens
                await _tokenManager.clearTokens();
              }
            }
          }

          // Preserve the account-deletion reauthentication signal so the
          // repository can display the specific requires-recent-login action.
          final detail = error.response?.data is Map
              ? error.response?.data['detail']?.toString()
              : null;
          final isAccountDeletion = error.requestOptions.path == '/api/v1/users/me' &&
              error.requestOptions.method.toUpperCase() == 'DELETE';
          if (detail != 'requires-recent-login' && !isAccountDeletion) {
            _handleDioError(error);
          }
          return handler.next(error);
        },
      ),
    );
  }

  bool _requiresFirebaseAuthentication(String path) {
    return path.startsWith('/api/v1/content/') ||
        path.startsWith('/api/v1/youtube/') ||
        path.startsWith('/api/v1/search/') ||
        path.startsWith('/api/v1/collections/') ||
        path.startsWith('/api/v1/viewing-history/') ||
        path.startsWith('/api/v1/gamification/') ||
        path.startsWith('/api/v1/quiz/') ||
        path.startsWith('/api/v1/users/');
  }

  Future<bool> _handleTokenRefresh() async {
    try {
      final refreshToken = await _tokenManager.getRefreshToken();
      if (refreshToken == null) return false;

      final response = await _dio.post(
        '/api/v1/auth/refresh',
        data: {'refresh_token': refreshToken},
        options: Options(
          headers: {'Authorization': null}, // No auth header for refresh
        ),
      );

      if (response.statusCode == 200) {
        final data = response.data as Map<String, dynamic>;
        final accessToken = data['access_token'] as String?;
        final refreshToken = data['refresh_token'] as String?;
        if (accessToken != null && refreshToken != null) {
          await _tokenManager.saveTokens(
            accessToken: accessToken,
            refreshToken: refreshToken,
          );
        }
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  void _handleDioError(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        throw const NetworkException(
          'Connection timeout. Please check your internet connection.',
        );

      case DioExceptionType.badCertificate:
        throw const NetworkException(
          'SSL certificate error. Please check your connection.',
        );

      case DioExceptionType.badResponse:
        final statusCode = error.response?.statusCode;
        final message =
            (error.response?.data?['detail'] as String?) ?? 'Unknown error';

        switch (statusCode) {
          case 400:
            throw const ValidationException(
              'Invalid request. Please check your input.',
            );
          case 401:
            throw const AuthenticationException(
              'Session expired. Please log in again.',
            );
          case 403:
            throw const AuthenticationException(
              'Access denied. Insufficient permissions.',
            );
          case 404:
            throw const NotFoundException('Resource not found.');
          case 429:
            throw const RateLimitException(
              'Too many requests. Please try again later.',
            );
          case 500:
          case 502:
          case 503:
            throw const ServerException(
              'Server error. Please try again later.',
            );
          default:
            throw ServerException('HTTP Error $statusCode: $message');
        }

      case DioExceptionType.cancel:
        throw const NetworkException('Request was cancelled.');

      case DioExceptionType.connectionError:
        throw const NetworkException('No internet connection.');

      case DioExceptionType.unknown:
        throw ServerException('Unexpected error: ${error.message}');
    }
  }
}
