import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import '../../services/scheduled_calls_service.dart';
import 'sheets/schedule_call_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Embeddable section "Llamadas programadas" — list of upcoming calls + FAB
/// to schedule a new one.
class ScheduledCallsWidget extends ConsumerWidget {
  final int businessId;
  final bool compact;

  const ScheduledCallsWidget({
    super.key,
    required this.businessId,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(upcomingScheduledCallsProvider);
    final primary = Theme.of(context).colorScheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Row(
            children: [
              Icon(HugeIcons.strokeRoundedCall02, size: 18, color: primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Llamadas programadas',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              IconButton(
                tooltip: 'Agendar',
                onPressed: () async {
                  final ok = await ScheduleCallSheet.show(context,
                      businessId: businessId);
                  if (ok == true) ref.invalidate(upcomingScheduledCallsProvider);
                },
                icon: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.add, color: CkColors.neutral0, size: 20),
                ),
              ),
            ],
          ),
        ),
        async.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Error: $e',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: CkColors.error500)),
          ),
          data: (items) {
            if (items.isEmpty) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: DsEmptyState.withAction(
                  icon: HugeIcons.strokeRoundedCalendarAdd02,
                  text: 'Sin llamadas pendientes',
                  hint: 'Agenda un recordatorio con un contacto',
                  actionLabel: 'Agendar',
                  onAction: () async {
                    final ok = await ScheduleCallSheet.show(context,
                        businessId: businessId);
                    if (ok == true) {
                      ref.invalidate(upcomingScheduledCallsProvider);
                    }
                  },
                ),
              );
            }
            final list = compact ? items.take(3).toList() : items;
            return Column(
              children: [
                for (final c in list)
                  _CallTile(
                    row: c,
                    onCancel: () async {
                      final id = c['id']?.toString();
                      if (id == null) return;
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (_) => AlertDialog(
                          title: const Text('Cancelar recordatorio'),
                          content: const Text('¿Seguro? Esta acción no se puede deshacer.'),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('No')),
                            FilledButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('Sí, cancelar')),
                          ],
                        ),
                      );
                      if (confirm != true) return;
                      final ok = await ref
                          .read(scheduledCallsServiceProvider)
                          .cancel(id);
                      if (!context.mounted) return;
                      if (ok) {
                        ref.invalidate(upcomingScheduledCallsProvider);
                        AppToast.show(context,
                            title: 'Cancelado',
                            description: 'Recordatorio eliminado.');
                      } else {
                        AppToast.showError(context,
                            title: 'Error',
                            description: 'No se pudo cancelar.');
                      }
                    },
                  ),
                if (compact && items.length > 3)
                  TextButton(
                    onPressed: () {}, // list-all screen hook — future iteration
                    child: Text('Ver ${items.length - 3} más',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13)),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _CallTile extends StatelessWidget {
  final Map<String, dynamic> row;
  final VoidCallback onCancel;
  const _CallTile({required this.row, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    final title = (row['title'] ?? 'Llamada').toString();
    final startIso = (row['start_time'] ?? '').toString();
    final contact = row['contact'] as Map?;
    final contactName = contact != null
        ? [contact['first_name'] ?? '', contact['last_name'] ?? '']
            .where((s) => s.toString().isNotEmpty)
            .join(' ')
            .trim()
        : '';
    DateTime? start;
    try {
      start = DateTime.parse(startIso).toLocal();
    } catch (_) {}
    final isVideo = row['is_video'] == true;
    final primary = Theme.of(context).colorScheme.primary;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: primary.withValues(alpha: 0.15)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              isVideo
                  ? HugeIcons.strokeRoundedVideo01
                  : HugeIcons.strokeRoundedCall02,
              color: primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 14, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  [
                    if (contactName.isNotEmpty) contactName,
                    if (start != null) _fmt(start),
                  ].join(' · '),
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? CkColors.white70
                          : CkColors.black54),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Cancelar',
            icon: Icon(Icons.close, size: 18, color: CkColors.error500.withValues(alpha: 0.7)),
            onPressed: onCancel,
          ),
        ],
      ),
    );
  }

  String _fmt(DateTime d) {
    const meses = ['Ene','Feb','Mar','Abr','May','Jun','Jul','Ago','Sep','Oct','Nov','Dic'];
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${meses[d.month - 1]} · $hh:$mm';
  }
}

