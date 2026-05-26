import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:flutter/services.dart';

import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import '../../services/office_staff_service.dart';
import '../providers/pending_invites_provider.dart';
import '../widgets/invite_timeline_sheet.dart';
import '../widgets/staff_status_badge.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Full-screen page listing every pending / expired invite for the current
/// business, with per-row actions (Resend / Cancel / Timeline / Copy code).
class PendingInvitesPage extends ConsumerWidget {
  const PendingInvitesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final businessData = ref.watch(businessProvider);
    final bizId = businessData.maybeWhen(
      data: (d) => d.businessProfile?['id'] as int?,
      orElse: () => null,
    );

    return Scaffold(
      backgroundColor: CkColors.neutral50,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: bizId == null
                  ? Center(
                      child: Text(
                        'Selecciona un negocio',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral700),
                      ),
                    )
                  : _PendingList(businessId: bizId),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
      decoration: BoxDecoration(
        color: CkColors.neutral0,
        border: Border(bottom: BorderSide(color: CkColors.neutral200!)),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: () => context.pop(),
            icon: const Icon(HugeIcons.strokeRoundedArrowLeft01),
          ),
          Expanded(
            child: Text(
              'Invitaciones pendientes',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: CkColors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingList extends ConsumerWidget {
  final int businessId;
  const _PendingList({required this.businessId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncInvites = ref.watch(pendingInvitesProvider(businessId));
    return asyncInvites.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text(
          'Error: $e',
          style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral700),
        ),
      ),
      data: (items) {
        if (items.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(HugeIcons.strokeRoundedCheckmarkCircle02,
                    size: 56, color: CkColors.neutral400),
                const SizedBox(height: 12),
                Text(
                  'Sin invitaciones pendientes',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: CkColors.neutral700,
                  ),
                ),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(pendingInvitesProvider(businessId)),
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) => _InviteRow(invite: items[i], businessId: businessId),
          ),
        );
      },
    );
  }
}

class _InviteRow extends ConsumerWidget {
  final Map<String, dynamic> invite;
  final int businessId;
  const _InviteRow({required this.invite, required this.businessId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = (invite['name'] ?? 'Invitación').toString();
    final email = (invite['email'] ?? '').toString();
    final role = (invite['role'] ?? 'Staff').toString();
    final status = (invite['invite_status'] ?? 'pending').toString();
    final daysLeft = invite['days_until_expiry'];
    final daysSince = invite['days_since_sent'];
    final resendCount = invite['resend_count'] ?? 0;
    final staffId = (invite['id'] as num?)?.toInt() ?? 0;

    final meta = <String>[];
    if (daysSince != null) meta.add('Enviada hace $daysSince d');
    if (daysLeft != null && status == 'pending') meta.add('Expira en $daysLeft d');
    if (resendCount > 0) meta.add('Reenviada ${resendCount}x');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CkColors.neutral0,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: CkColors.neutral100,
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontWeight: FontWeight.w700,
                    color: CkColors.black87,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: CkColors.black87,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StaffStatusBadge(status: status, fontSize: 10),
                      ],
                    ),
                    if (email.isNotEmpty)
                      Text(
                        email,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          color: CkColors.neutral600,
                        ),
                      ),
                    Text(
                      [role, ...meta].join(' · '),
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
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chip(
                icon: HugeIcons.strokeRoundedRefresh,
                label: 'Reenviar',
                color: CkColors.info500,
                onTap: () => _resend(context, ref, staffId),
              ),
              _chip(
                icon: HugeIcons.strokeRoundedCancel01,
                label: 'Cancelar',
                color: CkColors.error500,
                onTap: () => _cancel(context, ref, staffId),
              ),
              _chip(
                icon: HugeIcons.strokeRoundedClock01,
                label: 'Historial',
                color: CkColors.secondary500,
                onTap: () => InviteTimelineSheet.show(
                  context,
                  staffId: staffId,
                  title: name,
                ),
              ),
              _chip(
                icon: HugeIcons.strokeRoundedCopy01,
                label: 'Copiar código',
                color: CkColors.success500,
                onTap: () => _copyCode(context, ref, staffId),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _resend(BuildContext context, WidgetRef ref, int staffId) async {
    final messenger = ScaffoldMessenger.of(context);
    final res = await ref.read(officeStaffServiceProvider).resendInvite(staffId);
    if (res['success'] == true) {
      ref.invalidate(pendingInvitesProvider(businessId));
      messenger.showSnackBar(const SnackBar(content: Text('Invitación reenviada')));
    } else {
      messenger.showSnackBar(SnackBar(
        content: Text(res['error']?.toString() ?? 'Error al reenviar'),
      ));
    }
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref, int staffId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancelar invitación'),
        content: const Text('Esta acción no se puede deshacer. ¿Seguro?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancelar', style: TextStyle(color: CkColors.error500)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final res = await ref.read(officeStaffServiceProvider).cancelInvite(staffId);
    if (res['success'] == true) {
      ref.read(cancelledStaffIdsProvider.notifier).markCancelled(staffId);
      ref.invalidate(pendingInvitesProvider(businessId));
      messenger.showSnackBar(const SnackBar(content: Text('Invitación cancelada')));
    } else {
      messenger.showSnackBar(SnackBar(
        content: Text(res['error']?.toString() ?? 'Error al cancelar'),
      ));
    }
  }

  Future<void> _copyCode(BuildContext context, WidgetRef ref, int staffId) async {
    final messenger = ScaffoldMessenger.of(context);
    final res = await ref.read(officeStaffServiceProvider).getInviteCode(staffId);
    if (res['success'] == true) {
      final code = (res['data'] as Map?)?['code']?.toString() ?? '';
      if (code.isEmpty) {
        messenger.showSnackBar(const SnackBar(content: Text('No hay código activo')));
        return;
      }
      await Clipboard.setData(ClipboardData(text: code));
      messenger.showSnackBar(SnackBar(content: Text('Código $code copiado')));
    } else {
      messenger.showSnackBar(SnackBar(
        content: Text(res['error']?.toString() ?? 'No se pudo obtener el código'),
      ));
    }
  }
}
