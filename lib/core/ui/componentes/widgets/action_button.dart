import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # ActionButton
///
/// Botón compacto con icono + label. Por default usa **primary
/// invertido por tema**: light = bg negro / texto blanco; dark = bg
/// blanco / texto negro. Pasá `gradient` explícito para overridear y
/// usar un look custom (indigo+purple, success green, etc.).
///
/// ## Uso
///
/// ```dart
/// // Default (theme-aware B/W)
/// ActionButton(
///   icon: HugeIcons.strokeRoundedAdd01,
///   label: 'Agregar',
///   onTap: () => ...,
/// );
///
/// // Override con gradient
/// ActionButton(
///   icon: ...,
///   label: 'Save',
///   gradient: [CkColors.primary500, CkColors.primary700],
///   onTap: () => ...,
/// );
/// ```
class ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Si se pasa, override el look default theme-aware con un
  /// LinearGradient horizontal. Default: null (B/W invertido).
  final List<Color>? gradient;
  final double iconSize;

  const ActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.gradient,
    this.iconSize = 16,
  });

  @override
  Widget build(BuildContext context) {
    final bg = gradient == null ? AppColors.primary(context) : null;
    final fg = gradient == null
        ? AppColors.onPrimary(context)
        : CkColors.neutral0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: bg,
          gradient: gradient == null
              ? null
              : LinearGradient(colors: gradient!),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: (gradient?.first ?? bg ?? CkColors.neutral1000)
                  .withValues(alpha: 0.18),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: fg, size: iconSize),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
