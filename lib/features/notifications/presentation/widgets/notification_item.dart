import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:timeago/timeago.dart' as timeago;
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/network/api_client.dart';
import '../../../../features/auth/providers/accounts_provider.dart';
import '../../../../features/employee/providers/employee_self_provider.dart';
import '../../../office/services/office_staff_service.dart';
import '../../../office/staff/widgets/invite_timeline_sheet.dart';
import '../../../office/staff/providers/pending_invites_provider.dart';
import '../../data/models/notification_model.dart';
import '../providers/notification_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class NotificationItem extends ConsumerWidget {
  final NotificationModel notification;
  final VoidCallback? onTap;

  const NotificationItem({
    super.key,
    required this.notification,
    this.onTap,
  });

  /// Invitee-facing notification tag: [staff_invite:XX]
  static final _staffInviteRegex = RegExp(r'\[staff_invite:(\d+)\]\s*');

  /// Owner-facing notification tag: [staff_invite_owner:XX]
  static final _staffInviteOwnerRegex = RegExp(r'\[staff_invite_owner:(\d+)\]\s*');

  int? _getStaffInviteId() {
    final match = _staffInviteRegex.firstMatch(notification.title);
    return match != null ? int.tryParse(match.group(1)!) : null;
  }

  int? _getStaffInviteOwnerId() {
    final match = _staffInviteOwnerRegex.firstMatch(notification.title);
    return match != null ? int.tryParse(match.group(1)!) : null;
  }

  String _cleanTitle() {
    return notification.title
        .replaceAll(_staffInviteRegex, '')
        .replaceAll(_staffInviteOwnerRegex, '');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final typeColor = _getColorForType(notification.type);
    final isUnread = !notification.isRead;
    final staffInviteId = _getStaffInviteId();
    final staffInviteOwnerId = _getStaffInviteOwnerId();
    final displayTitle = (staffInviteId != null || staffInviteOwnerId != null)
        ? _cleanTitle()
        : notification.title;
    final acceptedIds = ref.watch(acceptedStaffIdsProvider).valueOrNull ?? {};
    final cancelledIds = ref.watch(cancelledStaffIdsProvider);

    return Dismissible(
      key: Key(notification.id),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.symmetric(vertical: AppSpacing.px2),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.08),
          borderRadius: AppRadius.cardAll,
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: AppSpacing.px24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              HugeIcons.strokeRoundedDelete01,
              color: AppColors.error.withValues(alpha: 0.8),
              size: 22,
            ),
            const SizedBox(height: AppSpacing.px4),
            Text(
              'Eliminar',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: AppTypography.textXxs,
                fontWeight: AppTypography.semibold,
                color: AppColors.error.withValues(alpha: 0.8),
              ),
            ),
          ],
        ),
      ),
      onDismissed: (_) {
        ref
            .read(notificationProvider.notifier)
            .deleteNotification(notification.id);
      },
      child: GestureDetector(
        onTap: () {
          ref.read(notificationProvider.notifier).markAsRead(notification.id);
          onTap?.call();
        },
        onLongPress: () => _showContextMenu(context, ref, isDark),
        child: AnimatedContainer(
          duration: AppDurations.normal,
          curve: AppCurves.standard,
          padding: const EdgeInsets.all(AppSpacing.px14),
          decoration: BoxDecoration(
            color: isUnread
                ? (isDark
                    ? typeColor.withValues(alpha: 0.04)
                    : typeColor.withValues(alpha: 0.03))
                : AppColors.surface(context),
            borderRadius: AppRadius.cardAll,
            border: Border.all(
              color: isUnread
                  ? typeColor.withValues(alpha: 0.12)
                  : isDark
                      ? CkColors.neutral0.withValues(alpha: 0.06)
                      : CkColors.neutral1000.withValues(alpha: 0.04),
            ),
            boxShadow: isUnread ? AppShadows.sm(typeColor.withValues(alpha: 0.06)) : [],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left accent bar for unread
              if (isUnread)
                Container(
                  width: 3,
                  height: 44,
                  margin: const EdgeInsets.only(right: AppSpacing.px12),
                  decoration: BoxDecoration(
                    color: typeColor,
                    borderRadius: AppRadius.fullAll,
                  ),
                ),

              // Icon
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _getIconForType(notification.type),
                  color: typeColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.px14),

              // Content
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            displayTitle,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontWeight: isUnread
                                  ? AppTypography.bold
                                  : AppTypography.semibold,
                              fontSize: AppTypography.textMd,
                              color: AppColors.primary(context),
                              height: AppTypography.leadingSnug,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.px8),
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.px2),
                          child: Text(
                            _formatTimeAgo(notification.createdAt),
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: AppTypography.textXs,
                              fontWeight: AppTypography.medium,
                              color: AppColors.muted(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.px4),
                    Text(
                      notification.body,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: AppTypography.textBase,
                        color: isUnread
                            ? AppColors.primary(context).withValues(alpha: 0.75)
                            : AppColors.muted(context),
                        height: AppTypography.leadingNormal,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),

                    // Invitee: Accept + "Reenviar código"
                    if (staffInviteId != null && !acceptedIds.contains(staffInviteId))
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Column(
                          children: [
                            SizedBox(
                              width: double.infinity,
                              height: 36,
                              child: TextButton.icon(
                                onPressed: () => _showStaffCodeDialog(context, ref, staffInviteId),
                                icon: const Icon(HugeIcons.strokeRoundedCheckmarkCircle01, size: 16),
                                label: Text(
                                  'Aceptar invitación',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                                style: TextButton.styleFrom(
                                  backgroundColor: CkColors.success500.withValues(alpha: 0.1),
                                  foregroundColor: CkColors.success500,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            SizedBox(
                              width: double.infinity,
                              height: 32,
                              child: TextButton.icon(
                                onPressed: () => _showStaffCodeDialog(context, ref, staffInviteId, skipToStep2: true),
                                icon: const Icon(HugeIcons.strokeRoundedMail01, size: 14),
                                label: Text(
                                  'Reenviar código',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600),
                                ),
                                style: TextButton.styleFrom(
                                  foregroundColor: CkColors.primary500,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Owner: 4 actions (Reenviar, Cancelar, Historial, Copiar código)
                    if (staffInviteOwnerId != null && !cancelledIds.contains(staffInviteOwnerId))
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _OwnerActionChip(
                              icon: HugeIcons.strokeRoundedRefresh,
                              label: 'Reenviar',
                              color: CkColors.info500,
                              onTap: () => _resendOwnerInvite(context, ref, staffInviteOwnerId),
                            ),
                            _OwnerActionChip(
                              icon: HugeIcons.strokeRoundedCancel01,
                              label: 'Cancelar',
                              color: CkColors.error500,
                              onTap: () => _cancelOwnerInvite(context, ref, staffInviteOwnerId),
                            ),
                            _OwnerActionChip(
                              icon: HugeIcons.strokeRoundedClock01,
                              label: 'Historial',
                              color: CkColors.secondary500,
                              onTap: () => InviteTimelineSheet.show(
                                context,
                                staffId: staffInviteOwnerId,
                                title: displayTitle.trim(),
                              ),
                            ),
                            _OwnerActionChip(
                              icon: HugeIcons.strokeRoundedCopy01,
                              label: 'Copiar código',
                              color: CkColors.success500,
                              onTap: () => _copyOwnerInviteCode(context, ref, staffInviteOwnerId),
                            ),
                          ],
                        ),
                      ),

                    // Status badge — verified / reviewed / attended
                    if (notification.status != NotificationStatus.pending &&
                        notification.status != NotificationStatus.deleted)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.px8),
                        child: _StatusBadge(status: notification.status),
                      ),

                    // Priority badge for high-priority unread
                    if (isUnread &&
                        notification.priority == NotificationPriority.high)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.px8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.px8,
                            vertical: AppSpacing.px2,
                          ),
                          decoration: BoxDecoration(
                            color: typeColor.withValues(alpha: 0.1),
                            borderRadius: AppRadius.fullAll,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                HugeIcons.strokeRoundedAlert01,
                                size: 10,
                                color: typeColor,
                              ),
                              const SizedBox(width: AppSpacing.px4),
                              Text(
                                'Prioridad alta',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: AppTypography.textXxs,
                                  fontWeight: AppTypography.bold,
                                  color: typeColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Context menu ──────────────────────────────────────────────────────────

  void _showContextMenu(BuildContext context, WidgetRef ref, bool isDark) {
    final notifier = ref.read(notificationProvider.notifier);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.px20,
          AppSpacing.px12,
          AppSpacing.px20,
          AppSpacing.px32,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface(context),
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.panel),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.15)
                    : CkColors.neutral1000.withValues(alpha: 0.1),
                borderRadius: AppRadius.fullAll,
              ),
            ),
            const SizedBox(height: AppSpacing.px24),

            // Verified
            _buildSheetAction(
              context,
              icon: HugeIcons.strokeRoundedShield01,
              label: 'Marcar como verificado',
              color: CkColors.info500,
              isDark: isDark,
              selected: notification.status == NotificationStatus.verified,
              onTap: () {
                notifier.markVerified(notification.id);
                Navigator.pop(context);
              },
            ),
            const SizedBox(height: AppSpacing.px10),

            // Reviewed
            _buildSheetAction(
              context,
              icon: HugeIcons.strokeRoundedView,
              label: 'Marcar como revisado',
              color: CkColors.secondary500,
              isDark: isDark,
              selected: notification.status == NotificationStatus.reviewed,
              onTap: () {
                notifier.markReviewed(notification.id);
                Navigator.pop(context);
              },
            ),
            const SizedBox(height: AppSpacing.px10),

            // Attended
            _buildSheetAction(
              context,
              icon: HugeIcons.strokeRoundedCheckmarkCircle01,
              label: 'Marcar como atendido',
              color: CkColors.success500,
              isDark: isDark,
              selected: notification.status == NotificationStatus.attended,
              onTap: () {
                notifier.markAttended(notification.id);
                Navigator.pop(context);
              },
            ),
            const SizedBox(height: AppSpacing.px10),

            // Mark as read (legacy quick-action — leaves status untouched if
            // already in a richer state)
            _buildSheetAction(
              context,
              icon: HugeIcons.strokeRoundedTick01,
              label: 'Marcar como leida',
              color: AppColors.primary(context),
              isDark: isDark,
              onTap: () {
                notifier.markAsRead(notification.id);
                Navigator.pop(context);
              },
            ),
            const SizedBox(height: AppSpacing.px10),

            // Delete (soft-delete)
            _buildSheetAction(
              context,
              icon: HugeIcons.strokeRoundedDelete01,
              label: 'Eliminar notificacion',
              color: AppColors.error,
              isDark: isDark,
              onTap: () {
                notifier.deleteNotification(notification.id);
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSheetAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
    required bool isDark,
    required VoidCallback onTap,
    bool selected = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.px16,
          vertical: AppSpacing.px14,
        ),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.12)
              : isDark
                  ? CkColors.neutral0.withValues(alpha: 0.04)
                  : CkColors.neutral1000.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: selected
                ? color.withValues(alpha: 0.4)
                : isDark
                    ? CkColors.neutral0.withValues(alpha: 0.06)
                    : CkColors.neutral1000.withValues(alpha: 0.04),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: AppSpacing.px12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textMd,
                  fontWeight: selected
                      ? AppTypography.bold
                      : AppTypography.medium,
                  color: color,
                ),
              ),
            ),
            if (selected)
              Icon(HugeIcons.strokeRoundedCheckmarkCircle02,
                  size: 18, color: color),
          ],
        ),
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  IconData _getIconForType(NotificationType type) {
    return switch (type) {
      NotificationType.success => HugeIcons.strokeRoundedCheckmarkCircle01,
      NotificationType.error => HugeIcons.strokeRoundedAlert01,
      NotificationType.warning => HugeIcons.strokeRoundedAlert01,
      NotificationType.booking => HugeIcons.strokeRoundedCalendar01,
      NotificationType.payment => HugeIcons.strokeRoundedWallet01,
      NotificationType.message || NotificationType.chat => HugeIcons.strokeRoundedMessage01,
      NotificationType.lead => HugeIcons.strokeRoundedUserAdd01,
      NotificationType.review => HugeIcons.strokeRoundedStarOff,
      NotificationType.alert => HugeIcons.strokeRoundedNotification01,
      NotificationType.system => HugeIcons.strokeRoundedFilter,
      _ => HugeIcons.strokeRoundedInformationCircle,
    };
  }

  Color _getColorForType(NotificationType type) {
    return switch (type) {
      NotificationType.success => AppColors.success,
      NotificationType.error || NotificationType.alert => AppColors.error,
      NotificationType.warning => AppColors.warning,
      NotificationType.booking => CkColors.secondary600,
      NotificationType.payment => CkColors.success600,
      NotificationType.message || NotificationType.chat => AppColors.info,
      NotificationType.lead => CkColors.info600,
      NotificationType.review => CkColors.warning500,
      NotificationType.system => CkColors.neutral500,
      _ => AppColors.info,
    };
  }

  String _formatTimeAgo(DateTime dateTime) {
    timeago.setLocaleMessages('es', timeago.EsMessages());
    return timeago.format(dateTime, locale: 'es');
  }

  void _showStaffCodeDialog(
    BuildContext context,
    WidgetRef ref,
    int staffId, {
    bool skipToStep2 = false,
  }) {
    final codeController = TextEditingController();
    String? errorText;
    bool sendingCode = false;
    bool codeSent = skipToStep2;
    bool verifying = false;

    // If skipping to step 2, proactively send the code first.
    if (skipToStep2) {
      ref
          .read(officeStaffServiceProvider)
          .sendVerificationCode(staffId)
          .then((_) {});
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final api = ref.read(apiClientProvider);

          // Step 1: Confirm & send code
          if (!codeSent) {
            return AlertDialog(
              backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Row(
                children: [
                  Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(
                      color: CkColors.success500.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(HugeIcons.strokeRoundedMailOpen, size: 20, color: CkColors.success500),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Aceptar invitación',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Te enviaremos un código de verificación a tu correo electrónico para confirmar tu identidad.',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: isDark ? CkColors.white60 : CkColors.black54, height: 1.5),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 12),
                    Text(errorText!, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.error500)),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('Cancelar', style: TextStyle(fontFamily: 'GoogleSansFlex', color: isDark ? CkColors.white54 : CkColors.black45)),
                ),
                TextButton(
                  onPressed: sendingCode ? null : () async {
                    setState(() { sendingCode = true; errorText = null; });
                    final res = await api.postForm('/staff/$staffId/send-code', fields: {});
                    if (res != null && res['success'] == true) {
                      setState(() { codeSent = true; sendingCode = false; });
                    } else {
                      setState(() { sendingCode = false; errorText = res?['error']?.toString() ?? 'Error al enviar el código'; });
                    }
                  },
                  style: TextButton.styleFrom(
                    backgroundColor: CkColors.success500,
                    foregroundColor: CkColors.neutral0,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: sendingCode
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: CkColors.neutral0))
                      : Text('Enviar código', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700)),
                ),
              ],
            );
          }

          // Step 2: Enter code
          return AlertDialog(
            backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(
                    color: CkColors.primary500.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(HugeIcons.strokeRoundedKey01, size: 20, color: CkColors.primary500),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Ingresa tu código',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Revisa tu correo e ingresa el código de 6 dígitos.',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: isDark ? CkColors.white60 : CkColors.black54),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: codeController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  autofocus: true,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: 8),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '------',
                    hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 28, fontWeight: FontWeight.w300, letterSpacing: 8, color: isDark ? CkColors.white12 : CkColors.black12),
                    filled: true,
                    fillColor: isDark ? CkColors.neutral0.withValues(alpha: 0.05) : CkColors.neutral1000.withValues(alpha: 0.03),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: isDark ? CkColors.white12 : CkColors.black12)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: isDark ? CkColors.white12 : CkColors.black12)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: CkColors.primary500, width: 2)),
                    errorText: errorText,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('Cancelar', style: TextStyle(fontFamily: 'GoogleSansFlex', color: isDark ? CkColors.white54 : CkColors.black45)),
              ),
              TextButton(
                onPressed: verifying ? null : () async {
                  final code = codeController.text.trim();
                  if (code.length != 6) {
                    setState(() => errorText = 'Debe ser de 6 dígitos');
                    return;
                  }
                  setState(() { verifying = true; errorText = null; });

                  final res = await api.postForm('/staff/$staffId/verify-code', fields: {'code': code});

                  if (res != null && res['success'] == true) {
                    if (ctx.mounted) Navigator.pop(ctx);
                    ref.read(notificationProvider.notifier).markAsRead(notification.id);
                    // Refresh accepted IDs so the accept button disappears immediately
                    ref.invalidate(acceptedStaffIdsProvider);
                    // Refresh accounts so staff membership appears immediately
                    ref.invalidate(accountsProvider);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('¡Te has unido al equipo!', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600)),
                          backgroundColor: CkColors.success500,
                          behavior: SnackBarBehavior.floating,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      );
                    }
                  } else {
                    setState(() { verifying = false; errorText = res?['error']?.toString() ?? 'Código incorrecto'; });
                  }
                },
                style: TextButton.styleFrom(
                  backgroundColor: CkColors.primary500,
                  foregroundColor: CkColors.neutral0,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: verifying
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: CkColors.neutral0))
                    : Text('Verificar', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700)),
              ),
            ],
          );
        },
      ),
    );
  }

  // ── Owner action handlers ────────────────────────────────────────────────

  Future<void> _resendOwnerInvite(BuildContext context, WidgetRef ref, int staffId) async {
    final messenger = ScaffoldMessenger.of(context);
    final svc = ref.read(officeStaffServiceProvider);
    final res = await svc.resendInvite(staffId);
    if (res['success'] == true) {
      messenger.showSnackBar(SnackBar(
        content: Text('Invitación reenviada', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600)),
        backgroundColor: CkColors.info500,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
    } else {
      messenger.showSnackBar(SnackBar(
        content: Text(res['error']?.toString() ?? 'Error al reenviar'),
        backgroundColor: CkColors.error500,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
    }
  }

  Future<void> _cancelOwnerInvite(BuildContext context, WidgetRef ref, int staffId) async {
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
    final svc = ref.read(officeStaffServiceProvider);
    final res = await svc.cancelInvite(staffId);
    if (res['success'] == true) {
      ref.read(cancelledStaffIdsProvider.notifier).markCancelled(staffId);
      messenger.showSnackBar(const SnackBar(content: Text('Invitación cancelada')));
    } else {
      messenger.showSnackBar(SnackBar(
        content: Text(res['error']?.toString() ?? 'Error al cancelar'),
      ));
    }
  }

  Future<void> _copyOwnerInviteCode(BuildContext context, WidgetRef ref, int staffId) async {
    final messenger = ScaffoldMessenger.of(context);
    final svc = ref.read(officeStaffServiceProvider);
    final res = await svc.getInviteCode(staffId);
    if (res['success'] == true) {
      final code = (res['data'] as Map?)?['code']?.toString() ?? '';
      if (code.isEmpty) {
        messenger.showSnackBar(const SnackBar(content: Text('No hay código activo')));
        return;
      }
      await Clipboard.setData(ClipboardData(text: code));
      messenger.showSnackBar(SnackBar(
        content: Text('Código $code copiado al portapapeles',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600)),
        backgroundColor: CkColors.success500,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
    } else {
      messenger.showSnackBar(SnackBar(
        content: Text(res['error']?.toString() ?? 'No se pudo obtener el código'),
      ));
    }
  }
}

class _StatusBadge extends StatelessWidget {
  final NotificationStatus status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = switch (status) {
      NotificationStatus.verified => (
        'Verificado',
        CkColors.info500,
        HugeIcons.strokeRoundedShield01,
      ),
      NotificationStatus.reviewed => (
        'Revisado',
        CkColors.secondary500,
        HugeIcons.strokeRoundedView,
      ),
      NotificationStatus.attended => (
        'Atendido',
        CkColors.success500,
        HugeIcons.strokeRoundedCheckmarkCircle01,
      ),
      _ => ('', Colors.transparent, HugeIcons.strokeRoundedInformationCircle),
    };
    if (label.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.px8,
        vertical: AppSpacing.px2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadius.fullAll,
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: AppSpacing.px4),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textXxs,
              fontWeight: AppTypography.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _OwnerActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _OwnerActionChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
