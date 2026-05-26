import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/services/realtime_provider_mixin.dart';

// Required Supabase table (see SQL setup in README / docs):
// CREATE TABLE work_sessions (
//   id BIGSERIAL PRIMARY KEY,
//   business_id BIGINT NOT NULL REFERENCES business(id),
//   employee_id BIGINT NOT NULL REFERENCES employees(id),
//   clocked_in_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
//   clocked_out_at TIMESTAMPTZ,
//   notes TEXT,
//   created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
// );
// ALTER TABLE work_sessions REPLICA IDENTITY FULL;
// ALTER PUBLICATION supabase_realtime ADD TABLE work_sessions;

class WorkSession {
  final int id;
  final int employeeId;
  final int businessId;
  final DateTime clockedInAt;
  final DateTime? clockedOutAt;
  final Map<String, dynamic>? employee;

  WorkSession({
    required this.id,
    required this.employeeId,
    required this.businessId,
    required this.clockedInAt,
    this.clockedOutAt,
    this.employee,
  });

  bool get isActive => clockedOutAt == null;

  Duration get elapsed =>
      (clockedOutAt ?? DateTime.now()).difference(clockedInAt);

  String get formattedElapsed {
    final d = elapsed;
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }

  factory WorkSession.fromJson(Map<String, dynamic> json) {
    return WorkSession(
      id: json['id'] as int,
      employeeId: json['employee_id'] as int,
      businessId: json['business_id'] as int,
      clockedInAt: DateTime.parse(json['clocked_in_at'] as String),
      clockedOutAt: json['clocked_out_at'] != null
          ? DateTime.parse(json['clocked_out_at'] as String)
          : null,
      employee: json['employees'] as Map<String, dynamic>?,
    );
  }
}

class WorkAttendanceProvider with ChangeNotifier, RealtimeProviderMixin {
  WorkSession? _mySession;
  List<WorkSession> _todaySessions = [];
  bool _loading = false;
  bool _sessionsLoading = false;
  bool _disposed = false;

  // Realtime & ticker
  RealtimeChannel? _realtimeChannel;
  Timer? _ticker;
  int? _trackedBusinessId;

  WorkAttendanceProvider() {
    attachRealtime();
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  // ── Max-V-Sockets realtime ────────────────────────────────────────────────

  @override
  bool wantsRealtimeEvent(String type) =>
      type == 'attendance_clock_in' ||
      type == 'attendance_clock_out' ||
      type == 'attendance_updated';

  @override
  void onRealtimeEvent(String type, Map<String, dynamic> data) {
    try {
      final session = WorkSession.fromJson(data);
      final bizId = (data['business_id'] as num?)?.toInt();
      if (_trackedBusinessId != null && bizId != null && bizId != _trackedBusinessId) {
        return;
      }

      switch (type) {
        case 'attendance_clock_in':
          if (!_todaySessions.any((s) => s.id == session.id)) {
            _todaySessions.insert(0, session);
          }
          break;
        case 'attendance_clock_out':
          final idx = _todaySessions.indexWhere((s) => s.id == session.id);
          if (idx >= 0) _todaySessions[idx] = session;
          if (_mySession?.id == session.id) _mySession = session;
          break;
        case 'attendance_updated':
          final idx = _todaySessions.indexWhere((s) => s.id == session.id);
          if (idx >= 0) _todaySessions[idx] = session;
          if (_mySession?.id == session.id) _mySession = session;
          break;
      }
      _safeNotify();
    } catch (e) {
      debugPrint('WorkAttendance realtime parse error: $e');
    }
  }

  WorkSession? get mySession => _mySession;
  List<WorkSession> get todaySessions => _todaySessions;
  bool get isClockedIn => _mySession?.isActive == true;
  bool get loading => _loading;
  bool get sessionsLoading => _sessionsLoading;

  List<WorkSession> get activeSessions =>
      _todaySessions.where((s) => s.isActive).toList();

  SupabaseClient get _db => Supabase.instance.client;

  String get _todayStart {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day).toIso8601String();
  }

  // ── Realtime subscription ─────────────────────────────────────────────────

  /// Subscribe to work_sessions changes for a business.
  /// Safe to call multiple times — re-subscribes only if businessId changed.
  void subscribeRealtime(int businessId) {
    if (_trackedBusinessId == businessId && _realtimeChannel != null) return;

    _removeRealtimeChannel();
    _trackedBusinessId = businessId;

    _realtimeChannel = _db
        .channel('wap_sessions_$businessId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'work_sessions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'business_id',
            value: businessId,
          ),
          callback: (_) => fetchTodaySessions(businessId),
        )
        .subscribe();

