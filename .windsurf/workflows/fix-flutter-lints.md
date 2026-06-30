---
description: Fix common Flutter lint errors and type issues
tags: [flutter, lint, dart, types, fix]
---

# Fix Flutter Lint Errors

## Common Errors and Solutions

### 1. Type Casting Errors

#### Error: `type 'dynamic' is not a subtype of type 'String'`

**Solution:** Add explicit type casts
```dart
// Before (Error)
final title = data['title'];

// After (Fixed)
final title = data['title'] as String?;
final title = (data['title'] as String?) ?? 'Unknown';
```

### 2. Failure Constructor Errors

#### Error: `The constructor returns type 'dynamic'`

**Solution:** Use named parameters with explicit types
```dart
// lib/core/errors/failures.dart
class Failure {
  final String message;
  final Map<String, dynamic>? errors;

  const Failure({this.message = '', this.errors});
}

class AuthenticationFailure extends Failure {
  const AuthenticationFailure({super.message = '', super.errors});
}

class NetworkFailure extends Failure {
  const NetworkFailure({super.message = '', super.errors});
}

// Usage in repository
return const Left(AuthenticationFailure(
  message: 'Authentication failed',
));
```

### 3. Exception Handling

#### Error: `Undefined class 'ServerException'`

**Solution:** Create proper exception classes
```dart
// lib/core/errors/exceptions.dart
class ServerException implements Exception {
  final String message;
  ServerException(this.message);
}

class NetworkException implements Exception {
  final String message;
  NetworkException(this.message);
}

class AuthenticationException implements Exception {
  final String message;
  AuthenticationException(this.message);
}

class NotFoundException implements Exception {
  final String message;
  NotFoundException(this.message);
}

class RateLimitException implements Exception {
  final String message;
  RateLimitException(this.message);
}

class ValidationException implements Exception {
  final String message;
  ValidationException(this.message);
}
```

### 4. Repository Implementation

#### Pattern for Error Handling
```dart
Future<Either<Failure, ResultType>> someMethod() async {
  try {
    final result = await remoteDataSource.fetchData();
    return Right(result);
  } on ServerException catch (e) {
    return Left(ServerFailure(message: e.message));
  } on NetworkException catch (e) {
    return Left(NetworkFailure(message: e.message));
  } on AuthenticationException catch (e) {
    return Left(AuthenticationFailure(message: e.message));
  } catch (e) {
    return Left(ServerFailure(message: e.toString()));
  }
}
```

### 5. Model Factory Constructors

#### Pattern for JSON Parsing
```dart
factory ModelName.fromJson(Map<String, dynamic> json) {
  return ModelName(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? 'Unknown',
    count: (json['count'] as num?)?.toInt() ?? 0,
    isActive: json['is_active'] as bool? ?? false,
    createdAt: json['created_at'] != null
        ? DateTime.tryParse(json['created_at'] as String)
        : null,
  );
}
```

### 6. Unused Import Warnings

**Quick Fix:** Remove or use the import
```dart
// Remove if not needed
// import 'package:unused_package/unused.dart';

// Or use it
import 'package:used_package/used.dart';
void someFunction() => usedPackageFunction();
```

### 7. Nullable Type Issues

**Pattern:**
```dart
// Safe access with null check
final value = nullableValue?.property ?? defaultValue;

// Force unwrap (only when sure it's not null)
final value = nullableValue!;

// Early return
if (nullableValue == null) return defaultValue;
final value = nullableValue.property;
```

## Quick Fix Commands

### Analyze Project
```bash
cd "c:\Users\Wensly Ferdinand\Documents\collect-story"
flutter analyze
```

### Fix Auto-fixable Issues
```bash
flutter fix --apply
```

### Check Specific File
```bash
dart analyze lib/path/to/file.dart
```

## IDE Shortcuts

- **Quick Fix:** Ctrl + . (Windows/Linux) or Cmd + . (Mac)
- **Import Organization:** Shift + Alt + O
- **Format Document:** Shift + Alt + F

## Before Commit Checklist

- [ ] Run `flutter analyze` - 0 issues
- [ ] Run `flutter test` - all passing
- [ ] No `dynamic` type warnings
- [ ] All exceptions properly typed
- [ ] All failures use named parameters
