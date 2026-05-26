import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../models/time_log_model.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/services/realtime_provider_mixin.dart';
import 'dart:async';

class TimeTrackingProvider with ChangeNotifier, RealtimeProviderMixin {
  TimeLog? _runningTimer;
  List<TimeLog> _timeLogs = [];
  List<TimeLog> _businessReportLogs = [];
  bool _isLoading = false;
  bool _isReportLoading = false;
  String? _error;
  String? _reportError;
  Timer? _updateTimer;

  TimeTrackingProvider() {
    attachRealtime();
  }

  // ── Realtime ──────────────────────────────────────────────────────────────

  @override
  bool wantsRealtimeEvent(String type) =>
      type == 'time_log_started' ||
      type == 'time_log_stopped' ||
      type == 'time_log_updated';

  @override
  void onRealtimeEvent(String type, Map<String, dynamic> data) {
    try {
      final log = TimeLog.fromJson(data);
      switch (type) {
        case 'time_log_started':
          _runningTimer = log;
          break;
        case 'time_log_stopped':
          if (_runningTimer?.id == log.id) {
            _runningTimer = null;
          }
          if (!_timeLogs.any((l) => l.id == log.id)) {
            _timeLogs.insert(0, log);
          }
          break;
        case 'time_log_updated':
          final idx = _timeLogs.indexWhere((l) => l.id == log.id);
          if (idx >= 0) _timeLogs[idx] = log;
          if (_runningTimer?.id == log.id) _runningTimer = log;
          break;
      }
      notifyListeners();
    } catch (e) {
      debugPrint('TimeTrackingProvider realtime parse error: $e');
    }
  }

  TimeLog? get runningTimer => _runningTimer;
  List<TimeLog> get timeLogs => _timeLogs;
  List<TimeLog> get businessReportLogs => _businessReportLogs;
  bool get isLoading => _isLoading;
  bool get isReportLoading => _isReportLoading;
  String? get error => _error;
  String? get reportError => _reportError;
  bool get hasRunningTimer => _runningTimer != null;

  Future<void> fetchBusinessReport(
    int businessId, {
    String? startDate,
    String? endDate,
  }) async {
    _isReportLoading = true;
    _reportError = null;
    notifyListeners();

    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/time-tracking/report')
          .replace(
            queryParameters: {
              'business_id': businessId.toString(),
              if (startDate != null) 'start_date': startDate,
              if (endDate != null) 'end_date': endDate,
            },
          );

      final response = await http.get(uri, headers: ApiConfig.headers);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          _businessReportLogs = (data['data'] as List)
              .map((log) => TimeLog.fromJson(log as Map<String, dynamic>))
              .toList();
        } else {
          _reportError = (data['error'] as String?) ?? 'Error desconocido';
        }
      } else {
        _reportError = 'HTTP ${response.statusCode}';
      }
    } catch (e) {
      _reportError = 'Error al cargar reporte: $e';
    } finally {
      _isReportLoading = false;
      notifyListeners();
    }
  }

  Future<void> fetchRunningTimer(int employeeId) async {
    try {
      final response = await http.get(
        Uri.parse(
          '${ApiConfig.baseUrl}/time-tracking/employee/$employeeId/running',
        ),
        headers: ApiConfig.headers,
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['data'] != null) {
          _runningTimer = TimeLog.fromJson(data['data']);
          _startUpdateTimer();
          notifyListeners();
        }
      }
    } catch (e) {
      _error = 'Error al cargar timer: $e';
      notifyListeners();
    }
  }

  Future<bool> startTimer(int taskId, int employeeId, {String? notes}) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/time-tracking/start'),
        headers: ApiConfig.headers,
        body: {
          'task_id': taskId.toString(),
          'employee_id': employeeId.toString(),
          if (notes != null) 'notes': notes,
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          _runningTimer = TimeLog.fromJson(data['data']);
          _startUpdateTimer();
          notifyListeners();
          return true;
        }
      }
      return false;
    } catch (e) {
      _error = 'Error al iniciar timer: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> stopTimer(int logId) async {
    try {
      final response = await http.put(
        Uri.parse('${ApiConfig.baseUrl}/time-tracking/$logId/stop'),
        headers: ApiConfig.headers,
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          final stoppedLog = TimeLog.fromJson(data['data']);
          _timeLogs.insert(0, stoppedLog);
          _runningTimer = null;
          _stopUpdateTimer();
          notifyListeners();
          return true;
        }
      }
      return false;
    } catch (e) {
      _error = 'Error al detener timer: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> pauseTimer(int logId) async {
    try {
      final response = await http.put(
        Uri.parse('${ApiConfig.baseUrl}/time-tracking/$logId/pause'),
        headers: ApiConfig.headers,
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          _runningTimer = TimeLog.fromJson(data['data']);
          _stopUpdateTimer();
          notifyListeners();
          return true;
        }
      }
      return false;
    } catch (e) {
      _error = 'Error al pausar timer: $e';
      notifyListeners();
      return false;
    }
  }

  Future<void> fetchTimeLogs(int employeeId) async {
    _isLoading = true;
    notifyListeners();

    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/time-tracking/employee/$employeeId'),
        headers: ApiConfig.headers,
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          _timeLogs = (data['data'] as List)
              .map((log) => TimeLog.fromJson(log))
              .toList();
        }
      }
    } catch (e) {
      _error = 'Error al cargar logs: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _startUpdateTimer() {
    _updateTimer?.cancel();

    // Flutter Web hot-restart is prone to engine view disposal assertions when
    // background timers keep driving frames. The running timer UI can still
    // refresh on user interaction/network updates.
    if (kIsWeb) return;

    _updateTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!hasListeners) return;
      notifyListeners();
    });
  }

  void _stopUpdateTimer() {
    _updateTimer?.cancel();
    _updateTimer = null;
  }

  @override
  void dispose() {
    _stopUpdateTimer();
    super.dispose();
  }
}
