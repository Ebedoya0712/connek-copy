import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connek_frontend/core/constants/connek_icons.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_service_sheet.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_proposal_sheet.dart';
import 'package:connek_frontend/features/sell/presentation/views/finances/business_invoice_sheet.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_sheet_create_lead.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_sheet_create_booking.dart';
import 'package:connek_frontend/features/sell/presentation/widgets/speed_dial_fab.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class QuickActionsFAB extends ConsumerWidget {
  const QuickActionsFAB({super.key});

  void _openAction(BuildContext context, Widget sheet) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (context) => sheet,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationProvider).valueOrNull ?? const {};

    return BusinessSpeedDialFab(
      options: [
        SpeedDialOption(
          label: t['business_fab_booking'] ?? 'Reserva',
          icon: ConnekIcons.booking,
          color: CkColors.warning500,
          onTap: () => _openAction(context, const BusinessSheetCreateBooking()),
        ),
        SpeedDialOption(
          label: t['business_fab_event'] ?? 'Evento',
          icon: ConnekIcons.eventAdd,
          color: CkColors.warning500,
          onTap: () =>
              _openAction(context, const BusinessServiceSheet(type: 'event')),
        ),
        SpeedDialOption(
          label: t['business_fab_service'] ?? 'Servicio',
          icon: ConnekIcons.service,
          color: Colors.indigoAccent,
          onTap: () =>
              _openAction(context, const BusinessServiceSheet(type: 'service')),
        ),
        SpeedDialOption(
          label: t['business_fab_quote'] ?? 'Cotización',
          icon: ConnekIcons.money,
          color: Colors.deepPurpleAccent,
          onTap: () => _openAction(context, const BusinessProposalSheet()),
        ),
        SpeedDialOption(
          label: t['business_fab_invoice'] ?? 'Factura',
          icon: ConnekIcons.invoice,
          color: CkColors.info500,
          onTap: () => _openAction(context, const BusinessInvoiceSheet()),
        ),
        SpeedDialOption(
          label: t['business_fab_client'] ?? 'Cliente',
          icon: ConnekIcons.userAdd,
          color: CkColors.success500,
          onTap: () => _openAction(context, const BusinessSheetCreateLead()),
        ),
      ],
    );
  }
}
