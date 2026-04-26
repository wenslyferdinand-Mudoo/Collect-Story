import 'package:shared_preferences/shared_preferences.dart';

/// Token storage manager using SharedPreferences
/// Note: For production, use flutter_secure_storage instead
class TokenManager {
  static const String _accessTokenKey = 'access_token';
  static const String _refreshTokenKey = 'refresh_token';
  static const String _tokenExpiryKey = 'token_expiry';

  Future<SharedPreferences> get _prefs async =>
      SharedPreferences.getInstance();

  /// Save both access and refresh tokens
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    DateTime? expiry,
  }) async {
    final prefs = await _prefs;
    await prefs.setString(_accessTokenKey, accessToken);
    await prefs.setString(_refreshTokenKey, refreshToken);
    if (expiry != null) {
      await prefs.setString(_tokenExpiryKey, expiry.toIso8601String());
    }
  }

  /// Get access token
  Future<String?> getAccessToken() async {
    final prefs = await _prefs;
    return prefs.getString(_accessTokenKey);
  }

  /// Get refresh token
  Future<String?> getRefreshToken() async {
    final prefs = await _prefs;
    return prefs.getString(_refreshTokenKey);
  }

  /// Get token expiry
  Future<DateTime?> getTokenExpiry() async {
    final prefs = await _prefs;
    final expiryStr = prefs.getString(_tokenExpiryKey);
    if (expiryStr != null) {
      return DateTime.tryParse(expiryStr);
    }
    return null;
  }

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

  /// Clear all tokens (logout)
  Future<void> clearTokens() async {
    final prefs = await _prefs;
    await prefs.remove(_accessTokenKey);
    await prefs.remove(_refreshTokenKey);
    await prefs.remove(_tokenExpiryKey);
  }

  /// Update only access token (after refresh)
  Future<void> updateAccessToken(String accessToken, {DateTime? expiry}) async {
    final prefs = await _prefs;
    await prefs.setString(_accessTokenKey, accessToken);
    if (expiry != null) {
      await prefs.setString(_tokenExpiryKey, expiry.toIso8601String());
    }
  }
}
