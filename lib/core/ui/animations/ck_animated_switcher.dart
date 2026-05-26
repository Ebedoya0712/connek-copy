import 'package:flutter/material.dart';

/// Cross-fade + horizontal slide between tab/page content.
///
/// Behaves like Material's shared axis (X). Direction auto-derived
/// from a [direction] hint — caller passes +1 for forward, -1 for back.
/// Children must have a unique [ValueKey] for the switcher to detect
/// the change.
class CkAnimatedTabSwitcher extends StatelessWidget {
  final Widget child;

  /// +1 = next, -1 = previous. Controls slide direction.
  final int direction;
  final Duration duration;

  const CkAnimatedTabSwitcher({
    super.key,
    required this.child,
    this.direction = 1,
    this.duration = const Duration(milliseconds: 280),
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [
          ...previous,
          ?current,
        ],
      ),
      transitionBuilder: (child, animation) {
        // Incoming slides from +direction; outgoing slides to -direction.
        final isIncoming = child.key == this.child.key;
        final beginX = isIncoming ? 0.10 * direction : -0.10 * direction;
        final offset = Tween<Offset>(
          begin: Offset(beginX, 0),
          end: Offset.zero,
        ).animate(animation);

        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: offset,
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
