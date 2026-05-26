import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/features/booking/models/booking_model.dart';
import 'package:connek_frontend/features/booking/providers/booking_provider.dart';
import 'package:connek_frontend/features/booking/views/booking_details_page.dart';
import 'package:connek_frontend/features/booking/widgets/appointment_card.dart';
import 'package:connek_frontend/features/booking/widgets/booking_filter_chips.dart';
import 'package:connek_frontend/core/ui/componentes/typography.dart';
import 'package:connek_frontend/core/ui/componentes/layout/buttons.dart';
import 'package:connek_frontend/core/ui/componentes/form/inputs.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../sheets/business_sheet_create_booking.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessBookingsWidget extends ConsumerStatefulWidget {
  const BusinessBookingsWidget({super.key});

  @override
  ConsumerState<BusinessBookingsWidget> createState() =>
      _BusinessBookingsWidgetState();
}

class _BusinessBookingsWidgetState
    extends ConsumerState<BusinessBookingsWidget> {
  String _selectedFilter = 'Todos';
  final TextEditingController _searchController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    // ignore: unused_local_variable
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bookingsAsync = ref.watch(bookingListProvider('business'));
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 140, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              AppText.h2(t['business_bookings_title'] ?? 'Reservas'),
              AppButton.outline(
                text: t['business_bookings_register'] ?? 'Registrar',
                icon: HugeIcons.strokeRoundedAdd01,
                onPressed: () => _showCreateBookingSheet(context),
              ),
            ],
          ),
          const SizedBox(height: 8),
          AppText.p(
            t['business_bookings_subtitle'] ??
                'Encuentra a todos tus clientes activos.',
            style: const TextStyle(color: CkColors.neutral500),
          ),
          const SizedBox(height: 24),

          // Search
          AppInput.text(
            controller: _searchController,
            placeholder:
                t['business_bookings_search_hint'] ?? 'Buscar reservaciones',
            leading: const Padding(
              padding: EdgeInsets.all(8.0),
              child: Icon(HugeIcons.strokeRoundedSearch01, size: 18, color: CkColors.neutral500),
            ),
          ),
          const SizedBox(height: 20),

          // Filters — estilo screenshot (pill activo azul, resto gris)
          BookingFilterChips(
            selected: _selectedFilter,
            onSelected: (v) => setState(() => _selectedFilter = v),
            options: [
              (
                value: t['business_status_all'] ?? 'Todos',
                label: t['business_status_all'] ?? 'Todos'
              ),
              (
                value: t['business_status_upcoming'] ?? 'Próximas',
                label: t['business_status_upcoming'] ?? 'Próximas'
              ),
              (
                value: t['business_status_completed'] ?? 'Completada',
                label: t['business_status_completed'] ?? 'Completada'
              ),
              (
                value: t['business_status_cancelled'] ?? 'Canceladas',
                label: t['business_status_cancelled'] ?? 'Canceladas'
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Booking List
          bookingsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, st) => Center(child: Text('Error: $err')),
            data: (bookings) {
              final filtered = bookings.where((bk) {
                if (_selectedFilter == (t['business_status_all'] ?? 'Todos')) {
                  return true;
                }
                if (_selectedFilter ==
                    (t['business_status_upcoming'] ?? 'Próximas')) {
                  return bk.status == BookingStatus.confirmed ||
                      bk.status == BookingStatus.pending;
                }
                if (_selectedFilter ==
                    (t['business_status_completed'] ?? 'Completada')) {
                  return bk.status == BookingStatus.completed;
                }
                if (_selectedFilter ==
                    (t['business_status_cancelled'] ?? 'Canceladas')) {
                  return bk.status == BookingStatus.cancelled;
                }
                return true;
              }).toList();

              if (filtered.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(40),
                    child: AppText.p(
                      t['business_bookings_empty'] ??
                          'No se encontraron reservas.',
                    ),
                  ),
                );
              }

              return Column(
                children: [
                  for (final bk in filtered) ...[
                    _buildBookingTile(context, bk),
                    const SizedBox(height: 12),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _buildBookingTile(BuildContext context, BookingModel bk) {
    final dateStr = DateFormat('MMM d, yyyy').format(bk.date);
    final timeStr = DateFormat('HH:mm').format(bk.date);
    final clientName = bk.client.name.isNotEmpty ? bk.client.name : 'Cliente';
    final serviceName =
        bk.serviceName.isNotEmpty ? bk.serviceName : 'Servicio';

    return AppointmentCard(
      title: clientName,
      subtitle: serviceName,
      dateLabel: '$dateStr · $timeStr',
      imageUrl: bk.client.image.isNotEmpty ? bk.client.image : null,
      onTap: () {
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
                bookingId: bk.id,
                isClientView: false,
                inSheet: true,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilterChip(String label) {
    final theme = ShadTheme.of(context);
    final isSelected = _selectedFilter == label;
    return GestureDetector(
      onTap: () => setState(() => _selectedFilter = label),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.primary
              : theme.colorScheme.muted,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected
                ? theme.colorScheme.primaryForeground
                : theme.colorScheme.mutedForeground,
            fontWeight: FontWeight.w500,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  void _showCreateBookingSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const BusinessSheetCreateBooking(),
    );
  }
}

class _BookingCard extends ConsumerStatefulWidget {
  final BookingModel booking;
  final Map<String, dynamic> t;

  const _BookingCard({required this.booking, required this.t});

  @override
  ConsumerState<_BookingCard> createState() => _BookingCardState();
}

class _BookingCardState extends ConsumerState<_BookingCard> {
  bool _acting = false;

  Future<void> _doAction(Future<void> Function() action) async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  // Verb phrase: "[Client] solicitó un [service]"
  String _verbPhrase(BookingModel bk) {
    final service = bk.serviceName.isNotEmpty ? bk.serviceName : bk.title;
    final lower = service.toLowerCase();

    // Detect first word to pick the right verb
    final startsWithVowel = RegExp(r'^[aeiouáéíóúü]').hasMatch(lower);

    String verb;
    if (RegExp(r'\b(corte|masaje|sesión|visita|consulta|cita|clase|llamada)\b').hasMatch(lower)) {
      verb = 'agendó';
    } else if (RegExp(r'\b(diseño|instalación|montaje|reparación|arreglo)\b').hasMatch(lower)) {
      verb = 'solicitó';
    } else if (RegExp(r'\b(fotografía|foto|video|shooting)\b').hasMatch(lower)) {
      verb = 'reservó';
    } else {
      verb = 'solicitó';
    }

    final article = startsWithVowel ? 'un ' : 'un ';
    return '$verb $article$service';
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bk = widget.booking;
    final ctrl = ref.read(bookingUpdateProvider);

    final (Color statusColor, String statusLabel, IconData statusIcon) = switch (bk.status) {
      BookingStatus.pending    => (CkColors.warning500, 'Pendiente',   HugeIcons.strokeRoundedClock01),
      BookingStatus.confirmed  => (CkColors.primary500, 'Confirmada',  HugeIcons.strokeRoundedCheckmarkCircle02),
      BookingStatus.inProgress => (CkColors.secondary500, 'En progreso', HugeIcons.strokeRoundedPlay),
      BookingStatus.completed  => (CkColors.success500, 'Completada',  HugeIcons.strokeRoundedCheckmarkBadge01),
      BookingStatus.cancelled  => (CkColors.error500, 'Cancelada',   HugeIcons.strokeRoundedCancel01),
      BookingStatus.paid       => (CkColors.success500, 'Pagada',      HugeIcons.strokeRoundedDollarCircle),
      BookingStatus.noShow     => (CkColors.neutral500, 'No asistió',  HugeIcons.strokeRoundedUserRemove01),
    };

    final priceLabel = bk.quote != null
        ? (bk.quote!.amountCents > 0 ? bk.quote!.formattedPrice : 'Gratis')
        : (bk.price > 0 ? '\$${bk.price.toStringAsFixed(2)}' : 'Gratis');
    final hasPaid = bk.price > 0 || (bk.quote?.amountCents ?? 0) > 0;

    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final borderCol = isDark ? CkColors.neutral0.withValues(alpha: 0.07) : CkColors.neutral1000.withValues(alpha: 0.06);
    final subtitleCol = isDark ? CkColors.white38 : CkColors.black38;

    final actionable = bk.status == BookingStatus.pending || bk.status == BookingStatus.confirmed;

    return GestureDetector(
      onTap: () => context.push('/business/bookings/${bk.id}'),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderCol),
          boxShadow: isDark ? null : [
            BoxShadow(color: CkColors.neutral1000.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 2)),
          ],
        ),
        child: Row(children: [
          // ── Avatar ─────────────────────────────────────────
          Stack(clipBehavior: Clip.none, children: [
            Container(
              width: 42, height: 42,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: theme.colorScheme.muted,
                border: Border.all(color: statusColor.withValues(alpha: 0.45), width: 2),
              ),
              clipBehavior: Clip.antiAlias,
              child: bk.client.image.isNotEmpty
                  ? CachedNetworkImage(imageUrl: bk.client.image, fit: BoxFit.cover)
                  : Center(
                      child: Text(
                        bk.client.name.isNotEmpty ? bk.client.name[0].toUpperCase() : '?',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w700,
                            color: isDark ? CkColors.neutral0 : CkColors.black87),
                      ),
                    ),
            ),
            Positioned(bottom: -1, right: -1,
              child: Container(
                width: 15, height: 15,
                decoration: BoxDecoration(
                  color: statusColor, shape: BoxShape.circle,
                  border: Border.all(color: cardBg, width: 1.5),
                ),
                child: Icon(statusIcon, size: 7, color: CkColors.neutral0),
              ),
            ),
          ]),
          const SizedBox(width: 11),

          // ── Content (2 rows) ───────────────────────────────
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Row 1: name + price
                Row(children: [
                  Expanded(
                    child: Text(
                      bk.client.name.isNotEmpty ? bk.client.name : 'Cliente',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 14, fontWeight: FontWeight.w700,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral900,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    priceLabel,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13, fontWeight: FontWeight.w700,
                      color: hasPaid ? CkColors.primary500 : subtitleCol,
                    ),
                  ),
                ]),
                const SizedBox(height: 2),
                // Row 2: verb phrase + date inline
                Row(children: [
                  Flexible(
                    child: Text(
                      _verbPhrase(bk),
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 12, color: isDark ? CkColors.white60 : CkColors.black54,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text('·', style: TextStyle(color: subtitleCol, fontSize: 12)),
                  const SizedBox(width: 6),
                  Icon(HugeIcons.strokeRoundedCalendar01, size: 11, color: subtitleCol),
                  const SizedBox(width: 3),
                  Text(
                    DateFormat('d MMM · HH:mm', 'es').format(bk.date),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: subtitleCol, fontWeight: FontWeight.w500),
                  ),
                ]),
              ],
            ),
          ),

          // ── Inline actions ───────────────────────────────
          if (actionable) ...[
            const SizedBox(width: 8),
            _acting
                ? const Padding(
                    padding: EdgeInsets.all(8),
                    child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : Row(mainAxisSize: MainAxisSize.min, children: [
                    _InlineAction(
                      icon: HugeIcons.strokeRoundedCancel01,
                      color: CkColors.error500,
                      onTap: () => _doAction(() async {
                        final ok = await ctrl.cancelBooking(bk.id, 'business');
                        if (!ok && mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('No se pudo cancelar')),
                          );
                        }
                      }),
                    ),
                    const SizedBox(width: 6),
                    if (bk.status == BookingStatus.pending)
                      _InlineAction(
                        icon: HugeIcons.strokeRoundedCheckmarkCircle02,
                        color: CkColors.success500,
                        onTap: () => _doAction(() => ctrl.confirmBooking(bk.id, 'business')),
                        primary: true,
                      ),
                    if (bk.status == BookingStatus.confirmed)
                      _InlineAction(
                        icon: HugeIcons.strokeRoundedPlay,
                        color: CkColors.secondary500,
                        onTap: () => _doAction(() => ctrl.startService(bk.id, 'business')),
                        primary: true,
                      ),
                  ]),
          ],
        ]),
      ),
    );
  }

}

class _InlineAction extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool primary;

  const _InlineAction({
    required this.icon,
    required this.color,
    required this.onTap,
    this.primary = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 34, height: 34,
        decoration: BoxDecoration(
          color: color.withValues(alpha: primary ? 0.15 : 0.1),
          shape: BoxShape.circle,
          border: Border.all(color: color.withValues(alpha: primary ? 0.4 : 0.25), width: 1.2),
        ),
        child: Icon(icon, size: 16, color: color),
      ),
    );
  }
}

