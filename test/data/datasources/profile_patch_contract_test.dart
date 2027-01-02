import 'dart:typed_data';

import 'package:collect_story/data/datasources/remote/backend_api_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Adapter implements HttpClientAdapter {
  RequestOptions? request;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    return ResponseBody.fromString(
        '{"message":"Profile updated successfully"}', 200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('profile patch sends timezone as JSON body and display name as query',
      () async {
    final adapter = _Adapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://synthetic.invalid'))
      ..httpClientAdapter = adapter;
    final api = BackendApiService(dio: dio);
    await api.updateMyProfile(
        displayName: 'Synthetic',
        preferences: {'timezone': 'America/Port-au-Prince'},);
    expect(adapter.request?.method, 'PATCH');
    expect(adapter.request?.queryParameters, {'display_name': 'Synthetic'});
    expect(adapter.request?.data, {'timezone': 'America/Port-au-Prince'});
  });
}
