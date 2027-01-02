import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:collect_story/core/network/dio_client.dart';
import 'package:collect_story/core/services/token_manager.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeTokens extends TokenManager {
  String? access = 'old-access';
  String? refresh = 'old-refresh';
  int saves = 0;
  int clears = 0;

  @override
  Future<String?> getAccessToken() async => access;

  @override
  Future<String?> getRefreshToken() async => refresh;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    DateTime? expiry,
  }) async {
    saves++;
    access = accessToken;
    refresh = refreshToken;
  }

  @override
  Future<bool> replaceTokensIfRefreshMatches({
    required String expectedRefresh,
    required String accessToken,
    required String refreshToken,
    DateTime? expiry,
  }) async {
    if (refresh != expectedRefresh) return false;
    await saveTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiry: expiry,
    );
    return true;
  }

  @override
  Future<bool> clearTokensIfRefreshMatches(String expectedRefresh) async {
    if (refresh != expectedRefresh) return false;
    await clearTokens();
    return true;
  }

  @override
  Future<void> clearTokens() async {
    clears++;
    access = null;
    refresh = null;
  }
}

class SessionAdapter implements HttpClientAdapter {
  int refreshes = 0;
  bool refreshAuthorizationSent = false;
  int protectedCalls = 0;
  int refreshCode = 200;
  bool rejectRetry = false;
  bool incomplete = false;
  bool offline = false;
  Completer<void>? refreshBarrier;
  final refreshStarted = Completer<void>();
  final threeProtectedStarted = Completer<void>();
  final firstProtectedStarted = Completer<void>();
  Completer<void>? protectedBarrier;
  Object? lastAuthorization;
  bool? lastFollowRedirects;

  static ResponseBody result(int status, Map<String, dynamic> body) {
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastFollowRedirects = options.followRedirects;
    if (options.path == '/api/v1/auth/refresh') {
      refreshes++;
      if (!refreshStarted.isCompleted) refreshStarted.complete();
      refreshAuthorizationSent = options.headers.containsKey('Authorization');
      await refreshBarrier?.future;
      if (offline) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      }
      if (refreshCode != 200) return result(refreshCode, {'detail': 'expired'});
      return result(200, {
        'access_token': 'new-access',
        if (!incomplete) 'refresh_token': 'new-refresh',
        'expires_in': 1800,
      });
    }
    protectedCalls++;
    lastAuthorization = options.headers['Authorization'];
    if (!firstProtectedStarted.isCompleted) firstProtectedStarted.complete();
    await protectedBarrier?.future;
    if (protectedCalls == 3 && !threeProtectedStarted.isCompleted) {
      threeProtectedStarted.complete();
    }
    if (!rejectRetry &&
        options.headers['Authorization'] == 'Bearer new-access') {
      return result(200, {'ok': true});
    }
    return result(401, {'detail': 'expired'});
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('network diagnostics do not expose private path or payload marker',
      () async {
    final output = <String>[];
    await runZoned(
      () async {
        final adapter = SessionAdapter()..rejectRetry = true;
        final dio = DioClient(tokenManager: FakeTokens()).dio
          ..httpClientAdapter = adapter;
        await expectLater(
            dio.post('/private/SYNTHETIC_PRIVATE_ID',
                data: {'secret': 'SYNTHETIC_BODY'},),
            throwsA(isA<DioException>()),);
      },
      zoneSpecification: ZoneSpecification(
        print: (self, parent, zone, line) {
          output.add(line);
        },
      ),
    );
    expect(output.join(' '), isNot(contains('SYNTHETIC_PRIVATE_ID')));
    expect(output.join(' '), isNot(contains('SYNTHETIC_BODY')));
    expect(output.join(' '), isNot(contains('old-access')));
    expect(output.join(' '), contains('401'));
  });

  test('owner-bound collection request fails closed when Firebase unavailable',
      () async {
    final adapter = SessionAdapter();
    final dio = DioClient(tokenManager: FakeTokens()).dio
      ..httpClientAdapter = adapter;
    final service =
        BackendApiService(dio: dio, expectedFirebaseUid: 'account-a');
    await expectLater(
      service.getUserCollections(),
      throwsA(isA<DioException>()),
    );
    expect(adapter.protectedCalls, 0);
    expect(adapter.refreshes, 0);
  });

