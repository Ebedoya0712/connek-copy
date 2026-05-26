import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/utils/display.dart';
import 'package:connek_frontend/features/booking/models/booking_model.dart';
import 'package:connek_frontend/features/booking/providers/booking_provider.dart';
import 'package:connek_frontend/features/booking/views/booking_details_page.dart';
import 'package:connek_frontend/features/booking/widgets/appointment_card.dart';
import 'package:connek_frontend/features/booking/widgets/booking_filter_chips.dart';

import '../../../../../core/ui/componentes/widgets/empty_space.dart';
import '../../providers/agenda_provider.dart';
import '../../providers/business_provider.dart';
import 'sheets/create_block_sheet.dart';

/// Business agenda — versión simple estilo Buy.
///
/// Tres tabs: Próximas / Pasadas / Calendario. Sin grid horario. Solo
/// aparecen cards cuando hay reservas o bloques reales en ese día.
/// Los bloques que el dueño crea (`+ Bloquear`) se muestran junto a
/// las reservas con un acento visual distinto.
class BusinessAgendaWidget extends ConsumerStatefulWidget {
  const BusinessAgendaWidget({super.key});

  @override
  ConsumerState<BusinessAgendaWidget> createState() =>
      _BusinessAgendaWidgetState();
}

class _BusinessAgendaWidgetState
    extends ConsumerState<BusinessAgendaWidget> {
  String _selectedFilter = 'upcoming'; // upcoming | past | agenda

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.invalidate(bookingListProvider('business')));
  }

  @override
  Widget build(BuildContext context) {
    final businessData = ref.watch(businessProvider).value;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final businessId = businessData?.businessProfile?['id'] as int?;
    final t = ref.watch(translationProvider).value ?? const {};

    if (businessId == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final mutedColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.5)
        : CkColors.neutral500;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const EmptySpace(),

              // ── Title + "+ Bloquear" CTA ────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        t['business_agenda_title'] ?? 'Mi Agenda',
                        style: TextStyle(
                          fontFamily: 'GoogleSansFlex',
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                          height: 1.1,
                        ),
                      ),
                    ),
                    _BlockButton(
                      onTap: () => CreateBlockSheet.show(
                        context,
                        businessId: businessId,
                        initialStart: DateTime.now(),
                      ),
                    ),
                  ],
                ),
              ),

              // ── Filtros (Próximas / Pasadas / Calendario) ───────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: BookingFilterChips(
                  selected: _selectedFilter,
                  onSelected: (v) => setState(() => _selectedFilter = v),
                  options: [
                    (
                      value: 'upcoming',
                      label: t['client_bookings_upcoming'] ?? 'Próximas',
                    ),
                    (
                      value: 'past',
                      label: t['client_bookings_past'] ?? 'Pasadas',
                    ),
                    (
                      value: 'agenda',
                      label: t['client_bookings_agenda'] ?? 'Calendario',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ── Contenido ────────────────────────────────────────────
              Expanded(
                child: _selectedFilter == 'agenda'
                    ? _CalendarBody(
                        businessId: businessId,
                        isDark: isDark,
                        textColor: textColor,
                        mutedColor: mutedColor,
                      )
                    : _ListBody(
                        businessId: businessId,
                        upcoming: _selectedFilter == 'upcoming',
                        isDark: isDark,
                        textColor: textColor,
                        mutedColor: mutedColor,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Item unificado (booking + block) ─────────────────────────────────────

class _AgendaItem {
  final DateTime start;
  final DateTime end;
  final String title;
  final String subtitle;
  final String? imageUrl;
  final Color accent;
  final bool isBlock;
  final BookingModel? booking;
  final Map<String, dynamic>? block;

  const _AgendaItem({
    required this.start,
    required this.end,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.isBlock,
    this.imageUrl,
    this.booking,
    this.block,
  });

  factory _AgendaItem.fromBooking(BookingModel b) => _AgendaItem(
        start: b.date,
        end: b.date.add(Duration(minutes: b.durationMinutes)),
        title: b.serviceName.isNotEmpty
            ? b.serviceName
            : (b.title.isNotEmpty ? b.title : 'Reserva'),
        subtitle: b.agent.name.isNotEmpty
            ? b.agent.name
            : '${b.durationMinutes} min',
        imageUrl: b.agent.image.isNotEmpty ? b.agent.image : null,
        accent: b.status.color,
        isBlock: false,
        booking: b,
      );

  factory _AgendaItem.fromBlock(Map<String, dynamic> raw) {
    final start = DateTime.tryParse(raw['start_time']?.toString() ?? '')
            ?.toLocal() ??
        DateTime.now();
    final end = DateTime.tryParse(raw['end_time']?.toString() ?? '')
            ?.toLocal() ??
        start.add(const Duration(hours: 1));
    final type = (raw['block_type'] ?? 'personal').toString();
    final accent = switch (type) {
      'meeting' => CkColors.info500,
      'vacation' => CkColors.success500,
      'schedule_override' => CkColors.warning500,
      _ => CkColors.secondary500,
    };
    return _AgendaItem(
      start: start,
      end: end,
      title: (raw['title'] ?? 'Bloqueo').toString(),
      subtitle: _typeLabel(type),
      accent: accent,
      isBlock: true,
      block: raw,
    );
  }

  static String _typeLabel(String t) => switch (t) {
        'meeting' => 'Reunión',
        'vacation' => 'Vacaciones',
        'schedule_override' => 'Horario especial',
        _ => 'Personal',
      };
}

// ─── List body (Próximas / Pasadas) ───────────────────────────────────────

class _ListBody extends ConsumerWidget {
  final int businessId;
  final bool upcoming;
  final bool isDark;
  final Color textColor;
  final Color mutedColor;

  const _ListBody({
    required this.businessId,
    required this.upcoming,
    required this.isDark,
    required this.textColor,
    required this.mutedColor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    // Rango amplio para traer bloques: 6 meses atrás / adelante.
    final rangeStart =
        upcoming ? DateTime(now.year, now.month, now.day) : now.subtract(const Duration(days: 180));
    final rangeEnd =
        upcoming ? now.add(const Duration(days: 180)) : now;

    final bookingsAsync = ref.watch(bookingListProvider('business'));
    final blocksAsync = ref.watch(blocksRangeProvider((
      businessId: businessId,
      start: rangeStart,
      end: rangeEnd,
    )));

    return bookingsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (bookings) {
        final blocks = blocksAsync.valueOrNull ?? const [];
        final items = <_AgendaItem>[
          ...bookings.map(_AgendaItem.fromBooking),
          ...blocks.map(_AgendaItem.fromBlock),
        ].where((it) {
          if (upcoming) return it.start.isAfter(now);
          return it.start.isBefore(now);
        }).toList();

        if (upcoming) {
          items.sort((a, b) => a.start.compareTo(b.start));
        } else {
          items.sort((a, b) => b.start.compareTo(a.start));
        }

        if (items.isEmpty) {
          return _EmptyState(
            upcoming: upcoming,
            isDark: isDark,
            textColor: textColor,
            mutedColor: mutedColor,
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, i) => _AgendaCard(item: items[i], ref: ref),
        );
      },
    );
  }
}

// ─── Calendar body ───────────────────────────────────────────────────────

class _CalendarBody extends ConsumerStatefulWidget {
  final int businessId;
  final bool isDark;
  final Color textColor;
  final Color mutedColor;

  const _CalendarBody({
    required this.businessId,
    required this.isDark,
    required this.textColor,
    required this.mutedColor,
  });

  @override
  ConsumerState<_CalendarBody> createState() => _CalendarBodyState();
}

class _CalendarBodyState extends ConsumerState<_CalendarBody> {
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final bookings =
        ref.watch(bookingListProvider('business')).valueOrNull ?? const [];

    // Trae bloques del mes visible.
    final monthStart = DateTime(_focusedDay.year, _focusedDay.month, 1);
    final monthEnd =
        DateTime(_focusedDay.year, _focusedDay.month + 1, 0, 23, 59);
    final blocks = ref
            .watch(blocksRangeProvider((
              businessId: widget.businessId,
              start: monthStart,
              end: monthEnd,
            )))
            .valueOrNull ??
        const [];

    final allItems = <_AgendaItem>[
      ...bookings.map(_AgendaItem.fromBooking),
      ...blocks.map(_AgendaItem.fromBlock),
    ];

    // Index por día (clave normalizada).
    final byDay = <DateTime, List<_AgendaItem>>{};
    for (final it in allItems) {
      final key = DateTime(it.start.year, it.start.month, it.start.day);
      byDay.putIfAbsent(key, () => []).add(it);
    }

    final selKey =
        DateTime(_selectedDay.year, _selectedDay.month, _selectedDay.day);
    final dayItems = (byDay[selKey] ?? const <_AgendaItem>[])
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));

    final cardBg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral1000.withValues(alpha: 0.07);

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor),
          ),
          child: TableCalendar<_AgendaItem>(
            firstDay: DateTime.utc(2023),
            lastDay: DateTime.utc(2032),
            focusedDay: _focusedDay,
            selectedDayPredicate: (d) => isSameDay(d, _selectedDay),
            calendarFormat: CalendarFormat.week,
            rowHeight: 44,
            daysOfWeekHeight: 22,
            availableCalendarFormats: const {CalendarFormat.week: 'Sem.'},
            onDaySelected: (sel, foc) => setState(() {
              _selectedDay = sel;
              _focusedDay = foc;
            }),
            onPageChanged: (foc) => setState(() => _focusedDay = foc),
            eventLoader: (day) {
              final k = DateTime(day.year, day.month, day.day);
              return byDay[k] ?? const [];
            },
            calendarBuilders: CalendarBuilders(
              markerBuilder: (ctx, day, events) {
                if (events.isEmpty) return null;
                final hasBooking = events.any((e) => !e.isBlock);
                return Positioned(
                  bottom: 4,
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: hasBooking
                          ? CkColors.error500
                          : CkColors.secondary500,
                      shape: BoxShape.circle,
                    ),
                  ),
                );
              },
            ),
            headerStyle: HeaderStyle(
              formatButtonVisible: false,
              titleCentered: true,
              titleTextStyle: TextStyle(
                fontFamily: 'GoogleSansFlex',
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
                color: CkColors.primary500.withValues(alpha: 0.25),
                shape: BoxShape.circle,
              ),
              selectedDecoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [CkColors.primary500, CkColors.primary700],
                ),
                shape: BoxShape.circle,
              ),
              todayTextStyle: const TextStyle(
                fontFamily: 'GoogleSansFlex',
                fontWeight: FontWeight.w700,
                color: CkColors.primary500,
              ),
              selectedTextStyle: const TextStyle(
                fontFamily: 'GoogleSansFlex',
                fontWeight: FontWeight.w700,
                color: CkColors.neutral0,
              ),
              defaultTextStyle: TextStyle(
                fontFamily: 'GoogleSansFlex',
                color: isDark ? CkColors.neutral0 : CkColors.black87,
              ),
              weekendTextStyle: TextStyle(
                fontFamily: 'GoogleSansFlex',
                color: isDark ? CkColors.white54 : CkColors.black45,
              ),
              outsideTextStyle: TextStyle(
                fontFamily: 'GoogleSansFlex',
                color: isDark ? CkColors.white24 : CkColors.black26,
              ),
              markersMaxCount: 1,
            ),
            daysOfWeekStyle: DaysOfWeekStyle(
              weekdayStyle: TextStyle(
                fontFamily: 'GoogleSansFlex',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark ? CkColors.white60 : CkColors.black54,
              ),
              weekendStyle: TextStyle(
                fontFamily: 'GoogleSansFlex',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark ? CkColors.white38 : CkColors.black38,
              ),
            ),
          ),
        ),
        Expanded(
          child: dayItems.isEmpty
              ? _EmptyDay(
                  day: _selectedDay,
                  isDark: isDark,
                  textColor: widget.textColor,
                  mutedColor: widget.mutedColor,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                  itemCount: dayItems.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _AgendaCard(item: dayItems[i], ref: ref),
                ),
        ),
      ],
    );
  }
}

