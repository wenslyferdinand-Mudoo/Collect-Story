import 'dart:async';

import 'package:collect_story/core/services/connectivity_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Connectivity extends Fake implements Connectivity {
  _Connectivity() {
    changes = StreamController<List<ConnectivityResult>>.broadcast(
      onCancel: () => cancellations++,
    );
  }
  late final StreamController<List<ConnectivityResult>> changes;
  final checks = <Completer<List<ConnectivityResult>>>[];
  int cancellations = 0;

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => changes.stream;
  @override
  Future<List<ConnectivityResult>> checkConnectivity() {
    final pending = Completer<List<ConnectivityResult>>();
    checks.add(pending);
    return pending.future;
  }
}

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  test('initial offline check is published and available to a late subscriber',
      () async {
    final source = _Connectivity();
    final service = ConnectivityService(connectivity: source);
    addTearDown(() async {
      service.dispose();
      await source.changes.close();
    });
    final statuses = <NetworkStatus>[];
    final sub = service.statusStream.listen(statuses.add);
    addTearDown(sub.cancel);
    source.checks.single.complete([ConnectivityResult.none]);
    await _flush();
    expect(service.currentStatus, NetworkStatus.offline);
    expect(statuses.last, NetworkStatus.offline);
    expect(await service.statusStream.first, NetworkStatus.offline);
  });

  test('an old initial check cannot replace a newer live event', () async {
    final source = _Connectivity();
    final service = ConnectivityService(connectivity: source);
    addTearDown(() async {
      service.dispose();
      await source.changes.close();
    });
    source.changes.add([ConnectivityResult.wifi]);
    await _flush();
    source.checks.single.complete([ConnectivityResult.none]);
    await _flush();
    expect(service.currentStatus, NetworkStatus.online);
  });

  test('only a confirmed offline observation enables the application banner',
      () async {
    final source = _Connectivity();
    final service = ConnectivityService(connectivity: source);
    final container = ProviderContainer(overrides: [
      connectivityServiceProvider.overrideWithValue(service),
    ],);
    addTearDown(() async {
      container.dispose();
      service.dispose();
      await source.changes.close();
    });
    final listener = container.listen(isOnlineProvider, (_, __) {});
    addTearDown(listener.close);
    await _flush();
    expect(container.read(isOnlineProvider), isTrue);
    source.checks.single.complete([ConnectivityResult.none]);
    await _flush();
    expect(container.read(isOnlineProvider), isFalse);
    source.changes.add([]);
    await _flush();
    expect(container.read(isOnlineProvider), isTrue);
    source.changes.add([ConnectivityResult.wifi]);
    await _flush();
    expect(container.read(isOnlineProvider), isTrue);
  });

  test('dispose cancels plugin subscription and ignores pending check',
      () async {
    final source = _Connectivity();
    final service = ConnectivityService(connectivity: source);
    final statuses = <NetworkStatus>[];
    final sub = service.statusStream.listen(statuses.add);
    await _flush();
    service.dispose();
    source.checks.single.complete([ConnectivityResult.none]);
    source.changes.add([ConnectivityResult.wifi]);
    await _flush();
    expect(source.cancellations, 1);
    expect(service.currentStatus, NetworkStatus.unknown);
    expect(statuses, [NetworkStatus.unknown]);
    await sub.cancel();
    await source.changes.close();
  });
}
