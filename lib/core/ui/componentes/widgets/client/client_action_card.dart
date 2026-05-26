import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # ClientActionCard
///
/// Card grande con icon-square gradient + label + subtitle. Pensada
/// para grids de acciones rápidas en pages cliente (support
/// shortcuts, FAQ entries, billing actions, etc.).
///
/// Layout:
///
/// ```
/// ┌──────────────────┐
/// │ [icon gradient]  │   <- 44x44 square con gradient
/// │                  │
/// │ Label bold       │
/// │ Subtitle muted   │
/// └──────────────────┘
/// ```
///
/// ## Uso
///
/// ```dart
/// ClientActionCard(
///   icon: HugeIcons.strokeRoundedHelpCircle,
///   label: 'Ayuda',
///   subtitle: 'FAQ y soporte',
///   gradient: [CkColors.primary500, CkColors.primary700],
///   onTap: () => context.push('/client/support'),
/// );
/// ```
class ClientActionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final List<Color> gradient;
  final VoidCallback? onTap;

  /// Si pasás un widget aquí, aparece a la derecha del label (badge,
  /// chevron, contador). Null = chevron por default cuando onTap.
  final Widget? trailing;

  /// Tamaño del icon-square. Default 44.
  final double iconSize;

  /// Border radius del card. Default 16.
  final double borderRadius;

  /// Padding interior. Default `EdgeInsets.all(14)`.
  final EdgeInsetsGeometry padding;

  const ClientActionCard({
    super.key,
    required this.icon,
    required this.label,
    this.subtitle,
    required this.gradient,
    this.onTap,
    this.trailing,
    this.iconSize = 44,
    this.borderRadius = 16,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark
        ? CkColors.neutral0.withValues(alpha: 0.04)
        : CkColors.neutral50;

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
            // Icon-square con gradient
            Container(
              width: iconSize,
              height: iconSize,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: gradient,
                ),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: gradient.first.withValues(alpha: 0.22),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: CkColors.neutral0, size: iconSize * 0.5),
            ),
            const SizedBox(width: 12),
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
                      color: AppColors.primary(context),
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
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
            const SizedBox(width: 6),
            trailing ??
                (onTap != null
                    ? Icon(
                        HugeIcons.strokeRoundedArrowRight01,
                        color: AppColors.muted(context),
                        size: 16,
                      )
                    : const SizedBox.shrink()),
          ],
        ),
      ),
    );
  }
}
