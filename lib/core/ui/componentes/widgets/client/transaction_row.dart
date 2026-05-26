import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # TransactionRow
///
/// Row item para listas de transacciones / invoices / pagos. Layout:
///
/// ```
/// [icon container]  Title              $1,250.00
///                   Subtitle  ·  Date  STATUS
/// ```
///
/// El monto se renderiza en accent color a la derecha. Subtitle
/// soporta segmentos separados con `·`. Status opcional (badge mini).
///
/// ## Uso
///
/// ```dart
/// TransactionRow(
///   icon: HugeIcons.strokeRoundedReceiptDollar,
///   title: 'Diseño web - VisionLabs',
///   subtitle: 'Mar 1, 2026',
///   amount: '\$1,250.00',
///   amountColor: CkColors.success500,  // verde para income
///   onTap: () => ...,
/// );
/// ```
class TransactionRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;

  /// Texto del monto (ej. "\$1,250.00"). Si null no se muestra.
  final String? amount;

  /// Color del monto. Default primary del tema.
  final Color? amountColor;

  /// Color de fondo del icon-square. Default tint del accent color.
  final Color? iconBackgroundColor;
  final Color iconColor;

  /// Status opcional (ej. "PAID", "PENDING"). Se muestra como mini
  /// badge bajo el monto.
  final String? status;
  final Color? statusColor;

  final VoidCallback? onTap;

  /// Si `true`, agrega un divider sutil en el bottom (para listas
  /// continuas). Default `false`.
  final bool showBottomDivider;

  /// Padding interior. Default `EdgeInsets.symmetric(horizontal: 12,
  /// vertical: 12)`.
  final EdgeInsetsGeometry padding;

  const TransactionRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.amount,
    this.amountColor,
    this.iconBackgroundColor,
    this.iconColor = CkColors.info500,
    this.status,
    this.statusColor,
    this.onTap,
    this.showBottomDivider = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  });

  @override
  Widget build(BuildContext context) {
    final iconBg = iconBackgroundColor ?? iconColor.withValues(alpha: 0.12);
    final amtColor = amountColor ?? AppColors.primary(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          border: showBottomDivider
              ? Border(
                  bottom: BorderSide(
                    color: AppColors.outline(context).withValues(alpha: 0.4),
                    width: 1,
                  ),
                )
              : null,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: iconColor, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: AppColors.primary(context),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: AppColors.muted(context),
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (amount != null || status != null) ...[
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (amount != null)
                    Text(
                      amount!,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: amtColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (status != null && status!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    _StatusBadge(
                      label: status!,
                      color: statusColor ?? AppColors.muted(context),
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(width: 4),
            if (onTap != null)
              Icon(
                HugeIcons.strokeRoundedArrowRight01,
                color: AppColors.muted(context),
                size: 16,
              ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  const _StatusBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          height: 1.0,
        ),
      ),
    );
  }
}
