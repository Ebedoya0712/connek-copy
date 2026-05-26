import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_client.dart';

final scheduledCallsServiceProvider =
    Provider<ScheduledCallsService>((ref) => ScheduledCallsService(ref));

/// Thin wrapper around /calls/scheduled endpoints.
class ScheduledCallsService {
  ScheduledCallsService(this._ref);
  final Ref _ref;

  ApiClient get _api => _ref.read(apiClientProvider);

  /// Returns `{ok: true, data: row}` on success.
  /// Returns `{ok: false, conflict: {kind, title, start}, message}` on overlap.
  Future<Map<String, dynamic>> create({
    required int contactId,
    required String title,
    required DateTime startUtc,
    int durationMinutes = 30,
    String? description,
    bool isVideo = false,
    int reminderMinutes = 15,
    int? businessId,
    bool force = false,
  }) async {
    try {
      final res = await _api.post('/calls/scheduled', body: {
        'contact_id': contactId,
        'title': title,
        'description': description,
        'start_time': startUtc.toUtc().toIso8601String(),
        'duration_minutes': durationMinutes,
        'is_video': isVideo,
        'reminder_minutes': reminderMinutes,
        if (businessId != null) 'business_id': businessId,
        'force': force,
      });
      if (res is Map && res['success'] == true) {
        return {'ok': true, 'data': res['data']};
      }
      return {'ok': false, 'message': 'Respuesta inesperada del servidor.'};
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('409') || msg.contains('overlap')) {
        // ApiClient throws with the raw detail in the message — best effort parse.
        return {
          'ok': false,
          'overlap': true,
          'message': 'Ya tienes un evento en ese horario.',
        };
      }
      return {'ok': false, 'message': msg};
    }
  }

  Future<List<Map<String, dynamic>>> listUpcoming({int limit = 50}) async {
    try {
      final res = await _api.get('/calls/scheduled',
          queryParameters: {'past': 'false', 'limit': '$limit'});
      if (res is Map && res['data'] is List) {
        return List<Map<String, dynamic>>.from(
          (res['data'] as List).map((e) => Map<String, dynamic>.from(e as Map)),
        );
      }
    } catch (_) {}
    return [];
  }

  Future<bool> cancel(String callId) async {
    try {
      final res = await _api.delete('/calls/scheduled/$callId');
      return res is Map && res['success'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> update({
    required String callId,
    DateTime? startUtc,
    int? durationMinutes,
    String? title,
    String? description,
    int? reminderMinutes,
    bool? isVideo,
    int? businessId,
    bool force = false,
  }) async {
    try {
      final body = <String, dynamic>{
        if (startUtc != null) 'start_time': startUtc.toUtc().toIso8601String(),
        if (durationMinutes != null) 'duration_minutes': durationMinutes,
        if (title != null) 'title': title,
        if (description != null) 'description': description,
        if (reminderMinutes != null) 'reminder_minutes': reminderMinutes,
        if (isVideo != null) 'is_video': isVideo,
        if (businessId != null) 'business_id': businessId,
        'force': force,
      };
      final res = await _api.patch('/calls/scheduled/$callId', body: body);
      if (res is Map && res['success'] == true) {
        return Map<String, dynamic>.from(res['data'] as Map);
      }
    } catch (_) {}
    return null;
  }
}

/// Upcoming list provider — refreshable after create/delete.
final upcomingScheduledCallsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final svc = ref.watch(scheduledCallsServiceProvider);
  return svc.listUpcoming();
});

/// Scheduled calls whose start_time falls on [day] (local-time comparison).
/// Piggybacks on the upcoming provider so both stay in sync automatically.
final scheduledCallsForDayProvider = FutureProvider.family
    .autoDispose<List<Map<String, dynamic>>, DateTime>((ref, day) async {
  final all = await ref.watch(upcomingScheduledCallsProvider.future);
  return all.where((row) {
    final raw = row['start_time']?.toString();
    if (raw == null) return false;
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return false;
    return dt.year == day.year && dt.month == day.month && dt.day == day.day;
  }).toList();
});
