import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum ConnectivityStatus { online, offline }

final connectivityServiceProvider =
    StateNotifierProvider<ConnectivityService, ConnectivityStatus>((ref) {
      return ConnectivityService();
    });

class ConnectivityService extends StateNotifier<ConnectivityStatus> {
  StreamSubscription<List<ConnectivityResult>>? _subscription;

  ConnectivityService() : super(ConnectivityStatus.online) {
    _init();
  }

  void _init() async {
    final connectivity = Connectivity();

    try {
      // Initial check
      final result = await connectivity.checkConnectivity();
      _updateStatus(result);

      // Listen for changes
      _subscription = connectivity.onConnectivityChanged.listen((
        List<ConnectivityResult> results,
      ) {
        _updateStatus(results);
      });
    } on MissingPluginException {
      // On Web/dev hot-restart or mis-registered plugins, avoid crashing.
      // Treat as online so the app remains usable.
      if (mounted) state = ConnectivityStatus.online;
    } on PlatformException {
      if (mounted) state = ConnectivityStatus.online;
    } catch (_) {
      if (mounted) state = ConnectivityStatus.online;
    }
  }

  void _updateStatus(List<ConnectivityResult> results) {
    if (!mounted) return;
    if (results.isEmpty ||
        (results.length == 1 && results.contains(ConnectivityResult.none))) {
      state = ConnectivityStatus.offline;
    } else {
      state = ConnectivityStatus.online;
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _subscription = null;
    super.dispose();
  }

  bool get isOnline => state == ConnectivityStatus.online;
  bool get isOffline => state == ConnectivityStatus.offline;
}