// ─── Card ─────────────────────────────────────────────────────────────────

class _AgendaCard extends StatelessWidget {
  final _AgendaItem item;
  final WidgetRef ref;

  const _AgendaCard({required this.item, required this.ref});

  @override
  Widget build(BuildContext context) {
    if (item.isBlock) {
      return _BlockTile(item: item);
    }
    final locale = ref.watch(localeProvider);
    final dateStr = formatDisplayDate(item.start, locale: locale);
    final timeStr = DateFormat('HH:mm').format(item.start);

    return AppointmentCard(
      title: item.title,
      subtitle: item.subtitle,
      dateLabel: '$dateStr · $timeStr',
      imageUrl: item.imageUrl,
      onTap: () => _openBooking(context, item.booking!.id),
    );
  }

  void _openBooking(BuildContext context, String id) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.88,
        child: ClipRRect(
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(20)),
          child: BookingDetailsPage(
            bookingId: id,
            isClientView: false,
            inSheet: true,
          ),
        ),
      ),
    );
  }
}

class _BlockTile extends StatelessWidget {
  final _AgendaItem item;
  const _BlockTile({required this.item});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final mutedColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.5)
        : CkColors.neutral500;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border(left: BorderSide(color: item.accent, width: 3)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(
              DateFormat('HH:mm').format(item.start),
              style: TextStyle(
                fontFamily: 'GoogleSansFlex',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: item.accent,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: TextStyle(
                    fontFamily: 'GoogleSansFlex',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.subtitle} · ${DateFormat('HH:mm').format(item.end)}',
                  style: TextStyle(
                    fontFamily: 'GoogleSansFlex',
                    fontSize: 12,
                    color: mutedColor,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            HugeIcons.strokeRoundedLockKey,
            size: 16,
            color: mutedColor,
          ),
        ],
      ),
    );
  }
}

