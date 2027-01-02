import 'package:permission_handler/permission_handler.dart' as permissions;

/// Collect Story does not deliver notifications in this candidate. Local
/// notification preferences are not permission to request OS access.
class PermissionService {
  PermissionService._();

  /// Retained for compatibility. Startup must never open permission dialogs.
  static Future<void> requestStartupPermissions() async {}

  /// Until a real delivery flow and its consent are implemented, do not ask
  /// the OS for access or claim that notifications have been enabled.
  static Future<bool> requestNotificationPermission() async => false;

  static Future<bool> checkNotificationPermission() async => false;

  /// Only for a future, explicitly user-triggered settings action.
  static Future<void> openAppSettings() async {
    await permissions.openAppSettings();
  }
}
