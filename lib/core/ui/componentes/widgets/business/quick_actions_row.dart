import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # QuickActionsRow — fila horizontal de acciones rápidas
///
/// Fila de 3-4 acciones tipo "shortcut" con icon + label. Primer item
/// suele ser "primario" (fondo negro, label blanco) y el resto son
/// secundarios (fondo neutral-50, label negro).
///
/// Pensado para el overview business: New service / View leads /
/// Invoices / Schedule.
///
/// ## Uso
///
/// ```dart
/// QuickActionsRow(items: [
///   QuickActionItem(
///     icon: HugeIcons.strokeRoundedAdd01,
///     label: 'New service',
///     primary: true,
///     onTap: () => ...,
///   ),
///   QuickActionItem(
///     icon: HugeIcons.strokeRoundedUserSearch01,
///     label: 'View leads',
///     onTap: () => ...,
///   ),
///   ...
/// ]);
/// ```
class QuickActionsRow extends StatelessWidget {
  final List<QuickActionItem> items;

  /// Padding vertical de la fila. Default 0.
  final double verticalPadding;

  /// Spacing horizontal entre tiles. Default 12.
  final double spacing;

  const QuickActionsRow({
    super.key,
    required this.items,
    this.verticalPadding = 0,
    this.spacing = 12,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: verticalPadding),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) SizedBox(width: spacing),
            Expanded(child: _Tile(action: items[i])),
          ],
        ],
      ),
    );
  }
}

class QuickActionItem {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  /// `true` = dark filled (action primaria). Default `false` (neutral
  /// secondary).
  final bool primary;

  const QuickActionItem({
    required this.icon,
    required this.label,
    this.onTap,
    this.primary = false,
  });
}

class _Tile extends StatelessWidget {
  final QuickActionItem action;
  const _Tile({required this.action});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // En primary el tile invierte el color del modo (sobresale): en
    // light -> fondo negro / texto blanco; en dark -> fondo blanco /
    // texto negro. Secondary usa surface neutral del tema.
    final bg = action.primary
        ? (isDark ? CkColors.neutral0 : CkColors.neutral1000)
        : AppColors.surface(context);
    final fg = action.primary
        ? (isDark ? CkColors.neutral1000 : CkColors.neutral0)
        : AppColors.primary(context);
    final iconBg = action.primary
        ? fg.withValues(alpha: isDark ? 0.10 : 0.14)
        : AppColors.scaffold(context);

    return GestureDetector(
      onTap: action.onTap,
      child: Container(
        height: 88,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(action.icon, color: fg, size: 18),
            ),
            Text(
              action.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
