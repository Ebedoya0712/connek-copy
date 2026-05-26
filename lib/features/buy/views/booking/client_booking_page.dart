import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/ui/animations/animations.dart';
import 'package:connek_frontend/core/utils/display.dart';
import 'package:connek_frontend/features/booking/models/booking_model.dart';
import 'package:connek_frontend/features/booking/providers/booking_provider.dart';
import 'package:connek_frontend/features/booking/views/booking_details_page.dart';
import 'package:connek_frontend/features/buy/widgets/client_booking_calendar.dart';

/// # ClientDashboardBooking
///
/// Page de reservas del cliente. Composicion pura con DS:
///
/// - `EmptySpace` + page title.
/// - `DsFilterChips` con 3 opciones: Upcoming / Past / Calendar.
/// - Lista con `DsActionListCard` (avatar + service + date + chevron).
/// - Estado vacio con `DsEmptyState`.
/// - `ConnekSheet.attach` para abrir el detalle como sheet via `?id=X`.
class ClientDashboardBooking extends ConsumerStatefulWidget {
  const ClientDashboardBooking({super.key});

  @override
  ConsumerState<ClientDashboardBooking> createState() =>
      _ClientDashboardBookingState();
}

class _ClientDashboardBookingState
    extends ConsumerState<ClientDashboardBooking> {
  String _filter = 'upcoming';
  late final _sheet = ConnekSheet.attach(this, paramKey: 'id');

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.invalidate(bookingListProvider('client')));
  }

  @override
  Widget build(BuildContext context) {
    _sheet.sync(
      context,
      builder: (id) => BookingDetailsPage(
        bookingId: id,
        isClientView: true,
        inSheet: true,
      ),
    );

    final bookingsAsync = ref.watch(bookingListProvider('client'));
    final t = ref.watch(translationProvider).value ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final mutedColor =
        isDark ? CkColors.neutral0.withValues(alpha: 0.5) : CkColors.neutral500;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: CkPageEntry(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: AppBreakpoints.ultraWide),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const EmptySpace(),

              // ── Page title + subtitle ─────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  CkSpacing.sp5,
                  0,
                  CkSpacing.sp5,
                  CkSpacing.sp4,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t['my_bookings'] ?? 'Bookings',
                      style: TextStyle(
                        fontFamily: 'GoogleSansFlex',
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: CkSpacing.sp2),
                    Text(
                      t['my_bookings_subtitle'] ??
                          'Realiza y visualiza el pago de las facturas que te envian.',
                      style: TextStyle(
                        fontFamily: 'GoogleSansFlex',
                        fontSize: 13,
                        color: mutedColor,
                      ),
                    ),
                  ],
                ),
              ),

              // ── Filter pills ──────────────────────────────────────────
              DsFilterChips<String>(
                selected: _filter,
                onChanged: (v) => setState(() => _filter = v),
                options: [
                  DsFilterOption(
                    value: 'upcoming',
                    label: t['client_bookings_upcoming'] ?? 'Upcoming',
                  ),
                  DsFilterOption(
                    value: 'past',
                    label: t['client_bookings_past'] ?? 'Past',
                  ),
                  DsFilterOption(
                    value: 'agenda',
                    label: t['client_bookings_agenda'] ?? 'Calendar',
                  ),
                ],
              ),
              const SizedBox(height: CkSpacing.sp5),

              // ── Content ───────────────────────────────────────────────
              Expanded(
                child: _filter == 'agenda'
                    ? const ClientBookingCalendar()
                    : RefreshIndicator(
                        onRefresh: () async {
                          ref.invalidate(bookingListProvider('client'));
                          try {
                            await ref.read(bookingListProvider('client').future);
                          } catch (_) {}
                        },
                        child: bookingsAsync.when(
                          loading: () => _buildSkeleton(),
                          error: (err, _) => ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              const SizedBox(height: CkSpacing.sp8),
                              DsErrorState(
                                text: 'Error al cargar',
                                detail: err.toString(),
                                onRetry: () => ref
                                    .invalidate(bookingListProvider('client')),
                              ),
                            ],
                          ),
                          data: (bookings) => _buildList(context, bookings),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildList(BuildContext context, List<BookingModel> bookings) {
    final now = DateTime.now();
    final filtered = bookings.where((b) {
      if (_filter == 'upcoming') return b.date.isAfter(now);
      return b.date.isBefore(now);
    }).toList();

    if (_filter == 'upcoming') {
      filtered.sort((a, b) => a.date.compareTo(b.date));
    } else {
      filtered.sort((a, b) => b.date.compareTo(a.date));
    }

    if (filtered.isEmpty) return _buildEmpty();

    final locale = ref.watch(localeProvider);
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(
        CkSpacing.sp5,
        CkSpacing.sp3,
        CkSpacing.sp5,
        100,
      ),
      itemCount: filtered.length,
      separatorBuilder: (_, _) => const SizedBox(height: CkSpacing.sp4),
      itemBuilder: (context, index) {
        final b = filtered[index];
        final dateStr = formatDisplayDate(b.date, locale: locale);
        final timeStr = DateFormat('HH:mm').format(b.date);
        return DsActionListCard(
          leading: DsActionLeadingAvatar(
            imageUrl: b.agent.image.isNotEmpty ? b.agent.image : null,
            fallbackText:
                b.agent.name.isNotEmpty ? b.agent.name : b.serviceName,
          ),
          title: b.agent.name.isNotEmpty ? b.agent.name : b.serviceName,
          subtitle: b.serviceName,
          footerIcon: HugeIcons.strokeRoundedCalendar03,
          footerText: '$dateStr · $timeStr',
          trailing: const DsActionTrailingChevron(),
          onTap: () => context.go('/client/booking?id=${b.id}'),
        );
      },
    );
  }

  Widget _buildSkeleton() {
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(
        CkSpacing.sp5,
        CkSpacing.sp3,
        CkSpacing.sp5,
        100,
      ),
      itemCount: 4,
      separatorBuilder: (_, _) => const SizedBox(height: CkSpacing.sp4),
      itemBuilder: (_, _) => const DsActionListCardSkeleton(),
    );
  }

  Widget _buildEmpty() {
    final emptyText = _filter == 'upcoming'
        ? 'No tienes reservas próximas'
        : 'No tienes reservas pasadas';
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(
        CkSpacing.sp7,
        CkSpacing.sp8,
        CkSpacing.sp7,
        100,
      ),
      children: [
        DsEmptyState.withAction(
          icon: HugeIcons.strokeRoundedCalendar03,
          text: emptyText,
          hint: 'Tus reservas aparecerán aquí cuando agendes un servicio.',
          actionLabel: 'Buscar servicios',
          onAction: () => context.go('/'),
        ),
      ],
    );
  }
}
