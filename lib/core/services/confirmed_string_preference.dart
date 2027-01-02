import 'package:shared_preferences/shared_preferences.dart';

/// Serialize writes from one local preference owner and publish new state only
/// after the platform confirms persistence. The legacy plugin caches setString
/// before its platform call finishes, so reload the cache after failure.
class ConfirmedStringPreference {
  Future<void> _tail = Future<void>.value();

  Future<bool> write({
    required Future<void> ready,
    required String key,
    required String value,
    required bool Function() active,
    required void Function() onSaved,
  }) {
    final operation = _tail.then((_) async {
      await ready;
      if (!active()) return false;
      SharedPreferences? prefs;
      try {
        prefs = await SharedPreferences.getInstance();
        if (!active()) return false;
        if (!await prefs.setString(key, value)) {
          await prefs.reload();
          return false;
        }
        if (!active()) return false;
        onSaved();
        return true;
      } catch (_) {
        try {
          await prefs?.reload();
        } catch (_) {
          // Storage still unavailable: keep last confirmed UI state.
        }
        return false;
      }
    });
    _tail = operation.then<void>((_) {});
    return operation;
  }
}
