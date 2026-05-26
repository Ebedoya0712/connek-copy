import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/config/api_config.dart';

/// Sends task-related email notifications through the backend.
/// Fails silently — notifications are best-effort.
class TaskNotificationService {
  static Map<String, String> get _headers {
    final token =
        Supabase.instance.client.auth.currentSession?.accessToken;
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  static Future<void> notifyTaskAssigned({
    required int businessId,
    required int taskId,
    required String taskTitle,
    required List<int> employeeIds,
  }) async {
    if (employeeIds.isEmpty) return;
    try {
      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/api/notifications/task'),
        headers: _headers,
        body: jsonEncode({
          'type': 'task_assigned',
          'business_id': businessId,
          'task_id': taskId,
          'task_title': taskTitle,
          'employee_ids': employeeIds,
        }),
      );
    } catch (_) {
      // Best-effort — never throw
    }
  }

  static Future<void> notifyStatusChanged({
    required int taskId,
    required String taskTitle,
    required String newStatus,
    required List<int> employeeIds,
  }) async {
    if (employeeIds.isEmpty) return;
    try {
      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/api/notifications/task'),
        headers: _headers,
        body: jsonEncode({
          'type': 'task_status_changed',
          'task_id': taskId,
          'task_title': taskTitle,
          'new_status': newStatus,
          'employee_ids': employeeIds,
        }),
      );
    } catch (_) {
      // Best-effort — never throw
    }
  }

  static Future<void> notifyTaskCreated({
    required int businessId,
    required int taskId,
    required String taskTitle,
    required List<int> employeeIds,
  }) async {
    if (employeeIds.isEmpty) return;
    try {
      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/api/notifications/task'),
        headers: _headers,
        body: jsonEncode({
          'type': 'task_created',
          'business_id': businessId,
          'task_id': taskId,
          'task_title': taskTitle,
          'employee_ids': employeeIds,
        }),
      );
    } catch (_) {
      // Best-effort — never throw
    }
  }
}
