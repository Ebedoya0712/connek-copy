import 'package:flutter/material.dart';
import 'package:heroicons/heroicons.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Drop-in replacement for `Icon(...)` that paints a Heroicon (outline/stroke).
///
/// Allows the rest of the app to keep using a single `Icon(...)`-shaped widget
/// while we migrate from HugeIcons → Heroicons stroke.
///
/// Usage:
/// ```dart
/// AppIcon(HeroIcons.home, size: 22, color: CkColors.neutral0)
/// ```
class AppIcon extends StatelessWidget {
  final HeroIcons icon;
  final double size;
  final Color? color;

  const AppIcon(this.icon, {super.key, this.size = 22, this.color});

  @override
  Widget build(BuildContext context) {
    return HeroIcon(
      icon,
      size: size,
      color: color ?? IconTheme.of(context).color,
      // outline = stroke style (que es lo que querías)
    );
  }
}
