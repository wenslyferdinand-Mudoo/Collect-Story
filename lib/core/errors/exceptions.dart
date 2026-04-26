/*
 * Collect Story - Custom Exceptions
 * Application-specific exception types
 */

/// Base server exception
class ServerException implements Exception {
  
  const ServerException(this.message);
  final String message;
  
  @override
  String toString() => 'ServerException: $message';
}

/// Authentication exception
class AuthenticationException implements Exception {
  
  const AuthenticationException(this.message);
  final String message;
  
  @override
  String toString() => 'AuthenticationException: $message';
}

/// Not found exception
class NotFoundException implements Exception {
  
  const NotFoundException(this.message);
  final String message;
  
  @override
  String toString() => 'NotFoundException: $message';
}

/// Rate limit exception
class RateLimitException implements Exception {
  
  const RateLimitException(this.message);
  final String message;
  
  @override
  String toString() => 'RateLimitException: $message';
}

/// Cache exception
class CacheException implements Exception {
  
  const CacheException(this.message);
  final String message;
  
  @override
  String toString() => 'CacheException: $message';
}

/// Validation exception
class ValidationException implements Exception {
  
  const ValidationException(this.message);
  final String message;
  
  @override
  String toString() => 'ValidationException: $message';
}

/// Network exception
class NetworkException implements Exception {
  
  const NetworkException(this.message);
  final String message;
  
  @override
  String toString() => 'NetworkException: $message';
}
