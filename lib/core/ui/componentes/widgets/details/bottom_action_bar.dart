import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # DsBottomActionBar
///
/// Barra de acciones fija al pie de las detail pages. Layout:
///
/// ```
/// [icon-circle] [icon-circle] ......... [PRIMARY CTA pill]
/// ```
///
/// Los iconos circulares (leadingActions) son acciones secundarias
/// — back, schedule reminder, share, etc. El CTA primario (pill negro
/// en light / blanco en dark) es la acción principal — Send offer,
/// Accept, Save, etc.
///
/// ## Uso
///
/// ```dart
/// DsBottomActionBar(
///   leadingActions: [
///     DsBarIcon(
///       icon: HugeIcons.strokeRoundedArrowLeft01,
///       onTap: () => Navigator.pop(context),
///     ),
///     DsBarIcon(
///       icon: HugeIcons.strokeRoundedCalendarAdd02,
///       onTap: () => _scheduleCall(),
///     ),
///   ],
///   primary: DsBarPrimary(
///     icon: HugeIcons.strokeRoundedSent02,
///     label: 'Send offer',
///     onTap: () => _sendOffer(),
///   ),
/// );
/// ```
class DsBottomActionBar extends StatelessWidget {
  final List<DsBarIcon> leadingActions;
  final DsBarPrimary? primary;

  /// Padding interno de la barra. Default `EdgeInsets.fromLTRB(16, 12, 16, 16)`.
  final EdgeInsetsGeometry padding;

  /// Si `true`, agrega un divider top sutil (línea de outline).
  /// Default `true`.
  final bool topDivider;

  const DsBottomActionBar({
    super.key,
    this.leadingActions = const [],
    this.primary,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 16),
    this.topDivider = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.scaffold(context),
        border: topDivider
            ? Border(
                top: BorderSide(
                  color: AppColors.outline(context)
                      .withValues(alpha: isDark ? 0.2 : 0.4),
                  width: 1,
                ),
              )
            : null,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: padding,
          child: Row(
            children: [
              for (var i = 0; i < leadingActions.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                leadingActions[i],
              ],
              if (leadingActions.isNotEmpty && primary != null)
                const SizedBox(width: 12),
              if (primary != null) Expanded(child: primary!),
            ],
          ),
        ),
      ),
    );
  }
}

/// Botón circular (acción secundaria) en `DsBottomActionBar`.
class DsBarIcon extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  /// Background color override. Si null, usa surface adaptada al tema.
  final Color? backgroundColor;

  /// Color del icono. Si null, usa primary del tema.
  final Color? iconColor;

  /// Tamaño del circulo. Default 48.
  final double size;

  const DsBarIcon({
    super.key,
    required this.icon,
    required this.onTap,
    this.backgroundColor,
    this.iconColor,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = backgroundColor ??
        (isDark
            ? CkColors.neutral0.withValues(alpha: 0.06)
            : CkColors.neutral50);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          border: Border.all(
            color: AppColors.outline(context)
                .withValues(alpha: isDark ? 0.2 : 0.4),
            width: 1,
          ),
        ),
        child: Icon(
          icon,
          color: iconColor ?? AppColors.primary(context),
          size: 22,
        ),
      ),
    );
  }
}

/// CTA primario (pill) en `DsBottomActionBar`.
class DsBarPrimary extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Background color del pill. Si null, usa primary del tema (invertido
  /// — light: negro / dark: blanco).
  final Color? backgroundColor;

  /// Color del texto/icono. Si null, usa onPrimary del tema.
  final Color? foregroundColor;

  /// Altura del pill. Default 48.
  final double height;

  const DsBarPrimary({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.backgroundColor,
    this.foregroundColor,
    this.height = 48,
  });

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ?? AppColors.primary(context);
    final fg = foregroundColor ?? AppColors.onPrimary(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(height / 2),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: fg, size: 18),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: fg,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
