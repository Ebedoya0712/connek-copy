import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

enum AppBadgeVariant { primary, secondary, destructive, outline, success, error, warning, neutral }

/// React-style Component: AppBadge
/// Props: text, variant, icon, onTap
/// Defaults to "Pending" text with neutral (blue) color.
class AppBadge extends StatelessWidget {
  final String text;
  final AppBadgeVariant variant;
  final IconData? icon;
  final VoidCallback? onTap;

  const AppBadge({
    super.key,
    this.text = 'Pending',
    this.variant = AppBadgeVariant.neutral,
    this.icon,
    this.onTap,
  });

  factory AppBadge.primary(
    String text, {
    IconData? icon,
    VoidCallback? onTap,
  }) {
    return AppBadge(
      text: text,
      variant: AppBadgeVariant.primary,
      icon: icon,
      onTap: onTap,
    );
  }

  factory AppBadge.secondary(
    String text, {
    IconData? icon,
    VoidCallback? onTap,
  }) {
    return AppBadge(
      text: text,
      variant: AppBadgeVariant.secondary,
      icon: icon,
      onTap: onTap,
    );
  }

  factory AppBadge.destructive(
    String text, {
    IconData? icon,
    VoidCallback? onTap,
  }) {
    return AppBadge(
      text: text,
      variant: AppBadgeVariant.destructive,
      icon: icon,
      onTap: onTap,
    );
  }

  factory AppBadge.outline(
    String text, {
    IconData? icon,
    VoidCallback? onTap,
  }) {
    return AppBadge(
      text: text,
      variant: AppBadgeVariant.outline,
      icon: icon,
      onTap: onTap,
    );
  }

  factory AppBadge.success(
    String text, {
    IconData? icon,
    VoidCallback? onTap,
  }) {
    return AppBadge(
      text: text,
      variant: AppBadgeVariant.success,
      icon: icon,
      onTap: onTap,
    );
  }

  factory AppBadge.error(
    String text, {
    IconData? icon,
    VoidCallback? onTap,
  }) {
    return AppBadge(
      text: text,
      variant: AppBadgeVariant.error,
      icon: icon,
      onTap: onTap,
    );
  }

  factory AppBadge.warning(
    String text, {
    IconData? icon,
    VoidCallback? onTap,
  }) {
    return AppBadge(
      text: text,
      variant: AppBadgeVariant.warning,
      icon: icon,
      onTap: onTap,
    );
  }

  factory AppBadge.neutral(
    String text, {
    IconData? icon,
    VoidCallback? onTap,
  }) {
    return AppBadge(
      text: text,
      variant: AppBadgeVariant.neutral,
      icon: icon,
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);

    Color? backgroundColor;
    Color? foregroundColor;

    switch (variant) {
      case AppBadgeVariant.primary:
        backgroundColor = theme.colorScheme.primary;
        foregroundColor = theme.colorScheme.primaryForeground;
        break;
      case AppBadgeVariant.secondary:
        backgroundColor = theme.colorScheme.secondary;
        foregroundColor = theme.colorScheme.secondaryForeground;
        break;
      case AppBadgeVariant.destructive:
        backgroundColor = theme.colorScheme.destructive;
        foregroundColor = theme.colorScheme.destructiveForeground;
        break;
      case AppBadgeVariant.outline:
        backgroundColor = Colors.transparent;
        foregroundColor = theme.colorScheme.foreground;
        break;
      case AppBadgeVariant.success:
        backgroundColor = AppColors.success.withOpacity(0.1);
        foregroundColor = CkColors.success600;
        break;
      case AppBadgeVariant.error:
        backgroundColor = AppColors.error.withOpacity(0.1);
        foregroundColor = CkColors.error500;
        break;
      case AppBadgeVariant.warning:
        backgroundColor = AppColors.warning.withOpacity(0.1);
        foregroundColor = CkColors.warning500;
        break;
      case AppBadgeVariant.neutral:
        backgroundColor = AppColors.info.withOpacity(0.1);
        foregroundColor = CkColors.info600;
        break;
    }

    return GestureDetector(
      onTap: onTap,
      child: ShadBadge(
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: foregroundColor),
              const SizedBox(width: 4),
            ],
            Text(text),
          ],
        ),
      ),
    );
  }
}
