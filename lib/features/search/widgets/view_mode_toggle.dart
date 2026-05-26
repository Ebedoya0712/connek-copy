import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';

import '../providers/view_mode_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Tiny segmented control: list ⇄ grid. Tap toggles, the active half is
/// filled. Reads from and writes to [viewModeProvider] for the given
/// [ViewModeContext], so the choice is remembered across sessions.
class ViewModeToggle extends ConsumerWidget {
  final ViewModeContext context;

  const ViewModeToggle({super.key, required this.context});

  @override
  Widget build(BuildContext ctx, WidgetRef ref) {
    final mode = ref.watch(viewModeProvider(context));
    final isDark = Theme.of(ctx).brightness == Brightness.dark;

    final bgColor = isDark ? CkBnk.bnk2 : CkColors.neutral100;
    final activeBg = isDark ? CkColors.neutral700 : CkColors.neutral0;
    final activeIcon = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final inactiveIcon =
        isDark ? CkColors.neutral400 : CkColors.neutral500;
    final borderColor =
        isDark ? CkColors.neutral700 : CkColors.neutral200;

    Widget half({
      required IconData icon,
      required bool active,
      required VoidCallback onTap,
    }) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: active ? activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: CkColors.neutral1000.withValues(alpha: 0.06),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Icon(
            icon,
            size: 16,
            color: active ? activeIcon : inactiveIcon,
          ),
        ),
      );
    }

    final notifier = ref.read(viewModeProvider(context).notifier);

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          half(
            icon: HugeIcons.strokeRoundedLeftToRightListBullet,
            active: mode == ViewMode.list,
            onTap: () => notifier.set(ViewMode.list),
          ),
          half(
            icon: HugeIcons.strokeRoundedDashboardSquare01,
            active: mode == ViewMode.grid,
            onTap: () => notifier.set(ViewMode.grid),
          ),
        ],
      ),
    );
  }
}
