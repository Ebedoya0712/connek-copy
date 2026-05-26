import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// =============================================================================
// AppPopupMenu — Reusable dropdown menu triggered by any widget (default: ···).
//
// Usage:
//   AppPopupMenu(
//     items: [
//       AppMenuItem(
//         icon: HugeIcons.strokeRoundedEdit01,
//         label: 'Edit',
//         onTap: () { /* ... */ },
//       ),
//       AppMenuItem(
//         icon: HugeIcons.strokeRoundedDelete01,
//         label: 'Delete',
//         color: CkColors.error500,
//         onTap: () { /* ... */ },
//       ),
//     ],
//   )
// =============================================================================

class AppMenuItem {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  /// Explicit color for the item. If null, uses the default primary text color.
  final Color? color;

  const AppMenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });
}

class AppPopupMenu extends StatelessWidget {
  final List<AppMenuItem> items;
  final Widget? trigger;

  const AppPopupMenu({
    super.key,
    required this.items,
    this.trigger,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = AppColors.surface(context);

    return PopupMenuButton<int>(
      icon: trigger == null
          ? Icon(
              HugeIcons.strokeRoundedMoreHorizontal,
              color: AppColors.muted(context),
            )
          : null,
      child: trigger,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.08)
              : CkColors.neutral1000.withValues(alpha: 0.06),
        ),
      ),
      color: surface,
      elevation: 8,
      shadowColor: CkColors.neutral1000.withValues(alpha: isDark ? 0.4 : 0.12),
      offset: const Offset(0, 8),
      onSelected: (index) => items[index].onTap(),
      itemBuilder: (_) => List.generate(items.length, (i) {
        final item = items[i];
        final itemColor = item.color ?? AppColors.primary(context);
        return PopupMenuItem<int>(
          value: i,
          child: Row(
            children: [
              Icon(item.icon, size: 18, color: itemColor),
              const SizedBox(width: AppSpacing.px10),
              Text(
                item.label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textMd,
                  fontWeight: AppTypography.medium,
                  color: itemColor,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
