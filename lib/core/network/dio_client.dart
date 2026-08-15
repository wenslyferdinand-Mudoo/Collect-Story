import 'dart:async';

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
          'X-API-Key': EnvConfig.fastApiApiKey,
        },
      ),
    );

    _setupInterceptors();
  }
  late final Dio _dio;
  final TokenManager _tokenManager;
  static const int _maxRetries = 3;

  Dio get dio => _dio;

  void _setupInterceptors() {
    // Request interceptor - add auth token
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          // Add JWT token if available
          final token = await _tokenManager.getAccessToken();
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }

          if (kDebugMode) {
            print('➡️  REQUEST: ${options.method} ${options.path}');
            print('   Headers: ${options.headers}');
          }

          return handler.next(options);
        },
        onResponse: (response, handler) {
          if (kDebugMode) {
            print(
                '⬅️  RESPONSE: ${response.statusCode} ${response.requestOptions.path}',);
          }
          return handler.next(response);
        },
        onError: (error, handler) async {
          if (kDebugMode) {
            print(
                '❌ ERROR: ${error.response?.statusCode} ${error.requestOptions.path}',);
            print('   Message: ${error.message}');
          }

          // Retry transient failures (timeouts, 5xx) with exponential backoff.
          if (_shouldRetry(error)) {
            final attempts =
                (error.requestOptions.extra['_retry_count'] as int?) ?? 0;
            if (attempts < _maxRetries) {
              error.requestOptions.extra['_retry_count'] = attempts + 1;
              final delay = Duration(milliseconds: 500 * (1 << attempts));
              await Future.delayed(delay);
              try {
                final response = await _dio.fetch(error.requestOptions);
                return handler.resolve(response);
              } catch (_) {
                return handler.next(error);
              }
            }
          }

          // Handle 401 - Token expired, try to refresh
          if (error.response?.statusCode == 401) {
            final refreshed = await _handleTokenRefresh();
            if (refreshed) {
              // Retry request with new token
              final token = await _tokenManager.getAccessToken();
              error.requestOptions.headers['Authorization'] = 'Bearer $token';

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

          // Convert Dio errors to custom exceptions
          _handleDioError(error);
          return handler.next(error);
        },
      ),
    );
  }

  bool _shouldRetry(DioException error) {
    final statusCode = error.response?.statusCode;
    if (statusCode != null && statusCode >= 500 && statusCode < 600) {
      return true;
    }
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return true;
      default:
        return false;
    }
  }

  Future<bool> _handleTokenRefresh() async {
    // 1) Try backend refresh token first.
    try {
      final refreshToken = await _tokenManager.getRefreshToken();
      if (refreshToken != null) {
        final response = await _dio.post(
          '/api/v1/auth/refresh',
          data: {'refresh_token': refreshToken},
          options: Options(
            headers: {'Authorization': null},
          ),
        );

        if (response.statusCode == 200) {
          final data = response.data as Map<String, dynamic>;
          final accessToken = data['access_token'] as String?;
          final newRefreshToken = data['refresh_token'] as String?;
          if (accessToken != null && newRefreshToken != null) {
            await _tokenManager.saveTokens(
              accessToken: accessToken,
              refreshToken: newRefreshToken,
            );
            return true;
          }
        }
      }
    } catch (_) {/* fall through to Firebase exchange */}

    // 2) Fallback: exchange Firebase ID token for a fresh backend JWT.
    try {
      final fbUser = FirebaseAuth.instance.currentUser;
      if (fbUser == null) return false;

      final firebaseToken = await fbUser.getIdToken(true);
      if (firebaseToken == null || firebaseToken.isEmpty) return false;

      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/auth/firebase',
        data: {'firebase_token': firebaseToken},
        options: Options(
          headers: {'Authorization': null},
        ),
      );

      if (response.statusCode == 200 && response.data != null) {
        final data = response.data!;
        final accessToken = data['access_token'] as String?;
        final newRefreshToken = data['refresh_token'] as String?;
        final expiresIn = data['expires_in'] as int?;
        if (accessToken != null && newRefreshToken != null) {
          final expiry = expiresIn != null
              ? DateTime.now().add(Duration(seconds: expiresIn))
              : DateTime.now().add(const Duration(hours: 1));
          await _tokenManager.saveTokens(
            accessToken: accessToken,
            refreshToken: newRefreshToken,
            expiry: expiry,
          );
          if (kDebugMode) print('✅ Firebase token exchange succeeded');
          return true;
        }
      }
    } catch (e) {
      if (kDebugMode) print('❌ Firebase token exchange failed: $e');
    }

    return false;
  }

  void _handleDioError(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        throw const NetworkException(
            'Connection timeout. Please check your internet connection.',);

      case DioExceptionType.badCertificate:
        throw const NetworkException(
            'SSL certificate error. Please check your connection.',);

      case DioExceptionType.badResponse:
        final statusCode = error.response?.statusCode;
        final message =
            (error.response?.data?['detail'] as String?) ?? 'Unknown error';

        switch (statusCode) {
          case 400:
            throw const ValidationException(
                'Invalid request. Please check your input.',);
          case 401:
            throw const AuthenticationException(
                'Session expired. Please log in again.',);
          case 403:
            throw const AuthenticationException(
                'Access denied. Insufficient permissions.',);
          case 404:
            throw const NotFoundException('Resource not found.');
          case 429:
            throw const RateLimitException(
                'Too many requests. Please try again later.',);
          case 500:
          case 502:
          case 503:
            throw const ServerException('Server error. Please try again later.');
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