  test('owner-bound deletion refuses to send without current Firebase identity',
      () async {
    final adapter = SessionAdapter();
    final dio = DioClient(tokenManager: FakeTokens()).dio
      ..httpClientAdapter = adapter;
    final api = BackendApiService(dio: dio);
    await expectLater(
      api.deleteMyAccount(expectedFirebaseUid: 'qa-a'),
      throwsA(isA<DioException>()),
    );
    expect(adapter.protectedCalls, 0);
    expect(adapter.refreshes, 0);
  });

  test('late owner-bound logout never sends a newer access token', () async {
    final tokens = FakeTokens()..access = 'new-access';
    final adapter = SessionAdapter();
    final dio = DioClient(tokenManager: tokens).dio
      ..httpClientAdapter = adapter;
    final api = BackendApiService(dio: dio);
    await expectLater(
      api.logout('old-refresh', expectedAccessToken: 'old-access'),
      throwsA(isA<DioException>()),
    );
    expect(adapter.protectedCalls, 0);
    expect(adapter.refreshes, 0);
  });
  test('401 logout is never replayed under rotated credentials', () async {
    final adapter = SessionAdapter();
    final dio = DioClient(tokenManager: FakeTokens()).dio
      ..httpClientAdapter = adapter;
    final api = BackendApiService(dio: dio);
    await expectLater(
      api.logout('old-refresh', expectedAccessToken: 'old-access'),
      throwsA(isA<DioException>()),
    );
    expect(adapter.protectedCalls, 1);
    expect(adapter.refreshes, 0);
  });

  test('parallel 401s share exactly one refresh and retry', () async {
    final tokens = FakeTokens();
    final adapter = SessionAdapter()..refreshBarrier = Completer<void>();
    final dio = DioClient(tokenManager: tokens).dio
      ..httpClientAdapter = adapter;
    final requests = [
      dio.get('/api/v1/auth/me'),
      dio.get('/api/v1/auth/me'),
      dio.get('/api/v1/auth/me'),
    ];
    await adapter.threeProtectedStarted.future.timeout(
      const Duration(seconds: 3),
    );
    await adapter.refreshStarted.future.timeout(const Duration(seconds: 3));
    adapter.refreshBarrier!.complete();
    final results =
        await Future.wait(requests).timeout(const Duration(seconds: 3));
    expect(results.map((r) => r.statusCode), everyElement(200));
    expect(adapter.refreshes, 1);
    expect(tokens.saves, 1);
    expect(adapter.refreshAuthorizationSent, false);
  });

  test('rejected refresh ends once and clears only the old session', () async {
    final tokens = FakeTokens();
    final adapter = SessionAdapter()..refreshCode = 401;
    final dio = DioClient(tokenManager: tokens).dio
      ..httpClientAdapter = adapter;
    await expectLater(
      dio.get('/api/v1/auth/me').timeout(const Duration(seconds: 3)),
      throwsA(isA<DioException>()),
    );
    expect(adapter.refreshes, 1);
    expect(tokens.clears, 1);
  });

  test('a retry that returns 401 never triggers a second refresh', () async {
    final tokens = FakeTokens();
    final adapter = SessionAdapter()..rejectRetry = true;
    final dio = DioClient(tokenManager: tokens).dio
      ..httpClientAdapter = adapter;
    await expectLater(
      dio.get('/api/v1/auth/me').timeout(const Duration(seconds: 3)),
      throwsA(isA<DioException>()),
    );
    expect(adapter.refreshes, 1);
    expect(adapter.protectedCalls, 2);
  });

  test('offline and server unavailable preserve credentials', () async {
    for (final adapter in [
      SessionAdapter()..offline = true,
      SessionAdapter()..refreshCode = 503,
    ]) {
      final tokens = FakeTokens();
      final dio = DioClient(tokenManager: tokens).dio
        ..httpClientAdapter = adapter;
      await expectLater(
        dio.get('/api/v1/auth/me').timeout(const Duration(seconds: 3)),
        throwsA(isA<DioException>()),
      );
      expect(adapter.refreshes, 1);
      expect(tokens.clears, 0);
      expect(tokens.refresh, 'old-refresh');
    }
  });

  test('an incomplete refresh response must not be saved or retried', () async {
    final tokens = FakeTokens();
    final adapter = SessionAdapter()..incomplete = true;
    final dio = DioClient(tokenManager: tokens).dio
      ..httpClientAdapter = adapter;
    await expectLater(
      dio.get('/api/v1/auth/me').timeout(const Duration(seconds: 3)),
      throwsA(isA<DioException>()),
    );
    expect(adapter.refreshes, 1);
    expect(tokens.saves, 0);
    expect(adapter.protectedCalls, 1);
  });

