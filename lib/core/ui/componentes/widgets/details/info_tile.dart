import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # DsInfoTile
///
/// Card pequeña con icono + label + value, pensada para grids de
/// info en detail pages (presupuesto, fecha, ubicación, email,
/// teléfono…). Layout:
///
/// ```
/// ┌──────────────────┐
/// │ [icon]  Label    │ ← label muted small
/// │         Value    │ ← value primary bold
/// └──────────────────┘
/// ```
///
/// Pensada para usarse en `Row(children: [Expanded(DsInfoTile),
/// SizedBox, Expanded(DsInfoTile)])` o full-width como single card.
///
/// ## Uso
///
/// ```dart
/// Row(children: [
///   Expanded(child: DsInfoTile(
///     icon: HugeIcons.strokeRoundedMoney01,
///     label: 'Presupuesto',
///     value: '\$889 - \$6,000',
///   )),
///   const SizedBox(width: 12),
///   Expanded(child: DsInfoTile(
///     icon: HugeIcons.strokeRoundedCalendar03,
///     label: 'Fecha',
///     value: 'Mar 1, 2026',
///   )),
/// ]);
///
/// // Full width
/// DsInfoTile(
///   icon: HugeIcons.strokeRoundedLocation01,
///   label: 'Location',
///   value: 'Remote / Virtual',
/// );
/// ```
class DsInfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  /// Color de fondo del card. Default surface del tema.
  final Color? backgroundColor;

  /// Color de acento del icono. Default azul Connek `#0063FB`.
  final Color iconColor;

  /// Padding interior. Default `EdgeInsets.all(14)`.
  final EdgeInsetsGeometry padding;

  /// Border radius. Default 16.
  final double borderRadius;

  const DsInfoTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
    this.backgroundColor,
    this.iconColor = CkColors.info600,
    this.padding = const EdgeInsets.all(14),
    this.borderRadius = 16,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = backgroundColor ??
        (isDark
            ? CkColors.neutral0.withValues(alpha: 0.04)
            : CkColors.neutral50);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(
            color: AppColors.outline(context)
                .withValues(alpha: isDark ? 0.25 : 0.45),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: AppColors.muted(context),
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: AppColors.primary(context),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
