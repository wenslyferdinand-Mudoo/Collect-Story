import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum NetworkStatus { online, offline, unknown }

class ConnectivityService {
  ConnectivityService({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity() {
    _init();
  }

  final Connectivity _connectivity;
  final _controller = StreamController<NetworkStatus>.broadcast();
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  NetworkStatus _current = NetworkStatus.unknown;
  int _epoch = 0;
  bool _disposed = false;

  // A subscriber receives the current observation before future changes,
  // including when the initial platform check completed before subscription.
  Stream<NetworkStatus> get statusStream => Stream.multi((sink) {
        if (_disposed) {
          sink.close();
          return;
        }
        final subscription = _controller.stream
            .listen(sink.add, onDone: sink.close, onError: sink.addError);
        sink.onCancel = subscription.cancel;
        sink.add(_current);
      });
  NetworkStatus get currentStatus => _current;
  bool get isOnline => _current == NetworkStatus.online;

  void _publish(NetworkStatus status) {
    if (_disposed || _current == status) return;
    _current = status;
    _controller.add(status);
  }

  void _init() {
    _subscription = _connectivity.onConnectivityChanged.listen((results) {
      _epoch++;
      _publish(_fromResults(results));
    }, onError: (Object _) {
      _epoch++;
      _publish(NetworkStatus.unknown);
    },);
    unawaited(checkConnectivity());
  }

  Future<NetworkStatus> checkConnectivity() async {
    if (_disposed) return _current;
    final epoch = ++_epoch;
    try {
      final results = await _connectivity.checkConnectivity();
      if (!_disposed && epoch == _epoch) _publish(_fromResults(results));
    } catch (_) {
      if (!_disposed && epoch == _epoch) _publish(NetworkStatus.unknown);
    }
    return _current;
  }

  NetworkStatus _fromResults(List<ConnectivityResult> results) {
    if (results.isEmpty) return NetworkStatus.unknown;
    if (results.every((result) => result == ConnectivityResult.none)) {
      return NetworkStatus.offline;
    }
    return NetworkStatus.online;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _epoch++;
    final subscription = _subscription;
    if (subscription != null) unawaited(subscription.cancel());
    _subscription = null;
    unawaited(_controller.close());
  }
}

final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  final service = ConnectivityService();
  ref.onDispose(service.dispose);
  return service;
});

final networkStatusProvider = StreamProvider<NetworkStatus>((ref) {
  final service = ref.watch(connectivityServiceProvider);
  return service.statusStream;
});

final isOnlineProvider = Provider<bool>((ref) {
  final status = ref.watch(networkStatusProvider);
  return status.when(
    // Unknown is not proof of a missing connection. Only a platform-confirmed
    // offline state shows the offline banner.
    data: (s) => s != NetworkStatus.offline,
    loading: () => true,
    error: (_, __) => true,
  );
});
