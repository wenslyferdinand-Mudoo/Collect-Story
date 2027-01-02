import 'package:collect_story/core/services/token_manager.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  test('legacy migration is serialized across two managers', () async {
    SharedPreferences.setMockInitialValues({
      'access_token': 'legacy-access',
      'refresh_token': 'legacy-refresh',
    });
    final first = TokenManager();
    final second = TokenManager();
    expect(
      await Future.wait([first.getAccessToken(), second.getRefreshToken()]),
      ['legacy-access', 'legacy-refresh'],
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('access_token'), false);
    expect(prefs.containsKey('refresh_token'), false);
    expect(prefs.getBool('token_storage_migration_done'), true);
  });

  test('clear and a late refresh from another manager are atomic', () async {
    final first = TokenManager();
    final second = TokenManager();
    await first.saveTokens(accessToken: 'old', refreshToken: 'old-refresh');
    final clearing = first.clearTokens();
    final replacing = second.replaceTokensIfRefreshMatches(
      expectedRefresh: 'old-refresh',
      accessToken: 'late',
      refreshToken: 'late-refresh',
    );
    await clearing;
    expect(await replacing, false);
    expect(await second.getAccessToken(), isNull);
    expect(await second.getRefreshToken(), isNull);
  });

  test(
    'failed refresh cannot clear a newer account or overwrite expiry',
    () async {
      final first = TokenManager();
      final second = TokenManager();
      final expiry = DateTime.utc(2027, 1, 2);
      await first.saveTokens(accessToken: 'old', refreshToken: 'old-refresh');
      await second.saveTokens(
        accessToken: 'new',
        refreshToken: 'new-refresh',
        expiry: expiry,
      );
      expect(await first.clearTokensIfRefreshMatches('old-refresh'), false);
      expect(
        await first.replaceTokensIfRefreshMatches(
          expectedRefresh: 'old-refresh',
          accessToken: 'late',
          refreshToken: 'late-refresh',
        ),
        false,
      );
      expect(await first.getAccessToken(), 'new');
      expect(await first.getTokenExpiry(), expiry);
    },
  );
  test('auth attempt fences stale initial token commit across managers',
      () async {
    final a = TokenManager();
    final b = TokenManager();
    final old = a.beginAuthAttempt();
    final fresh = b.beginAuthAttempt();
    final expiry = DateTime.utc(2027, 1, 2);
    expect(
      await b.saveTokensForAuthAttempt(
        attempt: fresh,
        ownerStillCurrent: () => true,
        accessToken: 'new',
        refreshToken: 'new-refresh',
        expiry: expiry,
      ),
      isTrue,
    );
    expect(
      await a.saveTokensForAuthAttempt(
        attempt: old,
        ownerStillCurrent: () => true,
        accessToken: 'old',
        refreshToken: 'old-refresh',
        expiry: expiry,
      ),
      isFalse,
    );
    expect(await a.getRefreshToken(), 'new-refresh');
    expect(
      await a.clearTokensForAuthAttempt(
        attempt: old,
        ownerStillCurrent: () => true,
      ),
      isFalse,
    );
    expect(await a.getRefreshToken(), 'new-refresh');
  });
  test('clear invalidates a pending exchange and changed owner cannot save',
      () async {
    final a = TokenManager();
    final attempt = a.beginAuthAttempt();
    final expiry = DateTime.utc(2027, 1, 2);
    await a.clearTokens();
    expect(
      await a.saveTokensForAuthAttempt(
        attempt: attempt,
        ownerStillCurrent: () => true,
        accessToken: 'old',
        refreshToken: 'old-refresh',
        expiry: expiry,
      ),
      isFalse,
    );
    final active = a.beginAuthAttempt();
    expect(
      await a.saveTokensForAuthAttempt(
        attempt: active,
        ownerStillCurrent: () => false,
        accessToken: 'wrong',
        refreshToken: 'wrong-refresh',
        expiry: expiry,
      ),
      isFalse,
    );
    expect(await a.getRefreshToken(), isNull);
  });
}
