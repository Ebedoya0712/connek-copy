import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_client.dart';

final agendaServiceProvider = Provider<AgendaService>((ref) {
  return AgendaService(ref.watch(apiClientProvider));
});

/// HTTP client for /agenda endpoints (owner blocks + day journal).
class AgendaService {
  final ApiClient _api;
  AgendaService(this._api);

  // ── Blocks ────────────────────────────────────────────────────────────

  /// GET /agenda/{bid}/blocks?start=YYYY-MM-DD&end=YYYY-MM-DD
  Future<List<Map<String, dynamic>>> listBlocks({
    required int businessId,
    required DateTime start,
    required DateTime end,
  }) async {
    try {
      final s = _ymd(start);
      final e = _ymd(end);
      final res = await _api.get('/agenda/$businessId/blocks?start=$s&end=$e');
      if (res != null && res['success'] == true) {
        return List<Map<String, dynamic>>.from(res['data'] as List);
      }
    } catch (e) {
      debugPrint('AgendaService.listBlocks error: $e');
    }
    return [];
  }

  /// POST /agenda/{bid}/blocks
  Future<Map<String, dynamic>?> createBlock({
    required int businessId,
    required String title,
    String? description,
    required String blockType,        // personal | meeting | vacation | schedule_override
    String? color,
    required DateTime startTime,
    required DateTime endTime,
    bool allDay = false,
    String? recurrence,               // null | 'weekly' | 'daily'
    List<int>? recurrenceDays,        // ISO 1-7
    DateTime? recurrenceUntil,
  }) async {
    try {
      final body = <String, dynamic>{
        'title': title,
        'block_type': blockType,
        'start_time': startTime.toUtc().toIso8601String(),
        'end_time': endTime.toUtc().toIso8601String(),
        'all_day': allDay,
        if (description != null && description.isNotEmpty) 'description': description,
        if (color != null) 'color': color,
        if (recurrence != null) 'recurrence': recurrence,
        if (recurrenceDays != null && recurrenceDays.isNotEmpty)
          'recurrence_days': recurrenceDays,
        if (recurrenceUntil != null)
          'recurrence_until': recurrenceUntil.toUtc().toIso8601String(),
      };
      final res = await _api.post(
        '/agenda/$businessId/blocks',
        body: body,
      );
      if (res != null && res['success'] == true) {
        return Map<String, dynamic>.from(res['data'] as Map);
      }
    } catch (e) {
      debugPrint('AgendaService.createBlock error: $e');
    }
    return null;
  }

  Future<bool> updateBlock({
    required int blockId,
    Map<String, dynamic> patch = const {},
  }) async {
    try {
      final res = await _api.patch(
        '/agenda/blocks/$blockId',
        body: patch,
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AgendaService.updateBlock error: $e');
      return false;
    }
  }

  Future<bool> deleteBlock(int blockId) async {
    try {
      final res = await _api.delete('/agenda/blocks/$blockId');
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AgendaService.deleteBlock error: $e');
      return false;
    }
  }

  // ── Day notes ─────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> listDayNotes({
    required int businessId,
    required DateTime start,
    required DateTime end,
  }) async {
    try {
      final s = _ymd(start);
      final e = _ymd(end);
      final res = await _api.get('/agenda/$businessId/notes?start=$s&end=$e');
      if (res != null && res['success'] == true) {
        return List<Map<String, dynamic>>.from(res['data'] as List);
      }
    } catch (e) {
      debugPrint('AgendaService.listDayNotes error: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> upsertDayNote({
    required int businessId,
    required DateTime day,
    int? rating,
    String? notes,
    String? mood,
  }) async {
    try {
      final body = <String, dynamic>{
        if (rating != null) 'rating': rating,
        if (notes != null) 'notes': notes,
        if (mood != null) 'mood': mood,
      };
      final res = await _api.put(
        '/agenda/$businessId/notes/${_ymd(day)}',
        body: body,
      );
      if (res != null && res['success'] == true) {
        final data = res['data'];
        return data is Map ? Map<String, dynamic>.from(data) : null;
      }
    } catch (e) {
      debugPrint('AgendaService.upsertDayNote error: $e');
    }
    return null;
  }

  // ── Combined day view ─────────────────────────────────────────────────

  Future<Map<String, dynamic>?> getDayOverview({
    required int businessId,
    required DateTime day,
  }) async {
    try {
      final res = await _api.get('/agenda/$businessId/day/${_ymd(day)}');
      if (res != null && res['success'] == true) {
        return Map<String, dynamic>.from(res['data'] as Map);
      }
    } catch (e) {
      debugPrint('AgendaService.getDayOverview error: $e');
    }
    return null;
  }

  String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
