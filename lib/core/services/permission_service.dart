import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

class PermissionService {
  PermissionService._();

  static Future<void> requestStartupPermissions() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      await _requestNotificationPermission();
    } catch (e) {
      if (kDebugMode) print('PermissionService.requestStartupPermissions: $e');
    }
  }

  static Future<bool> requestCameraPermission() async {
    final status = await Permission.camera.request();
    return status.isGranted;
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

  static Future<bool> requestStoragePermission() async {
    if (Platform.isAndroid) {
      final sdkInt = await _getAndroidSdkVersion();
      if (sdkInt >= 33) {
        final photos = await Permission.photos.request();
        return photos.isGranted;
      } else {
        final storage = await Permission.storage.request();
        return storage.isGranted;
      }
    }
    return true;
  }

  static Future<bool> checkCameraPermission() async {
    return (await Permission.camera.status).isGranted;
  }

  static Future<bool> checkNotificationPermission() async {
    return (await Permission.notification.status).isGranted;
  }

  static Future<void> openAppSettings() async {
    await openAppSettings();
  }

  static Future<int> _getAndroidSdkVersion() async {
    try {
      if (Platform.isAndroid) {
        final result = await Process.run('getprop', ['ro.build.version.sdk']);
        return int.tryParse(result.stdout.toString().trim()) ?? 29;
      }
    } catch (_) {}
    return 29;
  }
}
