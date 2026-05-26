import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:cached_network_image/cached_network_image.dart';

import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// SalesToggleBar — reusable upcoming / past toggle.
// Matches the exact style of ClientDashboardBooking._buildToggle.
// ─────────────────────────────────────────────────────────────────────────────

class SalesToggleBar extends StatelessWidget {
  final String selected; // 'upcoming' | 'past'
  final ValueChanged<String> onChanged;
  final bool isDark;
  final String upcomingLabel;
  final String pastLabel;

  const SalesToggleBar({
    super.key,
    required this.selected,
    required this.onChanged,
    required this.isDark,
    this.upcomingLabel = 'Activas',
    this.pastLabel = 'Pasadas',
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral100,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.07)
              : CkColors.neutral1000.withValues(alpha: 0.06),
        ),
      ),
      child: Row(
        children: [
          _tab('upcoming', upcomingLabel),
          _tab('past', pastLabel),
        ],
      ),
    );
  }

  Widget _tab(String value, String label) {
    final isActive = selected == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => onChanged(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            gradient: isActive
                ? const LinearGradient(
                    colors: [CkColors.primary500, CkColors.primary700],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            borderRadius: BorderRadius.circular(10),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: CkColors.primary500.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isActive
                  ? CkColors.neutral0
                  : (isDark
                      ? CkColors.neutral0.withValues(alpha: 0.45)
                      : CkColors.neutral1000.withValues(alpha: 0.4)),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SalesItemCard — shared card used by Invoices and Proposals/Quotes pages.
// ─────────────────────────────────────────────────────────────────────────────

class SalesItemCard extends StatelessWidget {
  final String id;
  final String title;
  final String status;
  final Color statusColor;
  final Color statusBgColor;
  final String clientName;
  final String? clientImageUrl;
  final String amount;
  final String dateLabel;
  /// Shows receipt icon when true, description icon when false.
  final bool isInvoice;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onMarkPaid;
  final VoidCallback? onMarkSent;
  final String editLabel;
  final String deleteLabel;

  const SalesItemCard({
    super.key,
    required this.id,
    required this.title,
    required this.status,
    required this.statusColor,
    required this.statusBgColor,
    required this.clientName,
    this.clientImageUrl,
    required this.amount,
    required this.dateLabel,
    this.isInvoice = false,
    this.onTap,
    this.onEdit,
    this.onDelete,
    this.onMarkPaid,
    this.onMarkSent,
    this.editLabel = 'Editar',
    this.deleteLabel = 'Eliminar',
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: theme.colorScheme.border.withValues(alpha: 0.5),
          ),
          boxShadow: [
            BoxShadow(
              color: CkColors.neutral1000.withValues(alpha: 0.025),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header row ──────────────────────────────────────────────────
            Row(
              children: [
                // Type icon badge
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    isInvoice
                        ? HugeIcons.strokeRoundedReceiptDollar
                        : HugeIcons.strokeRoundedFile01,
                    color: theme.colorScheme.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),

                // Client avatar
                _SalesClientAvatar(
                  imageUrl: clientImageUrl,
                  name: clientName,
                  primaryColor: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),

                // Client name
                Flexible(
                  child: Text(
                    clientName,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral800,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),

                // Status badge
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusBgColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: statusColor,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),

                const Spacer(),

                // ⋮ menu
                if (onEdit != null || onDelete != null || onMarkPaid != null || onMarkSent != null)
                  PopupMenuButton<String>(
                    icon: Icon(
                      HugeIcons.strokeRoundedMoreVertical,
                      color: theme.colorScheme.mutedForeground,
                      size: 18,
                    ),
                    onSelected: (v) {
                      if (v == 'edit') onEdit?.call();
                      if (v == 'delete') onDelete?.call();
                      if (v == 'markPaid') onMarkPaid?.call();
                      if (v == 'markSent') onMarkSent?.call();
                    },
                    itemBuilder: (_) => [
                      if (onMarkPaid != null)
                        const PopupMenuItem(
                          value: 'markPaid',
                          child: Row(children: [
                            Icon(HugeIcons.strokeRoundedCheckmarkCircle01,
                                size: 15, color: CkColors.success500),
                            SizedBox(width: 8),
                            Text('Marcar como Pagada',
                                style: TextStyle(color: CkColors.success500)),
                          ]),
                        ),
                      if (onMarkSent != null)
                        const PopupMenuItem(
                          value: 'markSent',
                          child: Row(children: [
                            Icon(HugeIcons.strokeRoundedSent,
                                size: 15, color: CkColors.info500),
                            SizedBox(width: 8),
                            Text('Marcar como Enviada',
                                style: TextStyle(color: CkColors.info500)),
                          ]),
                        ),
                      if (onEdit != null)
                        PopupMenuItem(
                          value: 'edit',
                          child: Row(children: [
                            const Icon(HugeIcons.strokeRoundedEdit01,
                                size: 15, color: CkColors.neutral500),
                            const SizedBox(width: 8),
                            Text(editLabel),
                          ]),
                        ),
                      if (onDelete != null)
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(children: [
                            const Icon(HugeIcons.strokeRoundedDelete01,
                                size: 15, color: CkColors.error500),
                            const SizedBox(width: 8),
                            Text(deleteLabel,
                                style: const TextStyle(color: CkColors.error500)),
                          ]),
                        ),
                    ],
                  ),
              ],
            ),

            const SizedBox(height: 10),

            // ── ID ────────────────────────────────────────────────────────────
            Text(
              id,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 3),

            // ── Title ─────────────────────────────────────────────────────────
            Text(
              title,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontWeight: FontWeight.w600,
                fontSize: 15,
                color: isDark ? CkColors.neutral0 : CkColors.neutral800,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),

            const SizedBox(height: 12),
            Divider(
                height: 1,
                color: theme.colorScheme.border.withValues(alpha: 0.5)),
            const SizedBox(height: 12),

            // ── Footer: date + amount ──────────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(HugeIcons.strokeRoundedCalendar01,
                        size: 12, color: CkColors.neutral500),
                    const SizedBox(width: 5),
                    Text(
                      dateLabel,
                      style:
                          TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
                    ),
                  ],
                ),
                ShaderMask(
                  shaderCallback: (bounds) => const LinearGradient(
                    colors: [CkColors.info500, CkColors.primary500],
                  ).createShader(bounds),
                  child: Text(
                    amount,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: CkColors.neutral0, // overridden by ShaderMask
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Private: small circular client avatar used inside SalesItemCard.
// ─────────────────────────────────────────────────────────────────────────────

class _SalesClientAvatar extends StatelessWidget {
  final String? imageUrl;
  final String name;
  final Color primaryColor;

  const _SalesClientAvatar({
    required this.imageUrl,
    required this.name,
    required this.primaryColor,
  });

  @override
  Widget build(BuildContext context) {
    final initials =
        name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : '?';
    final hasImg = imageUrl != null && imageUrl!.isNotEmpty;

    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: primaryColor.withValues(alpha: 0.12),
      ),
      child: ClipOval(
        child: hasImg
            ? CachedNetworkImage(
                imageUrl: imageUrl!,
                fit: BoxFit.cover,
                errorWidget: (_, _,  _) => _initials(initials),
              )
            : _initials(initials),
      ),
    );
  }

  Widget _initials(String text) => Center(
        child: Text(
          text,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: primaryColor,
          ),
        ),
      );
}
