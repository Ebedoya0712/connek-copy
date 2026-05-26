import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../features/booking/models/booking_model.dart';
import '../../../features/booking/providers/booking_provider.dart';
import '../../../features/booking/views/booking_details_page.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Calendario de bookings para la vista cliente.
/// Reutiliza bookingListProvider('client') — sin fetch adicional.
class ClientBookingCalendar extends ConsumerStatefulWidget {
  const ClientBookingCalendar({super.key});

  @override
  ConsumerState<ClientBookingCalendar> createState() => _ClientBookingCalendarState();
}

class _ClientBookingCalendarState extends ConsumerState<ClientBookingCalendar> {
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();
  final CalendarFormat _format = CalendarFormat.week;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bookingsAsync = ref.watch(bookingListProvider('client'));
    final bookings = bookingsAsync.valueOrNull ?? [];

    // Map: normalized date → list of bookings on that day
    final Map<DateTime, List<BookingModel>> byDay = {};
    for (final b in bookings) {
      final key = DateTime(b.date.year, b.date.month, b.date.day);
      byDay.putIfAbsent(key, () => []).add(b);
    }

    final selectedKey = DateTime(_selectedDay.year, _selectedDay.month, _selectedDay.day);
    final dayBookings = byDay[selectedKey] ?? [];

    final cardBg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final borderColor = isDark
        ? CkColors.neutral0.withOpacity(0.08)
        : CkColors.neutral1000.withOpacity(0.07);

    return Column(
      children: [
        // ── Calendar ────────────────────────────────────────────
        Container(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor),
          ),
          child: TableCalendar<BookingModel>(
            firstDay: DateTime.utc(2023),
            lastDay: DateTime.utc(2030),
            focusedDay: _focusedDay,
            selectedDayPredicate: (d) => isSameDay(d, _selectedDay),
            calendarFormat: _format,
            rowHeight: 44,
            daysOfWeekHeight: 22,
            availableCalendarFormats: const {
              CalendarFormat.week: 'Sem.',
            },
            onFormatChanged: (_) {},
            onDaySelected: (sel, foc) {
              setState(() {
                _selectedDay = sel;
                _focusedDay = foc;
              });
            },
            onPageChanged: (foc) => setState(() => _focusedDay = foc),
            eventLoader: (day) {
              final k = DateTime(day.year, day.month, day.day);
              return byDay[k] ?? [];
            },
            calendarBuilders: CalendarBuilders(
              markerBuilder: (ctx, day, events) {
                if (events.isEmpty) return null;
                // Red dot for days with bookings
                return Positioned(
                  bottom: 4,
                  child: Container(
                    width: 6, height: 6,
                    decoration: const BoxDecoration(
                      color: CkColors.error500,
                      shape: BoxShape.circle,
                    ),
                  ),
                );
              },
            ),
            headerStyle: HeaderStyle(
              formatButtonVisible: false,
              titleCentered: true,
              titleTextStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: isDark ? CkColors.neutral0 : CkColors.black87,
              ),
              leftChevronIcon: Icon(
                HugeIcons.strokeRoundedArrowLeft01,
                size: 18,
                color: isDark ? CkColors.white70 : CkColors.black54,
              ),
              rightChevronIcon: Icon(
                HugeIcons.strokeRoundedArrowRight01,
                size: 18,
                color: isDark ? CkColors.white70 : CkColors.black54,
              ),
              headerPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
            calendarStyle: CalendarStyle(
              todayDecoration: BoxDecoration(
                color: CkColors.primary500.withOpacity(0.25),
                shape: BoxShape.circle,
              ),
              selectedDecoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [CkColors.primary500, CkColors.primary700],
                ),
                shape: BoxShape.circle,
              ),
              todayTextStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontWeight: FontWeight.w700,
                color: CkColors.primary500,
              ),
              selectedTextStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontWeight: FontWeight.w700,
                color: CkColors.neutral0,
              ),
              defaultTextStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: isDark ? CkColors.neutral0 : CkColors.black87,
              ),
              weekendTextStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: isDark ? CkColors.white54 : CkColors.black45,
              ),
              outsideTextStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: isDark ? CkColors.white24 : CkColors.black26,
              ),
              markersMaxCount: 1,
            ),
            daysOfWeekStyle: DaysOfWeekStyle(
              weekdayStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark ? CkColors.white60 : CkColors.black54,
              ),
              weekendStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark ? CkColors.white38 : CkColors.black38,
              ),
            ),
          ),
        ),

        // ── Day bookings list ────────────────────────────────────
        Expanded(
          child: dayBookings.isEmpty
              ? _EmptyDay(day: _selectedDay, isDark: isDark)
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
                  itemCount: dayBookings.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (ctx, i) =>
                      _DayBookingTile(booking: dayBookings[i], isDark: isDark),
                ),
        ),
      ],
    );
  }
}

class _DayBookingTile extends StatelessWidget {
  final BookingModel booking;
  final bool isDark;

  const _DayBookingTile({required this.booking, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final Color statusColor = switch (booking.status) {
      BookingStatus.pending    => CkColors.warning500,
      BookingStatus.confirmed  => CkColors.info500,
      BookingStatus.inProgress => CkColors.secondary500,
      BookingStatus.completed  => CkColors.success500,
      BookingStatus.cancelled  => CkColors.error500,
      BookingStatus.paid       => CkColors.success500,
      BookingStatus.noShow     => CkColors.neutral500,
    };

    return GestureDetector(
      onTap: () => showModalBottomSheet(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => SizedBox(
          height: MediaQuery.of(context).size.height * 0.88,
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            child: BookingDetailsPage(
              bookingId: booking.id,
              isClientView: true,
              inSheet: true,
            ),
          ),
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk2 : CkColors.neutral0,
          borderRadius: BorderRadius.circular(16),
          border: Border(left: BorderSide(color: statusColor, width: 3)),
          boxShadow: [
            BoxShadow(
              color: CkColors.neutral1000.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            // Time column
            SizedBox(
              width: 48,
              child: Text(
                DateFormat('HH:mm').format(booking.date),
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: statusColor,
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    booking.serviceName.isNotEmpty ? booking.serviceName : booking.title,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isDark ? CkColors.neutral0 : CkColors.black87,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${booking.durationMinutes} min · ${booking.agent.name}',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      color: isDark ? CkColors.white54 : CkColors.black45,
                    ),
                  ),
                ],
              ),
            ),
            // Price
            if (booking.price > 0)
              Text(
                '\$${booking.price.toStringAsFixed(0)}',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: CkColors.info500,
                ),
              ),
            const SizedBox(width: 4),
            Icon(HugeIcons.strokeRoundedArrowRight01, size: 14, color: CkColors.neutral400),
          ],
        ),
      ),
    );
  }
}

class _EmptyDay extends StatelessWidget {
  final DateTime day;
  final bool isDark;

  const _EmptyDay({required this.day, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            HugeIcons.strokeRoundedCalendar01,
            size: 48,
            color: isDark ? CkColors.white24 : CkColors.black26,
          ),
          const SizedBox(height: 12),
          Text(
            'Sin reservas el ${DateFormat('d MMMM', 'es').format(day)}',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              color: isDark ? CkColors.white38 : CkColors.black38,
            ),
          ),
        ],
      ),
    );
  }
}
