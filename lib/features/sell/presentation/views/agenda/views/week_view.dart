import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../providers/agenda_provider.dart';
import '../../../../../../features/booking/providers/booking_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Month calendar (table_calendar) + list of events for the selected day.
class AgendaWeekView extends ConsumerStatefulWidget {
  final int businessId;
  final DateTime selectedDay;
  final ValueChanged<DateTime> onDayChange;

  const AgendaWeekView({
    super.key,
    required this.businessId,
    required this.selectedDay,
    required this.onDayChange,
  });

  @override
  ConsumerState<AgendaWeekView> createState() => _AgendaWeekViewState();
}

class _AgendaWeekViewState extends ConsumerState<AgendaWeekView> {
  late DateTime _focusedDay;
  CalendarFormat _format = CalendarFormat.month;

  @override
  void initState() {
    super.initState();
    _focusedDay = widget.selectedDay;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Range: visible month roughly
    final rangeStart = DateTime(_focusedDay.year, _focusedDay.month, 1);
    final rangeEnd = DateTime(_focusedDay.year, _focusedDay.month + 1, 0);

    final blocksAsync = ref.watch(blocksRangeProvider((
      businessId: widget.businessId,
      start: rangeStart,
      end: rangeEnd,
    )));

    return Column(
      children: [
        // Month / Week toggle
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () {
                setState(() {
                  _format = _format == CalendarFormat.month
                      ? CalendarFormat.week
                      : CalendarFormat.month;
                });
              },
              icon: Icon(
                _format == CalendarFormat.month
                    ? HugeIcons.strokeRoundedCalendarAdd01
                    : HugeIcons.strokeRoundedCalendar03,
                size: 16,
              ),
              label: Text(
                _format == CalendarFormat.month ? 'Vista semana' : 'Vista mes',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),

        // Table calendar — combines blocks + bookings into the same marker
        // map so the owner sees a dot on every day with activity.
        Builder(builder: (_) {
          final events = <DateTime, List<Map<String, dynamic>>>{};

          // Blocks
          for (final b in (blocksAsync.valueOrNull ?? const [])) {
            try {
              final s = DateTime.parse(b['instance_start'].toString()).toLocal();
              final key = DateTime(s.year, s.month, s.day);
              events.putIfAbsent(key, () => []).add(b);
            } catch (_) {}
          }

          // Bookings from the shared provider
          final bookings = ref.watch(bookingListProvider('business')).valueOrNull
              ?? const [];
          for (final b in bookings) {
            final s = b.date.toLocal();
            final key = DateTime(s.year, s.month, s.day);
            events.putIfAbsent(key, () => []).add({
              '_kind': 'booking',
              'id': b.id,
              'title': b.title.isNotEmpty ? b.title : (b.serviceName.isNotEmpty ? b.serviceName : 'Reserva'),
              'date': b.date.toIso8601String(),
            });
          }

          return _buildCalendar(isDark, events);
        }),

        const SizedBox(height: 8),
        const Divider(height: 1),

        // Events for selected day
        Expanded(
          child: _buildSelectedDayEvents(isDark),
        ),
      ],
    );
  }

