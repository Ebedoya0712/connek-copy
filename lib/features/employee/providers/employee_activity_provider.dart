import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'employee_session_provider.dart';

/// Tipo de actividad que el empleado debe ver en su feed.
enum EmployeeActivityKind { booking, taskAssigned, message, alert }

/// Una entrada del feed de actividad del empleado. Se construye a partir de
/// las tablas de booking_team_assignments + task_assignments + notifications.
class EmployeeActivityItem {
  final String id;
  final EmployeeActivityKind kind;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool isRead;

  /// Para deep-linking opcional.
  final int? bookingId;
  final int? taskId;

  const EmployeeActivityItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.createdAt,
    this.isRead = false,
    this.bookingId,
    this.taskId,
  });
}

/// Feed combinado de actividad para el empleado activo.
/// Solo trae cosas que le competen directamente:
///   1. Bookings donde fue asignado (booking_team_assignments)
///   2. Tareas que se le asignaron (task_assignments)
final employeeActivityProvider =
    FutureProvider.autoDispose<List<EmployeeActivityItem>>((ref) async {
  final session = await ref.watch(employeeSessionProvider.future);
  if (session == null) return const [];

  final db = Supabase.instance.client;
  final List<EmployeeActivityItem> items = [];

  // ── 1. Bookings asignados directamente al empleado ────────────────────────
  try {
    final assignments = await db
        .from('booking_team_assignments')
        .select(
          'id, booking_id, role, created_at, '
          'booking:booking_id(id, scheduled_at, scheduled_date, status, '
          'description, service_id, client_id, '
          'service:service_id(name), client:client_id(first_name, last_name))',
        )
        .eq('employee_id', session.employeeId)
        .order('created_at', ascending: false)
        .limit(10);

    for (final a in (assignments as List)) {
      final m = a as Map<String, dynamic>;
      final booking = (m['booking'] as Map?)?.cast<String, dynamic>();
      if (booking == null) continue;

      final svc = (booking['service'] as Map?)?.cast<String, dynamic>();
      final client = (booking['client'] as Map?)?.cast<String, dynamic>();
      final svcName = (svc?['name'] as String?) ?? 'Servicio';
      final clientName = client == null
          ? 'Cliente'
          : '${client['first_name'] ?? ''} ${client['last_name'] ?? ''}'
              .trim();

      DateTime when = DateTime.now();
      try {
        final raw = booking['scheduled_at'] ?? booking['scheduled_date'];
        if (raw != null) when = DateTime.parse(raw.toString());
      } catch (_) {}

      DateTime assignedAt = DateTime.now();
      try {
        if (m['created_at'] != null) {
          assignedAt = DateTime.parse(m['created_at'].toString());
        }
      } catch (_) {}

      items.add(EmployeeActivityItem(
        id: 'booking_${m['id']}',
        kind: EmployeeActivityKind.booking,
        title: 'Te asignaron a un servicio',
        body: '$svcName · $clientName · ${_formatWhen(when)}',
        createdAt: assignedAt,
        bookingId: (booking['id'] as num?)?.toInt(),
      ));
    }
  } catch (e) {
    debugPrint('🟦 EmployeeActivity: bookings query failed: $e');
  }

  // ── 2. Tareas asignadas al empleado ───────────────────────────────────────
  try {
    final taskRows = await db
        .from('task_assignments')
        .select(
          'id, task_id, assigned_at, '
          'task:task_id(id, title, description, due_date, status, priority)',
        )
        .eq('employee_id', session.employeeId)
        .order('assigned_at', ascending: false)
        .limit(15);

    for (final r in (taskRows as List)) {
      final m = r as Map<String, dynamic>;
      final task = (m['task'] as Map?)?.cast<String, dynamic>();
      if (task == null) continue;

      // Saltar tareas ya completadas para no llenar el feed.
      final status = (task['status'] as String?) ?? 'pending';
      if (status == 'completed') continue;

      DateTime when = DateTime.now();
      try {
        if (m['assigned_at'] != null) {
          when = DateTime.parse(m['assigned_at'].toString());
        }
      } catch (_) {}

      final title = (task['title'] as String?) ?? 'Tarea';
      final descRaw = (task['description'] as String?) ?? '';
      final body = descRaw.isNotEmpty
          ? descRaw.split('\n').first
          : 'Te asignaron una nueva tarea';

      items.add(EmployeeActivityItem(
        id: 'task_${m['id']}',
        kind: EmployeeActivityKind.taskAssigned,
        title: 'Nueva tarea: $title',
        body: body,
        createdAt: when,
        taskId: (task['id'] as num?)?.toInt(),
      ));
    }
  } catch (e) {
    debugPrint('🟦 EmployeeActivity: tasks query failed: $e');
  }

  // Ordenar por fecha desc.
  items.sort((a, b) => b.createdAt.compareTo(a.createdAt));

  // Capear a las 12 más recientes.
  if (items.length > 12) {
    return items.sublist(0, 12);
  }
  return items;
});

String _formatWhen(DateTime when) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final whenDay = DateTime(when.year, when.month, when.day);
  final diff = whenDay.difference(today).inDays;
  final hh = when.hour.toString().padLeft(2, '0');
  final mm = when.minute.toString().padLeft(2, '0');
  if (diff == 0) return 'Hoy $hh:$mm';
  if (diff == 1) return 'Mañana $hh:$mm';
  if (diff == -1) return 'Ayer $hh:$mm';
  if (diff > 0 && diff < 7) return 'En ${diff}d · $hh:$mm';
  return '${when.day}/${when.month} $hh:$mm';
}
