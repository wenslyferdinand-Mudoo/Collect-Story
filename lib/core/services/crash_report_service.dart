import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const crashReportConsentKey = 'privacy_crash_reports_manual_consent_v2';

enum CrashSendResult { requested, noReports, notAllowed, failed }

abstract interface class CrashReportTransport {
  bool get available;
  bool get automaticEnabled;
  Future<void> disableAutomatic();
  Future<void> deletePending();
  Future<bool> hasPending();
  Future<void> sendPending();
  Future<void> record(String category, StackTrace? stack);
}

class FirebaseCrashReportTransport implements CrashReportTransport {
  FirebaseCrashlytics get _sdk => FirebaseCrashlytics.instance;

  @override
  bool get available =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS) &&
      Firebase.apps.isNotEmpty;
  @override
  bool get automaticEnabled => _sdk.isCrashlyticsCollectionEnabled;
  @override
  Future<void> disableAutomatic() =>
      _sdk.setCrashlyticsCollectionEnabled(false);
  @override
  Future<void> deletePending() => _sdk.deleteUnsentReports();
  @override
  Future<bool> hasPending() => _sdk.checkForUnsentReports();
  @override
  Future<void> sendPending() => _sdk.sendUnsentReports();
  @override
  Future<void> record(String category, StackTrace? stack) => _sdk.recordError(
        StateError(category),
        stack,
        fatal: true,
        printDetails: false,
      );
}

/// Never enables automatic uploads. Reports are submitted only after an
/// explicit manual action and only if collection is confirmed disabled.
class CrashReportService {
  CrashReportService(this._transport);

  final CrashReportTransport _transport;
  Future<void>? _initializing;
  Future<void> _tail = Future.value();
  bool _ready = false;
  bool _consented = false;
  bool _sending = false;
  int _epoch = 0;

  bool get consented => _consented;
  bool get ready => _ready;

  Future<void> initialize() => _initializing ??= _initialize();

  Future<void> _initialize() async {
    try {
      if (!_transport.available) return;
      await _transport.disableAutomatic();
      // Firebase documents that disabling can require a restart. Never
      // submit manually or label reporting ready while automatic is enabled.
      if (_transport.automaticEnabled) return;
      final prefs = await SharedPreferences.getInstance();
      final preference = prefs.getBool(crashReportConsentKey) ?? false;
      if (!preference || _epoch != 0) {
        await _transport.deletePending();
      } else {
        _consented = true;
      }
      _ready = true;
    } catch (_) {
      _consented = false;
      _ready = false;
    }
  }

  Future<bool> setConsent(bool value) {
    final epoch = ++_epoch;
    if (!value) _consented = false;
    final operation = _tail.then((_) async {
      try {
        await initialize();
        if (epoch != _epoch || (value && !_ready)) return false;
        if (value && !_consented) {
          // Do not carry reports recorded before this permission into
          // the new opt-in; they remain unsent and are discarded.
          await _transport.deletePending();
        }
        if (epoch != _epoch) return false;
        final prefs = await SharedPreferences.getInstance();
        if (!await prefs.setBool(crashReportConsentKey, value)) return false;
        if (epoch != _epoch) return false;
        _consented = value;
        if (!value && _ready) await _transport.deletePending();
        return true;
      } catch (_) {
        if (epoch == _epoch) _consented = false;
        return false;
      }
    });
    _tail = operation.then((_) {});
    return operation;
  }

  Future<void> record(String category, StackTrace? stack) async {
    if (!_ready || !_consented) return;
    try {
      if (_transport.automaticEnabled) return;
      // Only generic event categories and stack traces, never raw
      // exception messages, user identifiers, tokens or personal notes.
      await _transport.record(category, stack);
    } catch (_) {
      // Diagnostics must never break the application.
    }
  }

  Future<CrashSendResult> sendManually() async {
    if (!_ready || !_consented || _sending) return CrashSendResult.notAllowed;
    final epoch = _epoch;
    _sending = true;
    try {
      if (_transport.automaticEnabled) return CrashSendResult.notAllowed;
      final pending = await _transport.hasPending();
      if (!_consented || epoch != _epoch || _transport.automaticEnabled) {
        return CrashSendResult.notAllowed;
      }
      if (!pending) return CrashSendResult.noReports;
      await _transport.sendPending();
      return CrashSendResult.requested;
    } catch (_) {
      return CrashSendResult.failed;
    } finally {
      _sending = false;
    }
  }
}

final crashReportService = CrashReportService(FirebaseCrashReportTransport());