  Widget _buildCalendar(
    bool isDark,
    Map<DateTime, List<Map<String, dynamic>>> events,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: TableCalendar<Map<String, dynamic>>(
        firstDay: DateTime.now().subtract(const Duration(days: 365)),
        lastDay: DateTime.now().add(const Duration(days: 365 * 2)),
        focusedDay: _focusedDay,
        selectedDayPredicate: (d) =>
            d.year == widget.selectedDay.year &&
            d.month == widget.selectedDay.month &&
            d.day == widget.selectedDay.day,
        onDaySelected: (selected, focused) {
          setState(() => _focusedDay = focused);
          widget.onDayChange(selected);
        },
        onPageChanged: (focused) => setState(() => _focusedDay = focused),
        calendarFormat: _format,
        availableCalendarFormats: const {
          CalendarFormat.month: 'Mes',
          CalendarFormat.week: 'Semana',
        },
        headerStyle: HeaderStyle(
          formatButtonVisible: false,
          titleCentered: true,
          titleTextStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: isDark ? CkColors.neutral0 : CkColors.black87,
          ),
          leftChevronIcon: const Icon(Icons.chevron_left, size: 18),
          rightChevronIcon: const Icon(Icons.chevron_right, size: 18),
        ),
        daysOfWeekStyle: DaysOfWeekStyle(
          weekdayStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: isDark ? CkColors.white60 : CkColors.neutral600,
          ),
          weekendStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: CkColors.neutral500,
          ),
        ),
        calendarStyle: CalendarStyle(
          todayDecoration: BoxDecoration(
            color: CkColors.primary500.withValues(alpha: 0.25),
            shape: BoxShape.circle,
          ),
          todayTextStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: CkColors.primary500,
            fontWeight: FontWeight.w700,
          ),
          selectedDecoration: const BoxDecoration(
            color: CkColors.primary500,
            shape: BoxShape.circle,
          ),
          markerDecoration: const BoxDecoration(
            color: CkColors.error500,
            shape: BoxShape.circle,
          ),
          markersAlignment: Alignment.bottomCenter,
          defaultTextStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: isDark ? CkColors.neutral0 : CkColors.black87,
            fontSize: 13,
          ),
          weekendTextStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: isDark ? CkColors.white70 : CkColors.black87,
            fontSize: 13,
          ),
        ),
        eventLoader: (d) {
          final key = DateTime(d.year, d.month, d.day);
          return events[key] ?? [];
        },
      ),
    );
  }

  Widget _buildSelectedDayEvents(bool isDark) {
    // Bookings come straight from the shared provider so they always match
    // what the /business/bookings page shows.
    final allBookings = ref.watch(bookingListProvider('business')).valueOrNull
        ?? const [];
    final selected = widget.selectedDay;
    final dayBookings = <Map<String, dynamic>>[];
    for (final b in allBookings) {
      final s = b.date.toLocal();
      if (s.year == selected.year && s.month == selected.month && s.day == selected.day) {
        dayBookings.add({
          '_kind': 'booking',
          'id': b.id,
          'title': b.title.isNotEmpty ? b.title : (b.serviceName.isNotEmpty ? b.serviceName : 'Reserva'),
          'start_time_utc': b.date.toUtc().toIso8601String(),
          'duration_minutes': b.durationMinutes,
        });
      }
    }

    // Blocks for this day via agenda router.
    final startOfDay = DateTime(selected.year, selected.month, selected.day);
    final blocksAsync = ref.watch(blocksRangeProvider((
      businessId: widget.businessId,
      start: startOfDay,
      end: startOfDay.add(const Duration(days: 1)),
    )));
    final blocks = blocksAsync.valueOrNull ?? const [];

    if (dayBookings.isEmpty && blocks.isEmpty) {
      return Center(
        child: Text(
          'Día libre ✨',
          style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500, fontSize: 13),
        ),
      );
    }

    final items = [
      ...dayBookings,
      ...blocks.map((b) => {'_kind': 'block', ...b}),
    ]..sort((a, b) => _startOf(a).compareTo(_startOf(b)));

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) => _eventRow(items[i], isDark),
    );
  }

  DateTime _startOf(Map<String, dynamic> e) {
    final raw = e['_kind'] == 'block' ? e['instance_start'] : e['start_time_utc'];
    return DateTime.parse(raw.toString()).toLocal();
  }

  Widget _eventRow(Map<String, dynamic> e, bool isDark) {
    final isBooking = e['_kind'] == 'booking';
    final start = _startOf(e);
    final color = isBooking
        ? CkColors.info500
        : CkColors.primary500;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? CkColors.white10 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: color, width: 3)),
      ),
      child: Row(
        children: [
          Text(
            '${start.hour.toString().padLeft(2, '0')}:${start.minute.toString().padLeft(2, '0')}',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              isBooking
                  ? (e['title']?.toString() ?? 'Reserva')
                  : (e['title']?.toString() ?? 'Bloqueo'),
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