    // Ticker to refresh elapsed time display for active sessions
    _startTicker();
  }

  void _removeRealtimeChannel() {
    if (_realtimeChannel != null) {
      _db.removeChannel(_realtimeChannel!);
      _realtimeChannel = null;
    }
  }

  // ── Fetch my session (employee-side) ─────────────────────────────────────

  Future<void> fetchMySession(int employeeId) async {
    try {
      final res = await _db
          .from('work_sessions')
          .select()
          .eq('employee_id', employeeId)
          .gte('clocked_in_at', _todayStart)
          .isFilter('clocked_out_at', null)
          .maybeSingle();

      if (res != null) {
        _mySession = WorkSession.fromJson(res);
        _startTicker();
      } else {
        _mySession = null;
      }
      _safeNotify();
    } catch (_) {
      // Table may not exist yet
    }
  }

  // ── Fetch all today's sessions (dashboard) ────────────────────────────────

  Future<void> fetchTodaySessions(int businessId) async {
    _sessionsLoading = true;
    _safeNotify();
    try {
      final res = await _db
          .from('work_sessions')
          .select('*, employees(id, name, image, role)')
          .eq('business_id', businessId)
          .gte('clocked_in_at', _todayStart)
          .order('clocked_in_at', ascending: false);

      _todaySessions =
          (res as List).map((s) => WorkSession.fromJson(s)).toList();
    } catch (_) {
      // Table may not exist yet
    } finally {
      _sessionsLoading = false;
      _safeNotify();
    }
  }

  // ── Clock in / out ────────────────────────────────────────────────────────

  Future<bool> clockIn(int businessId, int employeeId) async {
    _loading = true;
    _safeNotify();
    try {
      final res = await _db
          .from('work_sessions')
          .insert({
            'business_id': businessId,
            'employee_id': employeeId,
            'clocked_in_at': DateTime.now().toIso8601String(),
          })
          .select()
          .single();

      _mySession = WorkSession.fromJson(res);
      _startTicker();
      _safeNotify();
      return true;
    } catch (_) {
      return false;
    } finally {
      _loading = false;
      _safeNotify();
    }
  }

  Future<bool> clockOut() async {
    if (_mySession == null) return false;
    _loading = true;
    _safeNotify();
    try {
      await _db
          .from('work_sessions')
          .update({'clocked_out_at': DateTime.now().toIso8601String()})
          .eq('id', _mySession!.id);

      _mySession = null;
      _safeNotify();
      return true;
    } catch (_) {
      return false;
    } finally {
      _loading = false;
      _safeNotify();
    }
  }

  // ── Manager: fetch history ────────────────────────────────────────────────

  Future<List<WorkSession>> fetchHistory({
    required int businessId,
    int? employeeId,
    String? fromDate,
    String? toDate,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      var q = _db
          .from('work_sessions')
          .select('*, employees(id, name, image, role, price, currency, frequency)')
          .eq('business_id', businessId);

      if (employeeId != null) q = q.eq('employee_id', employeeId);
      if (fromDate != null) q = q.gte('clocked_in_at', fromDate);
      if (toDate != null) q = q.lte('clocked_in_at', toDate);

      final res = await q
          .order('clocked_in_at', ascending: false)
          .range(offset, offset + limit - 1);

      return (res as List).map((s) => WorkSession.fromJson(s)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<bool> approveShift(int sessionId, {bool approved = true, String? notes}) async {
    try {
      final update = <String, dynamic>{'is_approved': approved};
      if (notes != null) update['manager_notes'] = notes;
      await _db.from('work_sessions').update(update).eq('id', sessionId);
      if (_trackedBusinessId != null) {
        await fetchTodaySessions(_trackedBusinessId!);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> closeShift(int sessionId, DateTime clockedOutAt) async {
    try {
      await _db
          .from('work_sessions')
          .update({'clocked_out_at': clockedOutAt.toUtc().toIso8601String()})
          .eq('id', sessionId);
      if (_trackedBusinessId != null) {
        await fetchTodaySessions(_trackedBusinessId!);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  // ── Weekly hours (used by AttendanceDashboard weekly tab) ─────────────────

  Future<Map<int, double>> fetchWeeklyHours(int businessId) async {
    try {
      final now = DateTime.now();
      final weekStart =
          DateTime(now.year, now.month, now.day - now.weekday + 1)
              .toIso8601String();

      final res = await _db
          .from('work_sessions')
          .select('employee_id, clocked_in_at, clocked_out_at')
          .eq('business_id', businessId)
          .gte('clocked_in_at', weekStart);

      final Map<int, double> totals = {};
      for (final s in res as List) {
        final empId = s['employee_id'] as int;
        final inAt = DateTime.parse(s['clocked_in_at'] as String);
        final outAt = s['clocked_out_at'] != null
            ? DateTime.parse(s['clocked_out_at'] as String)
            : DateTime.now();
        final hours = outAt.difference(inAt).inMinutes / 60.0;
        totals[empId] = (totals[empId] ?? 0) + hours;
      }
      return totals;
    } catch (_) {
      return {};
    }
  }

  // ── Ticker — refreshes elapsed on active sessions ─────────────────────────

  void _startTicker() {
    _ticker?.cancel();
    if (kIsWeb) return;
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (hasListeners) _safeNotify();
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _stopTicker();
    _removeRealtimeChannel();
    super.dispose();
  }
}
