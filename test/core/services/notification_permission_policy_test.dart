import 'dart:io';

import 'package:collect_story/core/services/permission_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('unimplemented delivery cannot claim notification permission', () async {
    expect(await PermissionService.requestNotificationPermission(), false);
  });

  test('no automatic notification prompt or unused Android permission', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final startup = File('lib/main.dart').readAsStringSync();
    expect(manifest, isNot(contains('android.permission.POST_NOTIFICATIONS')));
    expect(startup,
        isNot(contains('PermissionService.requestStartupPermissions')),);
  });
  test(
      'startup and disabled delivery do not call the OS; settings delegates once',
      () async {
    const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
    final calls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await PermissionService.requestStartupPermissions();
    expect(await PermissionService.requestNotificationPermission(), false);
    expect(await PermissionService.checkNotificationPermission(), false);
    expect(calls, isEmpty);
    await PermissionService.openAppSettings();
    expect(calls, ['openAppSettings']);
  });
}
