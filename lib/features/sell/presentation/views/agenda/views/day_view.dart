import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hugeicons/hugeicons.dart';

import '../../../providers/agenda_provider.dart';
import '../../../services/scheduled_calls_service.dart';
import '../../../../../../features/booking/providers/booking_provider.dart';
import '../sheets/create_block_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Vertical timeline of one day — bookings + blocks pinned to their hour.
class AgendaDayView extends ConsumerWidget {
  final int businessId;
  final DateTime day;
  final ValueChanged<DateTime> onDayChange;
  /// Called when the user double-taps the active day in the strip or taps
  /// the "¿Cómo fue este día?" hint. Opens the notes modal.
  final VoidCallback onOpenNotes;

  const AgendaDayView({
    super.key,
    required this.businessId,
    required this.day,
    required this.onDayChange,
    required this.onOpenNotes,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Bookings come from the canonical source that the /business/bookings
    // widget already uses — that way we're guaranteed to see the same data.
    final bookingsAsync = ref.watch(bookingListProvider('business'));

    // Blocks (owner time blocks) come from the agenda router.
    final startOfDay = DateTime(day.year, day.month, day.day);
    final endOfDay = startOfDay.add(const Duration(days: 1));
    final blocksAsync = ref.watch(blocksRangeProvider((
      businessId: businessId,
      start: startOfDay,
      end: endOfDay,
    )));

    // Day note for the hint chip
    final overview = ref.watch(dayOverviewProvider((
      businessId: businessId,
      day: day,
    )));
    final noteData = overview.valueOrNull?['note'];
    final hasNote = noteData is Map &&
        (noteData['rating'] != null ||
            noteData['mood'] != null ||
            (noteData['notes']?.toString().isNotEmpty ?? false));

    // Filter bookings by day (client-side; list is usually small)
    final dayBookings = <Map<String, dynamic>>[];
    for (final b in (bookingsAsync.valueOrNull ?? const [])) {
      final s = b.date.toLocal();
      if (s.year == day.year && s.month == day.month && s.day == day.day) {
        dayBookings.add({
          'id': b.id,
          'title': b.title.isNotEmpty ? b.title : (b.serviceName.isNotEmpty ? b.serviceName : 'Reserva'),
          'start_time_utc': b.date.toUtc().toIso8601String(),
          'duration_minutes': b.durationMinutes,
          'status': b.status.label,
          'client_name': b.client.name,
          'client_image': b.client.image,
          'time_local': '${s.hour.toString().padLeft(2, '0')}:${s.minute.toString().padLeft(2, '0')}',
        });
      }
    }

    final blocks = blocksAsync.valueOrNull ?? const [];

    // Scheduled calls for the day overlap as "events" in the timeline.
    final callsAsync = ref.watch(scheduledCallsForDayProvider(day));
    final dayCalls = <Map<String, dynamic>>[];
    for (final c in (callsAsync.valueOrNull ?? const [])) {
      final startRaw = c['start_time']?.toString();
      if (startRaw == null) continue;
      final endRaw = c['end_time']?.toString();
      DateTime? s = DateTime.tryParse(startRaw);
      DateTime? e = endRaw != null ? DateTime.tryParse(endRaw) : null;
      if (s == null) continue;
      final dur = e != null
          ? e.difference(s).inMinutes.clamp(5, 600)
          : 30;
      dayCalls.add({
        'id': c['id'],
        'title': c['title'] ?? 'Llamada',
        'start_time_utc': s.toUtc().toIso8601String(),
        'duration_minutes': dur,
        '_kind': 'call',
        'is_video': c['is_video'] == true,
      });
    }

    // Days that have at least one booking — used for red dot indicator.
    final busyDays = <String>{};
    for (final b in (bookingsAsync.valueOrNull ?? const [])) {
      final d = b.date.toLocal();
      busyDays.add('${d.year}-${d.month}-${d.day}');
    }

    return Column(
      children: [
        _buildDateStrip(context, isDark, busyDays),
        _buildNotesHint(context, isDark, hasNote),
        Expanded(
          child: switch (bookingsAsync) {
            AsyncError(:final error) => Center(
                child: Text(
                  'Error cargando reservas: $error',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
                ),
              ),
            // First load with no data yet: show spinner
            AsyncLoading() when bookingsAsync.valueOrNull == null =>
              const Center(child: CircularProgressIndicator()),
            // Data available (or silent reload): always show timeline
            _ => _buildTimeline(
                context, ref, isDark,
                [...dayBookings, ...dayCalls],
                blocks.cast<Map<String, dynamic>>(),
              ),
          },
        ),
      ],
    );
  }

  // Discoverable affordance: a discreet chip just under the date strip that
  // invites the owner to rate/annotate the current day. Also serves as the
  // visible indicator when a note already exists.
  Widget _buildNotesHint(BuildContext context, bool isDark, bool hasNote) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
      child: GestureDetector(
        onTap: onOpenNotes,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: hasNote
                ? CkColors.warning500.withValues(alpha: 0.12)
                : (isDark
                    ? CkColors.neutral0.withValues(alpha: 0.04)
                    : CkColors.neutral0),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hasNote
                  ? CkColors.warning500.withValues(alpha: 0.35)
                  : (isDark
                      ? CkColors.neutral0.withValues(alpha: 0.08)
                      : CkColors.neutral200),
            ),
          ),
          child: Row(
            children: [
              Icon(
                hasNote ? Icons.star : HugeIcons.strokeRoundedNote03,
                size: 15,
                color: hasNote
                    ? CkColors.warning500
                    : (isDark ? CkColors.white54 : CkColors.neutral600),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hasNote
                      ? 'Reseña del día guardada · Toca para editar'
                      : '¿Cómo fue este día?  ·  Doble-tap en el día para abrir',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: hasNote
                        ? CkColors.warning700
                        : (isDark ? CkColors.white70 : CkColors.neutral700),
                  ),
                ),
              ),
              Icon(
                HugeIcons.strokeRoundedArrowRight01,
                size: 14,
                color: hasNote
                    ? CkColors.warning500
                    : (isDark ? CkColors.white38 : CkColors.neutral400),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Horizontal day strip — 14 days centered on the selected day so the user
  // can see past/future context without hitting the edges.
  Widget _buildDateStrip(BuildContext context, bool isDark, Set<String> busyDays) {
    final today = DateTime.now();
    final days = List.generate(
      14,
      (i) => DateTime(day.year, day.month, day.day - 5 + i),
    );
    return SizedBox(
      height: 76,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        scrollDirection: Axis.horizontal,
        itemCount: days.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final d = days[i];
          final active = d.year == day.year && d.month == day.month && d.day == day.day;
          final isToday = d.year == today.year && d.month == today.month && d.day == today.day;
          final isWeekend = d.weekday == 6 || d.weekday == 7;
          final hasBusy = busyDays.contains('${d.year}-${d.month}-${d.day}');
          return GestureDetector(
            onTap: () => onDayChange(d),
            onDoubleTap: () {
              // First ensure this day is the active one, then open the notes
              // sheet. Double-tap on any day = jump there AND open journal.
              if (!active) onDayChange(d);
              onOpenNotes();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              width: 52,
              decoration: BoxDecoration(
                gradient: active
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [CkColors.primary400, CkColors.primary500],
                      )
                    : null,
                color: active
                    ? null
                    : (isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral0),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: active
                      ? Colors.transparent
                      : (isDark
                            ? CkColors.neutral0.withValues(alpha: 0.08)
                            : CkColors.neutral200),
                ),
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: CkColors.primary500.withValues(alpha: 0.3),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _weekdayShort(d.weekday),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      color: active
                          ? CkColors.neutral0.withValues(alpha: 0.85)
                          : isWeekend
                              ? (isDark ? CkColors.white38 : CkColors.neutral400)
                              : (isDark ? CkColors.white60 : CkColors.neutral600),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${d.day}',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: active
                          ? CkColors.neutral0
                          : (isDark ? CkColors.neutral0 : CkColors.black87),
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (!active && (isToday || hasBusy))
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (isToday)
                          Container(
                            width: 5, height: 5,
                            decoration: const BoxDecoration(
                              color: CkColors.primary500,
                              shape: BoxShape.circle,
                            ),
                          ),
                        if (isToday && hasBusy) const SizedBox(width: 3),
                        if (hasBusy)
                          Container(
                            width: 5, height: 5,
                            decoration: const BoxDecoration(
                              color: CkColors.error500,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    )
                  else
                    const SizedBox(height: 5),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTimeline(
    BuildContext context,
    WidgetRef ref,
    bool isDark,
    List<Map<String, dynamic>> bookings,
    List<Map<String, dynamic>> blocks,
  ) {
    const startHour = 6;
    const endHour = 22;
    const hourHeight = 64.0;
    const topPad = 10.0;
    const totalHours = endHour - startHour + 1;
    const gridHeight = totalHours * hourHeight + topPad + 100;

    final events = <Map<String, dynamic>>[
      ...bookings.map((b) => {'_kind': 'booking', ...b}),
      ...blocks.map((b) => {'_kind': 'block', ...b}),
    ];

    // Build event positioned widgets inside the same Stack as the grid.
    final eventWidgets = <Widget>[];
    for (final e in events) {
      final start = DateTime.parse(
        (e['_kind'] == 'block' ? e['instance_start'] : e['start_time_utc']).toString(),
      ).toLocal();
      final end = e['_kind'] == 'block'
          ? DateTime.parse(e['instance_end'].toString()).toLocal()
          : start.add(Duration(minutes: (e['duration_minutes'] as num?)?.toInt() ?? 60));

      if (start.hour >= endHour || end.hour < startHour) continue;

      final clampedStartH = start.hour.clamp(startHour, endHour);
      final clampedStartM = start.hour < startHour ? 0 : start.minute;
      final topMin = (clampedStartH - startHour) * 60 + clampedStartM;
      final durMin = end.difference(start).inMinutes.clamp(20, 24 * 60);
      final top = topPad + (topMin / 60.0) * hourHeight;
      final height = (durMin / 60.0) * hourHeight - 4;

      eventWidgets.add(Positioned(
        top: top,
        left: 64,   // aligns with column start (48 label + 16 pad)
        right: 0,
        height: height,
        child: _buildEventCard(context, e),
      ));
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 100),
      child: SizedBox(
        height: gridHeight,
        child: Stack(
          children: [
            // Hour rows
            Column(
              children: [
                const SizedBox(height: topPad),
                for (int h = startHour; h <= endHour; h++)
                  SizedBox(
                    height: hourHeight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(width: 16),
                        SizedBox(
                          width: 48,
                          child: Text(
                            '${h.toString().padLeft(2, '0')}:00',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 11,
                              color: CkColors.neutral500,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => CreateBlockSheet.show(
                              context,
                              businessId: businessId,
                              initialStart: DateTime(day.year, day.month, day.day, h),
                            ),
                            child: Container(
                              decoration: BoxDecoration(
                                border: Border(
                                  top: BorderSide(
                                    color: isDark
                                        ? CkColors.neutral0.withValues(alpha: 0.06)
                                        : CkColors.neutral200,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                      ],
                    ),
                  ),
              ],
            ),

            // Events — positioned inside the same Stack, scroll together
            ...eventWidgets,
          ],
        ),
      ),
    );
  }

  Widget _buildEventCard(BuildContext context, Map<String, dynamic> e) {
    final kind = e['_kind'];
    final isBooking = kind == 'booking';
    final isCall = kind == 'call';
    final blockType = (e['block_type'] ?? 'personal').toString();

    Color color;
    IconData icon;
    if (isCall) {
      color = CkColors.secondary500;
      icon = e['is_video'] == true
          ? HugeIcons.strokeRoundedVideo01
          : HugeIcons.strokeRoundedCall02;
    } else if (isBooking) {
      color = CkColors.info500;
      icon = HugeIcons.strokeRoundedCalendar03;
    } else {
      switch (blockType) {
        case 'meeting':
          color = CkColors.success500;
          icon = HugeIcons.strokeRoundedUserGroup;
          break;
        case 'vacation':
          color = CkColors.warning500;
          icon = HugeIcons.strokeRoundedBeach;
          break;
        case 'schedule_override':
          color = CkColors.error500;
          icon = HugeIcons.strokeRoundedClock01;
          break;
        default:
          color = CkColors.primary500;
          icon = HugeIcons.strokeRoundedUser;
      }
    }

    return GestureDetector(
      onTap: () {
        if (isBooking) {
          final id = e['id']?.toString();
          if (id != null) context.push('/business/bookings/$id');
          return;
        }
        CreateBlockSheet.show(
          context,
          businessId: businessId,
          initialStart: day,
          existing: e,
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(8),
          border: Border(left: BorderSide(color: color, width: 3)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    e['title']?.toString() ?? (isBooking ? 'Reserva' : 'Bloqueo'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                  if (isBooking) ...[
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (e['time_local'] != null) e['time_local'].toString(),
                        if (e['duration_minutes'] != null) '${e['duration_minutes']}min',
                        if (e['client_name']?.toString().isNotEmpty == true) e['client_name'].toString(),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: color.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _weekdayShort(int weekday) {
    const labels = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
    return labels[(weekday - 1) % 7];
  }
}
