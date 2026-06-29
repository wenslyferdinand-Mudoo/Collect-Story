import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum NetworkStatus { online, offline, unknown }

class ConnectivityService {
  ConnectivityService() {
    _init();
  }

  final _connectivity = Connectivity();
  final _controller = StreamController<NetworkStatus>.broadcast();
  NetworkStatus _current = NetworkStatus.unknown;

  Stream<NetworkStatus> get statusStream => _controller.stream;
  NetworkStatus get currentStatus => _current;
  bool get isOnline => _current == NetworkStatus.online;

  void _init() {
    _connectivity.onConnectivityChanged.listen((results) {
      final status = _fromResults(results);
      _current = status;
      _controller.add(status);
    });
    checkConnectivity();
  }

  Future<NetworkStatus> checkConnectivity() async {
    try {
      final results = await _connectivity.checkConnectivity();
      _current = _fromResults(results);
      return _current;
    } catch (e) {
      if (kDebugMode) print('ConnectivityService.checkConnectivity: $e');
      _current = NetworkStatus.unknown;
      return _current;
    }
  }

  NetworkStatus _fromResults(List<ConnectivityResult> results) {
    if (results.isEmpty) return NetworkStatus.unknown;
    if (results.length == 1 && results.first == ConnectivityResult.none) {
      return NetworkStatus.offline;
    }
    return NetworkStatus.online;
  }

  void dispose() {
    _controller.close();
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
    data: (s) => s == NetworkStatus.online,
    loading: () => true,
    error: (_, __) => true,
  );
});
