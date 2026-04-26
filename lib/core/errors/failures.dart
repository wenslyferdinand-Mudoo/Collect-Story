import 'package:equatable/equatable.dart';

abstract class Failure extends Equatable {

  const Failure({
    required this.message,
    this.code,
  });
  final String message;
  final String? code;

  @override
  List<Object?> get props => [message, code];
}

class ServerFailure extends Failure {
  const ServerFailure({
    required super.message,
    super.code,
  });
}

class CacheFailure extends Failure {
  const CacheFailure({
    required super.message,
    super.code,
  });
}

class NetworkFailure extends Failure {
  const NetworkFailure({
    required super.message,
    super.code,
  });
}

class AuthenticationFailure extends Failure {
  const AuthenticationFailure({
    required super.message,
    super.code,
  });
}

class ValidationFailure extends Failure {
  
  const ValidationFailure({
    required super.message,
    required this.errors,
    super.code,
  });
  final Map<String, String> errors;

  @override
  List<Object?> get props => [message, code, errors];
}

class NotFoundFailure extends Failure {
  const NotFoundFailure({
    required super.message,
    super.code,
  });
}

class UnauthorizedFailure extends Failure {
  const UnauthorizedFailure({
    required super.message,
    super.code,
  });
}

class RateLimitFailure extends Failure {
  
  const RateLimitFailure({
    required super.message,
    this.retryAfter,
    super.code,
  });
  final Duration? retryAfter;

  @override
  List<Object?> get props => [message, code, retryAfter];
}

class UnknownFailure extends Failure {
  const UnknownFailure({
    required super.message,
    super.code,
  });
}
