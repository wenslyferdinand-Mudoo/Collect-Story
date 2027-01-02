import 'dart:async';

import 'package:collect_story/core/services/crash_report_service.dart';
import 'package:collect_story/features/profile/presentation/screens/sub/privacy_settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Transport implements CrashReportTransport {
  bool enabled = false;
  bool stuckEnabled = false;
  bool enabledPlatform = true;
  bool pending = true;
  int disables = 0;
  int deletes = 0;
  int records = 0;
  int sends = 0;
  Completer<bool>? check;
  @override
  bool get available => enabledPlatform;
  @override
  bool get automaticEnabled => enabled;
  @override
  Future<void> disableAutomatic() async {
    disables++;
    if (!stuckEnabled) enabled = false;
  }

  @override
  Future<void> deletePending() async {
    deletes++;
    pending = false;
  }

  @override
  Future<bool> hasPending() async =>
      check == null ? pending : await check!.future;
  @override
  Future<void> sendPending() async {
    sends++;
    pending = false;
  }

  @override
  Future<void> record(String category, StackTrace? stack) async {
    records++;
    pending = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('crash reporting is not opted in for a fresh install', () async {
    SharedPreferences.setMockInitialValues({});
    final notifier = PrivacyNotifier();
    addTearDown(notifier.dispose);
    await Future<void>.delayed(Duration.zero);
    expect(notifier.state.crashReports, isFalse);
  });

  test('new local privacy preferences default off without inferring consent',
      () async {
    SharedPreferences.setMockInitialValues({});
    final notifier = PrivacyNotifier();
    addTearDown(notifier.dispose);
    await notifier.ready;
    expect(notifier.state.analytics, isFalse);
    expect(notifier.state.personalization, isFalse);
  });

  test('explicit historical local preferences are preserved', () async {
    SharedPreferences.setMockInitialValues({
      'privacy_analytics_enabled': true,
      'privacy_personalization_enabled': true,
      'privacy_private_profile': true,
    });
    final notifier = PrivacyNotifier();
    addTearDown(notifier.dispose);
    await notifier.ready;
    expect(notifier.state.analytics, isTrue);
    expect(notifier.state.personalization, isTrue);
    expect(notifier.state.privateProfile, isTrue);
    expect(notifier.state.crashReports, isFalse);
  });

  test('legacy preference true is not an explicit new consent', () async {
    SharedPreferences.setMockInitialValues(
      {'privacy_crash_reports_enabled': true},
    );
    final notifier = PrivacyNotifier();
    addTearDown(notifier.dispose);
    await Future<void>.delayed(Duration.zero);
    expect(notifier.state.crashReports, isFalse);
  });

  test(
      'manual permission keeps automatic collection disabled and does not send on opt in',
      () async {
    SharedPreferences.setMockInitialValues(
      {'privacy_crash_reports_enabled': true},
    );
    final transport = _Transport();
    final service = CrashReportService(transport);
    await service.initialize();
    expect(service.consented, isFalse);
    expect(transport.disables, 1);
    expect(transport.deletes, 1);
    await service.record('Framework failure', StackTrace.current);
    expect(transport.records, 0);
    expect(await service.sendManually(), CrashSendResult.notAllowed);
    expect(await service.setConsent(true), isTrue);
    expect(transport.enabled, isFalse);
    expect(transport.sends, 0);
    expect(
      (await SharedPreferences.getInstance()).getBool(crashReportConsentKey),
      isTrue,
    );
    await service.record('Framework failure', StackTrace.current);
    expect(transport.records, 1);
    expect(await service.sendManually(), CrashSendResult.requested);
    expect(transport.sends, 1);
    expect(await service.sendManually(), CrashSendResult.noReports);
  });

  test('revoke while checking reports prevents the pending transmission',
      () async {
    SharedPreferences.setMockInitialValues({crashReportConsentKey: true});
    final transport = _Transport();
    final service = CrashReportService(transport);
    await service.initialize();
    transport.check = Completer<bool>();
    final pending = service.sendManually();
    expect(await service.setConsent(false), isTrue);
    transport.check!.complete(true);
    expect(await pending, CrashSendResult.notAllowed);
    expect(transport.sends, 0);
    expect(service.consented, isFalse);
    expect(
      (await SharedPreferences.getInstance()).getBool(crashReportConsentKey),
      isFalse,
    );
  });

  test(
      'SDK requiring restart or unavailable blocks manual consent and transmission',
      () async {
    SharedPreferences.setMockInitialValues({crashReportConsentKey: true});
    final transport = _Transport()
      ..enabled = true
      ..stuckEnabled = true;
    final service = CrashReportService(transport);
    await service.initialize();
    expect(service.ready, isFalse);
    expect(service.consented, isFalse);
    expect(await service.setConsent(true), isFalse);
    expect(await service.sendManually(), CrashSendResult.notAllowed);
    expect(transport.sends, 0);
    expect(await service.setConsent(false), isTrue);
    expect(
      (await SharedPreferences.getInstance()).getBool(crashReportConsentKey),
      isFalse,
    );
  });
}
