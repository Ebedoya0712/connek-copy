import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/agenda_provider.dart';
import '../../../../../../features/booking/providers/booking_provider.dart';
import '../sheets/create_block_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Cronological list of the next 14 days, grouped by day.
class AgendaListView extends ConsumerWidget {
  final int businessId;
  final DateTime selectedDay;
  final ValueChanged<DateTime> onDayChange;

  const AgendaListView({
    super.key,
    required this.businessId,
    required this.selectedDay,
    required this.onDayChange,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final today = DateTime.now();
    final startOfDay = DateTime(today.year, today.month, today.day);
    final end = startOfDay.add(const Duration(days: 14));

    final blocksAsync = ref.watch(blocksRangeProvider((
      businessId: businessId,
      start: startOfDay,
      end: end,
    )));
    final bookings = ref.watch(bookingListProvider('business')).valueOrNull
        ?? const [];

    return blocksAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (blocks) {
        // Group blocks + bookings by day for the list.
        final byDay = <String, List<Map<String, dynamic>>>{};
        for (final b in blocks) {
          try {
            final d = DateTime.parse(b['instance_start'].toString()).toLocal();
            final key = _ymd(d);
            byDay.putIfAbsent(key, () => []).add({'_kind': 'block', ...b});
          } catch (_) {}
        }
        for (final b in bookings) {
          final d = b.date.toLocal();
          if (d.isBefore(startOfDay) || d.isAfter(end)) continue;
          final key = _ymd(d);
          byDay.putIfAbsent(key, () => []).add({
            '_kind': 'booking',
            'id': b.id,
            'title': b.title.isNotEmpty ? b.title : (b.serviceName.isNotEmpty ? b.serviceName : 'Reserva'),
            'instance_start': b.date.toUtc().toIso8601String(),
            'instance_end': b.date.add(Duration(minutes: b.durationMinutes)).toUtc().toIso8601String(),
            'block_type': 'booking',
          });
        }

        final days = List.generate(14, (i) => startOfDay.add(Duration(days: i)));

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
          children: [
            for (final d in days) ...[
              _dayHeader(context, d, today, isDark),
              if ((byDay[_ymd(d)] ?? []).isEmpty)
                _emptyRow(context, isDark, d)
              else
                ...byDay[_ymd(d)]!.map((b) => _eventRow(context, ref, b, isDark)),
              const SizedBox(height: 12),
            ],
          ],
        );
      },
    );
  }

  Widget _dayHeader(BuildContext context, DateTime d, DateTime today, bool isDark) {
    final active = d.year == selectedDay.year &&
        d.month == selectedDay.month &&
        d.day == selectedDay.day;
    final isToday = d.year == today.year && d.month == today.month && d.day == today.day;

    String title;
    if (isToday) {
      title = 'Hoy';
    } else if (d.isAtSameMomentAs(today.add(const Duration(days: 1)))) {
      title = 'Mañana';
    } else {
      const dow = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
      const months = ['ene', 'feb', 'mar', 'abr', 'may', 'jun',
                      'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
      title = '${dow[d.weekday - 1]} ${d.day} ${months[d.month - 1]}';
    }

    return GestureDetector(
      onTap: () => onDayChange(d),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 4, height: 18,
              decoration: BoxDecoration(
                color: active ? CkColors.primary500 : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: isDark ? CkColors.neutral0 : CkColors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyRow(BuildContext context, bool isDark, DateTime d) {
    return GestureDetector(
      onTap: () => CreateBlockSheet.show(
        context,
        businessId: businessId,
        initialStart: DateTime(d.year, d.month, d.day, 9, 0),
      ),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? CkColors.white10 : CkColors.neutral100,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          'Nada agendado · Toca para bloquear tiempo',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 12,
            color: CkColors.neutral500,
          ),
        ),
      ),
    );
  }

  Widget _eventRow(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> b,
    bool isDark,
  ) {
    final start = DateTime.parse(b['instance_start'].toString()).toLocal();
    final end = DateTime.parse(b['instance_end'].toString()).toLocal();
    final blockType = (b['block_type'] ?? 'personal').toString();
    final isBooking = b['_kind'] == 'booking';

    Color color;
    if (isBooking) {
      color = CkColors.info500; // azul para reservas de clientes
    } else {
      switch (blockType) {
        case 'meeting':
          color = CkColors.success500;
          break;
        case 'vacation':
          color = CkColors.warning500;
          break;
        case 'schedule_override':
          color = CkColors.error500;
          break;
        default:
          color = CkColors.primary500;
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        onTap: isBooking
            ? null // Future: navigate to booking detail
            : () => CreateBlockSheet.show(
                  context,
                  businessId: businessId,
                  initialStart: start,
                  existing: b,
                ),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? CkColors.white10 : CkColors.neutral0,
            borderRadius: BorderRadius.circular(12),
            border: Border(left: BorderSide(color: color, width: 3)),
          ),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${start.hour.toString().padLeft(2, '0')}:${start.minute.toString().padLeft(2, '0')}',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                  Text(
                    '${end.hour.toString().padLeft(2, '0')}:${end.minute.toString().padLeft(2, '0')}',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 10,
                      color: CkColors.neutral500,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (b['title'] ?? 'Bloqueo').toString(),
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isDark ? CkColors.neutral0 : CkColors.black87,
                      ),
                    ),
                    if ((b['description'] ?? '').toString().isNotEmpty)
                      Text(
                        b['description'].toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11,
                          color: CkColors.neutral500,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
