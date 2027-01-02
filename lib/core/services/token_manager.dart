import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Token storage manager using flutter_secure_storage.
///
/// A one-time migration from the previous SharedPreferences-backed storage is
/// performed lazily so existing sessions are not invalidated by the upgrade.
class TokenManager {
  static const String _accessTokenKey = 'access_token';
  static const String _refreshTokenKey = 'refresh_token';
  static const String _tokenExpiryKey = 'token_expiry';
  static const String _migrationDoneKey = 'token_storage_migration_done';

  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  // All TokenManager instances share the same secure-storage keys. Serialize
  // migrations and updates so a late network response cannot undo logout.
  static Future<void> _pending = Future<void>.value();
  static int _authAttempt = 0;

  /// In-memory fence shared by all repository instances. A new login or logout
  /// immediately invalidates any older exchange response.
  int beginAuthAttempt() => ++_authAttempt;
  bool isAuthAttemptCurrent(int attempt) => attempt == _authAttempt;

  Future<bool> saveTokensForAuthAttempt({
    required int attempt,
    required bool Function() ownerStillCurrent,
    required String accessToken,
    required String refreshToken,
    required DateTime expiry,
  }) =>
      _serialized(() async {
        await _migrateFromSharedPreferences();
        if (!isAuthAttemptCurrent(attempt) || !ownerStillCurrent()) {
          return false;
        }
        try {
          await _storeTokens(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiry: expiry,
          );
        } catch (_) {
          await _clearStoredTokens();
          return false;
        }
        // A new auth action may have begun while secure storage was awaiting I/O.
        // Within this serialized section, no later credential write can interleave.
        if (!isAuthAttemptCurrent(attempt) || !ownerStillCurrent()) {
          await _clearStoredTokens();
          return false;
        }
        return true;
      });

  Future<bool> clearTokensForAuthAttempt({
    required int attempt,
    required bool Function() ownerStillCurrent,
  }) =>
      _serialized(() async {
        await _migrateFromSharedPreferences();
        if (!isAuthAttemptCurrent(attempt) || !ownerStillCurrent()) {
          return false;
        }
        await _clearStoredTokens();
        return isAuthAttemptCurrent(attempt) && ownerStillCurrent();
      });

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<void> _migrateFromSharedPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_migrationDoneKey) ?? false) return;

    final accessToken = prefs.getString(_accessTokenKey);
    final refreshToken = prefs.getString(_refreshTokenKey);
    final expiryStr = prefs.getString(_tokenExpiryKey);

    if (accessToken != null && accessToken.isNotEmpty) {
      await _secureStorage.write(key: _accessTokenKey, value: accessToken);
    }
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await _secureStorage.write(key: _refreshTokenKey, value: refreshToken);
    }
    if (expiryStr != null && expiryStr.isNotEmpty) {
      await _secureStorage.write(key: _tokenExpiryKey, value: expiryStr);
    }

    await prefs.remove(_accessTokenKey);
    await prefs.remove(_refreshTokenKey);
    await prefs.remove(_tokenExpiryKey);
    await prefs.setBool(_migrationDoneKey, true);
  }

  Future<void> _storeTokens({
    required String accessToken,
    required String refreshToken,
    DateTime? expiry,
  }) async {
    await _secureStorage.write(key: _accessTokenKey, value: accessToken);
    await _secureStorage.write(key: _refreshTokenKey, value: refreshToken);
    if (expiry != null) {
      await _secureStorage.write(
        key: _tokenExpiryKey,
        value: expiry.toIso8601String(),
      );
    } else {
      await _secureStorage.delete(key: _tokenExpiryKey);
    }
  }

  /// Save both access and refresh tokens.
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    DateTime? expiry,
  }) =>
      _serialized(() async {
        await _migrateFromSharedPreferences();
        await _storeTokens(
          accessToken: accessToken,
          refreshToken: refreshToken,
          expiry: expiry,
        );
      });

  /// Commit a rotation only if logout/new login has not changed storage.
  Future<bool> replaceTokensIfRefreshMatches({
    required String expectedRefresh,
    required String accessToken,
    required String refreshToken,
    DateTime? expiry,
  }) =>
      _serialized(() async {
        await _migrateFromSharedPreferences();
        if (await _secureStorage.read(key: _refreshTokenKey) !=
            expectedRefresh) {
          return false;
        }
        await _storeTokens(
          accessToken: accessToken,
          refreshToken: refreshToken,
          expiry: expiry,
        );
        return true;
      });

  /// Get access token.
  Future<String?> getAccessToken() => _serialized(() async {
        await _migrateFromSharedPreferences();
        return _secureStorage.read(key: _accessTokenKey);
      });

  /// Get refresh token.
  Future<String?> getRefreshToken() => _serialized(() async {
        await _migrateFromSharedPreferences();
        return _secureStorage.read(key: _refreshTokenKey);
      });

  /// Get token expiry.
  Future<DateTime?> getTokenExpiry() => _serialized(() async {
        await _migrateFromSharedPreferences();
        final expiryStr = await _secureStorage.read(key: _tokenExpiryKey);
        return expiryStr == null ? null : DateTime.tryParse(expiryStr);
      });

  /// Check if token is expired
  Future<bool> isTokenExpired() async {
    final expiry = await getTokenExpiry();
    if (expiry == null) return true;
    return DateTime.now().isAfter(expiry.subtract(const Duration(minutes: 5)));
  }

  /// Check if user is authenticated (has tokens)
  Future<bool> isAuthenticated() async {
    final accessToken = await getAccessToken();
    return accessToken != null && accessToken.isNotEmpty;
  }

  Future<void> _clearStoredTokens() async {
    await _secureStorage.delete(key: _accessTokenKey);
    await _secureStorage.delete(key: _refreshTokenKey);
    await _secureStorage.delete(key: _tokenExpiryKey);
  }

  /// Clear all tokens (logout).
  Future<void> clearTokens() {
    beginAuthAttempt();
    return _serialized(() async {
      await _migrateFromSharedPreferences();
      await _clearStoredTokens();
    });
  }

  /// Do not clear a new login after a failed old refresh.
  Future<bool> clearTokensIfRefreshMatches(String expectedRefresh) =>
      _serialized(() async {
        await _migrateFromSharedPreferences();
        if (await _secureStorage.read(key: _refreshTokenKey) !=
            expectedRefresh) {
          return false;
        }
        await _clearStoredTokens();
        return true;
      });

  /// Update only access token (after refresh).
  Future<void> updateAccessToken(String accessToken, {DateTime? expiry}) =>
      _serialized(() async {
        await _migrateFromSharedPreferences();
        await _secureStorage.write(key: _accessTokenKey, value: accessToken);
        if (expiry != null) {
          await _secureStorage.write(
            key: _tokenExpiryKey,
            value: expiry.toIso8601String(),
          );
        }
      });
}