  test(
    'logout during an in-flight refresh cannot resurrect credentials',
    () async {
      final tokens = FakeTokens();
      final adapter = SessionAdapter()..refreshBarrier = Completer<void>();
      final dio = DioClient(tokenManager: tokens).dio
        ..httpClientAdapter = adapter;
      final result =
          dio.get('/api/v1/auth/me').timeout(const Duration(seconds: 3));
      final expectedFailure = expectLater(
        result,
        throwsA(isA<DioException>()),
      );
      await adapter.refreshStarted.future.timeout(const Duration(seconds: 3));
      await tokens.clearTokens();
      adapter.refreshBarrier!.complete();
      await expectedFailure;
      expect(adapter.refreshes, 1);
      expect(tokens.saves, 0);
      expect(tokens.access, isNull);
    },
  );

  test(
    'backend client never sends credentials to a different origin',
    () async {
      final adapter = SessionAdapter();
      final dio = DioClient(tokenManager: FakeTokens()).dio
        ..httpClientAdapter = adapter;
      await expectLater(
        dio.get('https://example.invalid/private'),
        throwsA(isA<DioException>()),
      );
      expect(adapter.protectedCalls, 0);
      expect(adapter.refreshes, 0);
    },
  );

  test('auth exchange 401 and Firebase-only routes never rotate backend JWT',
      () async {
    final tokens = FakeTokens();
    final adapter = SessionAdapter();
    final dio = DioClient(tokenManager: tokens).dio
      ..httpClientAdapter = adapter;
    await expectLater(
      dio.post('/api/v1/auth/firebase', data: {'firebase_token': 'fake'}),
      throwsA(isA<DioException>()),
    );
    expect(adapter.lastAuthorization, isNull);
    await expectLater(
      dio.get('/api/v1/collections/items'),
      throwsA(isA<DioException>()),
    );
    expect(adapter.refreshes, 0);
    expect(tokens.clears, 0);
  });

  test('a response from an old login cannot replay under a new account',
      () async {
    final tokens = FakeTokens();
    final adapter = SessionAdapter()..protectedBarrier = Completer<void>();
    final dio = DioClient(tokenManager: tokens).dio
      ..httpClientAdapter = adapter;
    final response =
        dio.get('/api/v1/auth/me').timeout(const Duration(seconds: 3));
    final failed = expectLater(
      response,
      throwsA(isA<DioException>()),
    );
    await adapter.firstProtectedStarted.future
        .timeout(const Duration(seconds: 3));
    await tokens.saveTokens(
      accessToken: 'other-account',
      refreshToken: 'other-refresh',
    );
    adapter.protectedBarrier!.complete();
    await failed;
    expect(adapter.refreshes, 0);
    expect(adapter.protectedCalls, 1);
    expect(tokens.access, 'other-account');
  });
  test('mutating Dio baseURL cannot change the credential destination',
      () async {
    final adapter = SessionAdapter();
    final dio = DioClient(tokenManager: FakeTokens()).dio
      ..httpClientAdapter = adapter;
    dio.options.baseUrl = 'https://synthetic.invalid';
    await expectLater(dio.get('/api/v1/auth/me'), throwsA(isA<DioException>()));
    expect(adapter.protectedCalls, 0);
    expect(adapter.refreshes, 0);
  });

  test(
      'credential-bearing requests do not follow redirects even if caller requests it',
      () async {
    final adapter = SessionAdapter();
    final dio = DioClient(tokenManager: FakeTokens()).dio
      ..httpClientAdapter = adapter;
    await dio.get('/api/v1/auth/me', options: Options(followRedirects: true));
    expect(adapter.lastFollowRedirects, false);
  });
  test('missing release origin blocks auth exchange before any transport',
      () async {
    final adapter = SessionAdapter();
    final dio = DioClient.forConfigurationTest(
            configured: '', debugMode: false, tokenManager: FakeTokens(),)
        .dio
      ..httpClientAdapter = adapter;
    await expectLater(
      dio.post('/api/v1/auth/firebase',
          data: {'firebase_token': 'synthetic-token'},),
      throwsA(isA<DioException>()),
    );
    expect(adapter.protectedCalls, 0);
    expect(adapter.refreshes, 0);
  });
}
