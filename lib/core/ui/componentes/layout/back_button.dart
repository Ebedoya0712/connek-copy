import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:go_router/go_router.dart';

/// A reusable back button that integrates with GoRouter.
///
/// Renders a circular icon button with a translucent background.
/// Automatically hides itself when there is no route to pop back to.
class AppBackButton extends StatelessWidget {
  /// Custom callback. If null, defaults to `context.pop()`.
  final VoidCallback? onPressed;

  /// Icon size. Defaults to 20.
  final double iconSize;

  /// Overall button size (diameter). Defaults to 36.
  final double size;

  /// Background color. If null, uses the card color at 50% opacity.
  final Color? backgroundColor;

  /// Icon color. If null, uses the theme icon color.
  final Color? iconColor;

  const AppBackButton({
    super.key,
    this.onPressed,
    this.iconSize = 20,
    this.size = 36,
    this.backgroundColor,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.of(context);
    // Hide the button when there is nowhere to go back to.
    if (onPressed == null && !router.canPop()) {
      return SizedBox(width: size, height: size);
    }

    final theme = Theme.of(context);
    final bgColor =
        backgroundColor ?? theme.cardColor.withValues(alpha: 0.5);
    final fgColor = iconColor ?? theme.iconTheme.color;

    return SizedBox(
      width: size,
      height: size,
      child: Material(
        color: bgColor,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed ?? () => context.pop(),
          child: Center(
            child: Icon(
              HugeIcons.strokeRoundedArrowLeft01,
              size: iconSize,
              color: fgColor,
            ),
          ),
        ),
      ),
    );
  }
}