// ─── "+ Bloquear" pill ───────────────────────────────────────────────────

class _BlockButton extends StatelessWidget {
  final VoidCallback onTap;
  const _BlockButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: onTap,
      icon: const Icon(HugeIcons.strokeRoundedAdd01, size: 16),
      label: const Text(
        'Bloquear',
        style: TextStyle(
          fontFamily: 'GoogleSansFlex',
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: CkColors.primary500,
        foregroundColor: CkColors.neutral0,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
        ),
      ),
    );
  }
}

// ─── Empty states ────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final bool upcoming;
  final bool isDark;
  final Color textColor;
  final Color mutedColor;

  const _EmptyState({
    required this.upcoming,
    required this.isDark,
    required this.textColor,
    required this.mutedColor,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              HugeIcons.strokeRoundedCalendar03,
              size: 64,
              color: mutedColor,
            ),
            const SizedBox(height: 20),
            Text(
              upcoming
                  ? 'No tienes nada agendado'
                  : 'Sin actividad pasada',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'GoogleSansFlex',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              upcoming
                  ? 'Las reservas que recibas y los bloqueos que crees aparecerán acá.'
                  : 'Aún no hay reservas o bloqueos pasados que mostrar.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'GoogleSansFlex',
                fontSize: 13,
                color: mutedColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyDay extends StatelessWidget {
  final DateTime day;
  final bool isDark;
  final Color textColor;
  final Color mutedColor;

  const _EmptyDay({
    required this.day,
    required this.isDark,
    required this.textColor,
    required this.mutedColor,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            HugeIcons.strokeRoundedCalendar01,
            size: 48,
            color: mutedColor,
          ),
          const SizedBox(height: 12),
          Text(
            'Sin actividad el ${DateFormat('d MMMM', 'es').format(day)}',
            style: TextStyle(
              fontFamily: 'GoogleSansFlex',
              fontSize: 14,
              color: mutedColor,
            ),
          ),
        ],
      ),
    );
  }
}
