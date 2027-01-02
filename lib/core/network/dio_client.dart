import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../constants/env_config.dart';
import '../errors/exceptions.dart';
import '../services/token_manager.dart';

/// Dio client with authentication interceptors
class DioClient {
  DioClient({TokenManager? tokenManager})
      : this._(EnvConfig.backendOrigin, tokenManager);

  @visibleForTesting
  DioClient.forConfigurationTest({
    required String configured,
    required bool debugMode,
    TokenManager? tokenManager,
  }) : this._(
          EnvConfig.resolveBackendOrigin(
              configured: configured, debugMode: debugMode,),
          tokenManager,
        );

  DioClient._(this._backendOrigin, TokenManager? tokenManager)
      : _tokenManager = tokenManager ?? TokenManager() {
    _dio = Dio(
      BaseOptions(
        baseUrl: _backendOrigin?.origin ?? '',
        followRedirects: false,
        maxRedirects: 0,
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
  final Uri? _backendOrigin;
  static const _retryKey = 'collectStoryAuthRetried';
  static const expectedAccessTokenKey = 'collectStoryExpectedAccessToken';
  static const expectedFirebaseUidKey = 'collectStoryExpectedFirebaseUid';
  static const _firebaseUidKey = 'collectStoryFirebaseUid';
  Future<String?>? _refreshInFlight;
  String? _refreshForAccess;
  String? _lastRotatedFrom;
  String? _lastRotatedTo;

  Dio get dio => _dio;

  void _setupInterceptors() {
    // Request interceptor - add auth token
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          // Never trust the mutable BaseOptions or a caller's redirect policy
          // as the origin authorization for a credential-bearing request.
          final backend = _backendOrigin;
          Uri? uri;
          try {
            uri = options.uri;
          } catch (_) {
            uri = null;
          }
          if (backend == null ||
              uri == null ||
              uri.userInfo.isNotEmpty ||
              uri.scheme != backend.scheme ||
              uri.host != backend.host ||
              uri.port != backend.port) {
            options.headers
                .removeWhere((key, _) => key.toLowerCase() == 'authorization');
            return handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.cancel,
                message: 'Backend origin is unavailable or unauthorized.',
              ),
            );
          }
          options.followRedirects = false;
          options.maxRedirects = 0;
          final path = uri.path;
          // The auth exchange and refresh carry credentials only in their body.
          if (_isAuthExchange(path)) {
            options.headers.remove('Authorization');
          } else if (_requiresFirebaseAuthentication(path)) {
            final expectedUid = options.extra[expectedFirebaseUidKey];
            try {
              final firebaseUser = FirebaseAuth.instance.currentUser;
              if (expectedUid != null && expectedUid != firebaseUser?.uid) {
                return handler.reject(
                  DioException(
                    requestOptions: options,
                    type: DioExceptionType.cancel,
                    message: 'Collection account changed.',
                  ),
                );
              }
              if (options.extra[_retryKey] == true &&
                  options.extra[_firebaseUidKey] != firebaseUser?.uid) {
                return handler.reject(
                  DioException(
                    requestOptions: options,
                    type: DioExceptionType.cancel,
                    message: 'Firebase session changed.',
                  ),
                );
              }
              if (firebaseUser != null) {
                options.extra[_firebaseUidKey] = firebaseUser.uid;
              }
              final firebaseToken = await firebaseUser?.getIdToken();
              if (expectedUid != null &&
                  FirebaseAuth.instance.currentUser?.uid != expectedUid) {
                return handler.reject(
                  DioException(
                    requestOptions: options,
                    type: DioExceptionType.cancel,
                    message: 'Collection account changed.',
                  ),
                );
              }
              if (firebaseToken != null && firebaseToken.isNotEmpty) {
                options.headers['Authorization'] = 'Bearer $firebaseToken';
              } else {
                options.headers.remove('Authorization');
                if (expectedUid != null) {
                  return handler.reject(
                    DioException(
                      requestOptions: options,
                      type: DioExceptionType.cancel,
                      message: 'Collection authentication unavailable.',
                    ),
                  );
                }
              }
            } catch (_) {
              options.headers.remove('Authorization');
              if (expectedUid != null) {
                return handler.reject(
                  DioException(
                    requestOptions: options,
                    type: DioExceptionType.cancel,
                    message: 'Collection authentication unavailable.',
                  ),
                );
              }
            }
          } else {
            try {
              final token = await _tokenManager.getAccessToken();
              final expectedAccess = options.extra[expectedAccessTokenKey];
              if (expectedAccess != null && expectedAccess != token) {
                return handler.reject(
                  DioException(
                    requestOptions: options,
                    type: DioExceptionType.cancel,
                    message: 'Authentication session changed.',
                  ),
                );
              }
              if (options.extra[_retryKey] == true &&
                  options.headers['Authorization'] != 'Bearer $token') {
                // Account changed since the retry was authorized: do not replay
                // an old operation under a new account.
                return handler.reject(
                  DioException(
                    requestOptions: options,
                    type: DioExceptionType.cancel,
                    message: 'Authentication session changed.',
                  ),
                );
              }
              if (token != null && token.isNotEmpty) {
                options.headers['Authorization'] = 'Bearer $token';
              } else {
                options.headers.remove('Authorization');
              }
            } catch (_) {
              return handler.reject(
                DioException(
                  requestOptions: options,
                  message: 'Authentication storage unavailable.',
                ),
              );
            }
          }

          if (kDebugMode) {
            print('➡️  REQUEST: ${options.method}');
          }

          return handler.next(options);
        },
        onResponse: (response, handler) {
          if (kDebugMode) {
            print(
              '⬅️  RESPONSE: ${response.statusCode}',
            );
          }
          return handler.next(response);
        },
        onError: (error, handler) async {
          if (kDebugMode) {
            print(
              '❌ ERROR: ${error.response?.statusCode} (${error.type.name})',
            );
          }

          final request = error.requestOptions;
          final path = request.uri.path;
          // Preserve #34's forced Firebase ID-token renewal, once only and
          // only for the same account. Deletion requires recent login, not a retry.
          final isAccountDeletion = path == '/api/v1/users/me' &&
              request.method.toUpperCase() == 'DELETE';
          if (error.response?.statusCode == 401 &&
              _requiresFirebaseAuthentication(path) &&
              !isAccountDeletion &&
              request.extra[_retryKey] != true) {
            try {
              final user = FirebaseAuth.instance.currentUser;
              if (user != null && user.uid == request.extra[_firebaseUidKey]) {
                final fresh = await user.getIdToken(true);
                if (fresh != null &&
                    fresh.isNotEmpty &&
                    FirebaseAuth.instance.currentUser?.uid == user.uid) {
                  request.extra[_retryKey] = true;
                  request.headers['Authorization'] = 'Bearer $fresh';
                  return handler.resolve(await _dio.fetch(request));
                }
              }
            } on DioException catch (retryError) {
              return handler.next(retryError);
            } catch (_) {
              // A missing, revoked or changed Firebase account must not trigger JWT exchange.
            }
          }

          // Never recursively refresh an exchange or retry a retry.
          if (error.response?.statusCode == 401 &&
              !_isAuthExchange(path) &&
              !_requiresFirebaseAuthentication(path) &&
              request.extra[expectedAccessTokenKey] == null &&
              request.extra[_retryKey] != true) {
            final authorization = request.headers['Authorization'];
            if (authorization is String &&
                authorization.startsWith('Bearer ')) {
              final rejected = authorization.substring(7);
              final refreshed = await _refreshFor(rejected);
              if (refreshed != null) {
                try {
                  if (await _tokenManager.getAccessToken() == refreshed) {
                    request.extra[_retryKey] = true;
                    request.headers['Authorization'] = 'Bearer $refreshed';
                    return handler.resolve(await _dio.fetch(request));
                  }
                } on DioException catch (retryError) {
                  return handler.next(retryError);
                } catch (_) {
                  // Secure storage failure: preserve the original response.
                }
              }
            }
          }

          // Keep Firebase account deletion and authentication responses intact.
          if (_isAuthExchange(path) || isAccountDeletion) {
            return handler.next(error);
          }
          // Completing the handler explicitly avoids asynchronous uncaught
          // exceptions/deadlocks. The mapped domain error stays on DioException.
          try {
            _handleDioError(error);
          } catch (mapped) {
            return handler.next(error.copyWith(error: mapped));
          }
          return handler.next(error);
        },
      ),
    );
  }

  bool _isAuthExchange(String path) =>
      path == '/api/v1/auth/firebase' || path == '/api/v1/auth/refresh';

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

  Future<String?> _refreshFor(String rejectedAccess) async {
    try {
      // Concurrent callers observing the same rejected token share one rotation.
      if (_refreshInFlight != null && _refreshForAccess == rejectedAccess) {
        return await _refreshInFlight!;
      }
      final currentAccess = await _tokenManager.getAccessToken();
      if (_refreshInFlight != null && _refreshForAccess == rejectedAccess) {
        return await _refreshInFlight!;
      }
      if (currentAccess != rejectedAccess) {
        // An already completed rotation is reusable only for its predecessor.
        return rejectedAccess == _lastRotatedFrom &&
                currentAccess == _lastRotatedTo
            ? currentAccess
            : null;
      }
      if (_refreshInFlight != null) return null;
      _refreshForAccess = rejectedAccess;
      final operation = _performRefresh(rejectedAccess);
      _refreshInFlight = operation;
      try {
        return await operation;
      } finally {
        if (identical(_refreshInFlight, operation)) {
          _refreshInFlight = null;
          _refreshForAccess = null;
        }
      }
    } catch (_) {
      return null;
    }
  }

  Future<String?> _performRefresh(String rejectedAccess) async {
    final refreshToken = await _tokenManager.getRefreshToken();
    if (refreshToken == null ||
        refreshToken.isEmpty ||
        await _tokenManager.getAccessToken() != rejectedAccess) {
      return null;
    }
    try {
      final response = await _dio.post(
        '/api/v1/auth/refresh',
        data: {'refresh_token': refreshToken},
      );
      final data = response.data;
      if (response.statusCode != 200 || data is! Map) return null;
      final newAccess = data['access_token'];
      final newRefresh = data['refresh_token'];
      final expiresIn = data['expires_in'];
      if (newAccess is! String ||
          newAccess.isEmpty ||
          newRefresh is! String ||
          newRefresh.isEmpty ||
          newRefresh == refreshToken ||
          expiresIn is! int ||
          expiresIn <= 0) {
        return null;
      }
      final saved = await _tokenManager.replaceTokensIfRefreshMatches(
        expectedRefresh: refreshToken,
        accessToken: newAccess,
        refreshToken: newRefresh,
        expiry: DateTime.now().add(Duration(seconds: expiresIn)),
      );
      if (!saved) return null;
      _lastRotatedFrom = rejectedAccess;
      _lastRotatedTo = newAccess;
      return newAccess;
    } on DioException catch (error) {
      // Transient network, server or quota errors must not erase a valid session.
      // A definitive rejection clears only the session that was actually used.
      if (error.response?.statusCode == 401 ||
          error.response?.statusCode == 403) {
        await _tokenManager.clearTokensIfRefreshMatches(refreshToken);
      }
      return null;
    } catch (_) {
      return null;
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
        final data = error.response?.data;
        final message = data is Map
            ? (data['detail'] ?? data['error'] ?? 'Unknown error').toString()
            : 'Unknown error';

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
