import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Card de Facturas con el mismo lenguaje visual que `AppointmentCard`
/// (bookings): avatar circular + título bold + subtítulo gris, chevron
/// a la derecha, footer con icono de calendario + fecha + amount.
///
/// Cambios respecto al estilo viejo:
///  - Acepta `imageUrl` opcional (avatar redondo del cliente o business).
///  - Acepta `statusBadge` opcional en la esquina del header (pending /
///    paid / overdue, etc.).
///  - El amount se queda en azul en el footer (igual que antes).
class InvoiceCard extends StatelessWidget {
  final String invoiceId;
  final String displayName;
  final String dateLabel;
  final String amountLabel;
  final String? imageUrl;
  final Color? avatarBgColor;
  final InvoiceStatusBadge? statusBadge;
  final VoidCallback? onTap;

  const InvoiceCard({
    super.key,
    required this.invoiceId,
    required this.displayName,
    required this.dateLabel,
    required this.amountLabel,
    this.imageUrl,
    this.avatarBgColor,
    this.statusBadge,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final footerBg = isDark ? CkBnk.bnk2 : CkColors.neutral50;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final mutedColor =
        isDark ? CkColors.neutral0.withValues(alpha: 0.5) : CkColors.neutral500;
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral100;
    const amountColor = CkColors.info500;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: 0.02),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
        border: isDark
            ? Border.all(color: borderColor)
            : Border.all(color: borderColor, width: 1.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Material(
          color: cardBg,
          child: InkWell(
            onTap: onTap,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top section
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _Avatar(
                        imageUrl: imageUrl,
                        fallbackText: displayName,
                        bgColor: avatarBgColor ?? CkColors.info500,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    invoiceId,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'GoogleSansFlex',
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: textColor,
                                    ),
                                  ),
                                ),
                                if (statusBadge != null) ...[
                                  const SizedBox(width: 8),
                                  _StatusChip(badge: statusBadge!),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'GoogleSansFlex',
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: mutedColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        HugeIcons.strokeRoundedArrowRight01,
                        size: 20,
                        color: mutedColor.withValues(alpha: 0.5),
                      ),
                    ],
                  ),
                ),
                // Bottom section (Calendar / Date + Amount)
                Ink(
                  color: footerBg,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Icon(
                        HugeIcons.strokeRoundedCalendar03,
                        size: 16,
                        color: mutedColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          dateLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'GoogleSansFlex',
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: mutedColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        amountLabel,
                        style: TextStyle(
                          fontFamily: 'GoogleSansFlex',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: amountColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Estado del status badge en el header del invoice card.
class InvoiceStatusBadge {
  final String label;
  final Color color;
  const InvoiceStatusBadge({required this.label, required this.color});

  /// Helpers para los estados comunes.
  static const pending =
      InvoiceStatusBadge(label: 'Pendiente', color: CkColors.warning500);
  static const paid =
      InvoiceStatusBadge(label: 'Pagada', color: CkColors.success500);
  static const overdue =
      InvoiceStatusBadge(label: 'Vencida', color: CkColors.error500);
  static const sent =
      InvoiceStatusBadge(label: 'Enviada', color: CkColors.info500);
  static const draft =
      InvoiceStatusBadge(label: 'Draft', color: CkColors.neutral500);
}

class _StatusChip extends StatelessWidget {
  final InvoiceStatusBadge badge;
  const _StatusChip({required this.badge});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: badge.color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(
        badge.label,
        style: TextStyle(
          fontFamily: 'GoogleSansFlex',
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: badge.color,
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String? imageUrl;
  final String fallbackText;
  final Color bgColor;

  const _Avatar({
    required this.imageUrl,
    required this.fallbackText,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    final initial = fallbackText.trim().isNotEmpty
        ? fallbackText.trim()[0].toUpperCase()
        : '\$';
    final usable = imageUrl != null &&
        imageUrl!.isNotEmpty &&
        (imageUrl!.startsWith('http://') || imageUrl!.startsWith('https://'));

    return ClipOval(
      child: SizedBox(
        width: 48,
        height: 48,
        child: usable
            ? CachedNetworkImage(
                imageUrl: imageUrl!,
                fit: BoxFit.cover,
                placeholder: (_, _) => Container(color: bgColor),
                errorWidget: (_, _, _) => _initialsFallback(initial),
              )
            : _initialsFallback(initial),
      ),
    );
  }

  Widget _initialsFallback(String initial) {
    return Container(
      color: bgColor,
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          fontFamily: 'GoogleSansFlex',
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: CkColors.neutral0,
        ),
      ),
    );
  }
}
