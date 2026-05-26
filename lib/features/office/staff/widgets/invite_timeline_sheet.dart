import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import '../../services/office_staff_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Bottom-sheet timeline of every invite event for a given staff row.
class InviteTimelineSheet extends ConsumerWidget {
  final int staffId;
  final String title;

  const InviteTimelineSheet({
    super.key,
    required this.staffId,
    this.title = 'Historial de invitación',
  });

  static Future<void> show(BuildContext context, {required int staffId, String? title}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => InviteTimelineSheet(
        staffId: staffId,
        title: title ?? 'Historial de invitación',
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final svc = ref.watch(officeStaffServiceProvider);
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (_, controller) {
        return Container(
          decoration: const BoxDecoration(
            color: CkColors.neutral0,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: CkColors.neutral300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: CkColors.black87,
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: FutureBuilder<List<Map<String, dynamic>>>(
                  future: svc.getInviteEvents(staffId),
                  builder: (context, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final events = snap.data ?? [];
                    if (events.isEmpty) {
                      return Center(
                        child: Text(
                          'Sin eventos registrados',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral600),
                        ),
                      );
                    }
                    return ListView.separated(
                      controller: controller,
                      itemCount: events.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) => _EventTile(event: events[i]),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _EventTile extends StatelessWidget {
  final Map<String, dynamic> event;
  const _EventTile({required this.event});

  @override
  Widget build(BuildContext context) {
    final spec = _specFor((event['event_type'] ?? '').toString());
    final when = _formatRelative(event['created_at']);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CkColors.neutral50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CkColors.neutral200!),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: spec.color.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(spec.icon, size: 18, color: spec.color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  spec.label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: CkColors.black87,
                  ),
                ),
                if (when.isNotEmpty)
                  Text(
                    when,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      color: CkColors.neutral600,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  _EventSpec _specFor(String type) {
    switch (type) {
      case 'sent':
        return const _EventSpec(
          color: CkColors.info500,
          icon: HugeIcons.strokeRoundedSent,
          label: '📤 Enviada',
        );
      case 'resent':
        return const _EventSpec(
          color: CkColors.info500,
          icon: HugeIcons.strokeRoundedRefresh,
          label: '🔄 Reenviada',
        );
      case 'reminder_sent':
        return const _EventSpec(
          color: CkColors.warning500,
          icon: HugeIcons.strokeRoundedMail01,
          label: '📨 Recordatorio enviado',
        );
      case 'opened':
        return const _EventSpec(
          color: CkColors.secondary500,
          icon: HugeIcons.strokeRoundedEye,
          label: '👁️ Correo abierto',
        );
      case 'code_sent':
        return const _EventSpec(
          color: CkColors.info500,
          icon: HugeIcons.strokeRoundedPasswordValidation,
          label: '🔢 Código enviado',
        );
      case 'code_failed':
        return const _EventSpec(
          color: CkColors.error500,
          icon: HugeIcons.strokeRoundedAlert02,
          label: '⚠️ Código incorrecto',
        );
      case 'accepted':
        return const _EventSpec(
          color: CkColors.success500,
          icon: HugeIcons.strokeRoundedCheckmarkCircle02,
          label: '✅ Aceptada',
        );
      case 'cancelled':
        return const _EventSpec(
          color: CkColors.neutral400,
          icon: HugeIcons.strokeRoundedCancel01,
          label: '❌ Cancelada',
        );
      case 'expired':
        return const _EventSpec(
          color: CkColors.error500,
          icon: HugeIcons.strokeRoundedClock01,
          label: '⏰ Expirada',
        );
      default:
        return _EventSpec(
          color: CkColors.neutral500,
          icon: HugeIcons.strokeRoundedInformationCircle,
          label: type,
        );
    }
  }

  String _formatRelative(dynamic raw) {
    if (raw == null) return '';
    DateTime? dt;
    try {
      dt = DateTime.parse(raw.toString()).toLocal();
    } catch (_) {
      return raw.toString();
    }
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return 'hace unos segundos';
    if (diff.inMinutes < 60) return 'hace ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'hace ${diff.inHours} h';
    if (diff.inDays < 30) return 'hace ${diff.inDays} días';
    return '${dt.day}/${dt.month}/${dt.year}';
  }
}

class _EventSpec {
  final Color color;
  final IconData icon;
  final String label;
  const _EventSpec({required this.color, required this.icon, required this.label});
}
