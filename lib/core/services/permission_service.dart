import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

class PermissionService {
  PermissionService._();

  static Future<void> requestStartupPermissions() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      await _requestNotificationPermission();
    } catch (_) {
      if (kDebugMode) print('Startup permission request failed');
    }
  }

  static Future<bool> requestNotificationPermission() async {
    return _requestNotificationPermission();
  }

  static Future<bool> _requestNotificationPermission() async {
    if (Platform.isAndroid) {
      final status = await Permission.notification.request();
      return status.isGranted;
    }
    return true;
  }

  static Future<bool> checkNotificationPermission() async {
    return (await Permission.notification.status).isGranted;
  }

  static Future<void> openAppSettings() async {
    await openAppSettings();
  }

}
