import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:collect_story/core/network/dio_client.dart';
import 'package:collect_story/core/services/token_manager.dart';
import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:collect_story/data/datasources/remote/firestore_user_service.dart';
import 'package:collect_story/data/repositories/gamification_repository_impl.dart';
import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';

class _Capture extends LogOutput {
  final lines = <String>[];
  @override
  void output(OutputEvent event) => lines.addAll(event.lines);
}

class _FailApi extends Fake implements BackendApiService {
  @override
  Future<Response<Map<String, dynamic>>> getGamificationStats() async =>
      throw StateError('SYNTHETIC_PRIVATE_ERROR_MARKER');
}

class _Tokens extends Fake implements TokenManager {
  @override
  Future<String?> getAccessToken() async => 'synthetic-access';
}

class _ErrorAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      ResponseBody.fromString(
        '{"detail":"SYNTHETIC_PRIVATE_SERVER_DETAIL"}',
        418,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();

  test('profile write diagnostics do not contain private UID or preference key',
      () async {
    final capture = _Capture();
    await Firebase.initializeApp();
    const channel =
        'dev.flutter.pigeon.cloud_firestore_platform_interface.FirebaseFirestoreHostApi.documentReferenceUpdate';
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var writes = 0;
    messenger.setMockMessageHandler(channel, (_) async {
      writes++;
      return const StandardMessageCodec().encodeMessage(<Object?>[null]);
    });
    addTearDown(() => messenger.setMockMessageHandler(channel, null));
    final fs = FirestoreUserService(
      firestore: FirebaseFirestore.instance,
      logger: Logger(printer: SimplePrinter(), output: capture),
    );
    await fs.updateUserDoc(
      'SYNTHETIC_PRIVATE_UID',
      {'displayName': 'SYNTHETIC_PRIVATE_FIELD'},
    );
    expect(writes, 1);
    final logs = capture.lines.join(' ');
    expect(logs, isNot(contains('SYNTHETIC_PRIVATE_UID')));
    expect(logs, isNot(contains('SYNTHETIC_PRIVATE_FIELD')));
  });

  test('gamification failure never logs raw SDK exception detail', () async {
    final capture = _Capture();
    final repo = GamificationRepositoryImpl(
      api: _FailApi(),
      logger: Logger(printer: SimplePrinter(), output: capture),
    );
    expect((await repo.getUserXp('synthetic-owner')).isLeft(), true);
    expect(
      capture.lines.join(' '),
      isNot(contains('SYNTHETIC_PRIVATE_ERROR_MARKER')),
    );
  });

  test(
      'unexpected HTTP responses do not reflect raw server message in mapped failure',
      () async {
    final dio = DioClient(tokenManager: _Tokens()).dio
      ..httpClientAdapter = _ErrorAdapter();
    try {
      await dio.get('/api/v1/auth/me');
      fail('Expected failure');
    } on DioException catch (error) {
      expect(
        error.error.toString(),
        isNot(contains('SYNTHETIC_PRIVATE_SERVER_DETAIL')),
      );
    }
  });
}
