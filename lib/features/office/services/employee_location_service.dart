import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Tracks the employee's GPS position and upserts it into
/// [employee_current_location] every [_interval] seconds.
///
/// Usage:
///   final svc = EmployeeLocationService(employeeId: 1, businessId: 2);
///   await svc.start();   // call when shift/task begins
///   svc.stop();          // call when shift/task ends
class EmployeeLocationService {
  final int employeeId;
  final int businessId;

  static const Duration _interval = Duration(seconds: 120);

  StreamSubscription<Position>? _positionSub;
  Timer? _stopTimer;
  bool _running = false;
  int _updateCount = 0;

  EmployeeLocationService({
    required this.employeeId,
    required this.businessId,
  });

  bool get isRunning => _running;

  /// Request permission and start sending location updates.
  Future<bool> start({Duration? maxDuration}) async {
    if (_running) return true;

    final ok = await _requestPermission();
    if (!ok) return false;

    _running = true;

    // Listen to position stream (high accuracy, 30s interval)
    _positionSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 25, // meters before next update
      ),
    ).listen(
      (pos) => _upsert(pos),
      onError: (e) => debugPrint('GPS error: $e'),
      cancelOnError: false,
    );

    // Also force an immediate upload every _interval (in case no movement)
    _schedulePeriodicUpload();

    // Auto-stop after maxDuration if provided
    if (maxDuration != null) {
      _stopTimer = Timer(maxDuration, stop);
    }

    return true;
  }

  void _schedulePeriodicUpload() {
    Timer.periodic(_interval, (t) async {
      if (!_running) {
        t.cancel();
        return;
      }
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings:
              const LocationSettings(accuracy: LocationAccuracy.high),
        );
        await _upsert(pos);
      } catch (_) {}
    });
  }

  /// Stop tracking and mark employee as not tracking in DB.
  Future<void> stop() async {
    _running = false;
    _positionSub?.cancel();
    _positionSub = null;
    _stopTimer?.cancel();
    _stopTimer = null;

    try {
      await Supabase.instance.client
          .from('employee_current_location')
          .update({'is_tracking': false, 'updated_at': DateTime.now().toIso8601String()})
          .eq('employee_id', employeeId);
    } catch (e) {
      debugPrint('GPS stop error: $e');
    }
  }

  Future<void> _upsert(Position pos) async {
    try {
      await Supabase.instance.client
          .from('employee_current_location')
          .upsert({
        'employee_id': employeeId,
        'business_id': businessId,
        'lat': pos.latitude,
        'lon': pos.longitude,
        'accuracy': pos.accuracy,
        'heading': pos.heading,
        'speed': pos.speed,
        'is_tracking': true,
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'employee_id');

      // Write to history every 5th update to reduce DB writes
      _updateCount++;
      if (_updateCount % 5 == 0) {
        await Supabase.instance.client
            .from('employee_location_history')
            .insert({
          'employee_id': employeeId,
          'business_id': businessId,
          'lat': pos.latitude,
          'lon': pos.longitude,
          'accuracy': pos.accuracy,
          'heading': pos.heading,
          'speed': pos.speed,
        });
      }
    } catch (e) {
      // Silently ignore RLS/auth errors (happens during logout)
      final msg = e.toString();
      if (!msg.contains('row-level security') && !msg.contains('JWT')) {
        debugPrint('GPS upsert error: $e');
      }
    }
  }

  static Future<bool> _requestPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied) return false;
    }
    if (perm == LocationPermission.deniedForever) return false;
    return true;
  }
}
