import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Tactile press wrapper: scales down + light haptic on tap.
///
/// Use anywhere a button/tile should "feel" pressed. Keeps the visual
/// untouched — only adds scale + haptic. Replaces ad-hoc
/// `GestureDetector + AnimatedScale + _pressed` boilerplate.
class CkPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;
  final Duration duration;
  final bool haptic;
  final HitTestBehavior behavior;

  const CkPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedScale = 0.94,
    this.duration = const Duration(milliseconds: 110),
    this.haptic = true,
    this.behavior = HitTestBehavior.opaque,
  });

  @override
  State<CkPressable> createState() => _CkPressableState();
}

class _CkPressableState extends State<CkPressable> {
  bool _down = false;

  void _setDown(bool v) {
    if (_down == v) return;
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: widget.behavior,
      onTapDown: widget.onTap == null ? null : (_) => _setDown(true),
      onTapUp: widget.onTap == null
          ? null
          : (_) {
              _setDown(false);
              if (widget.haptic) HapticFeedback.lightImpact();
              widget.onTap?.call();
            },
      onTapCancel: () => _setDown(false),
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.mediumImpact();
              widget.onLongPress?.call();
            },
      child: AnimatedScale(
        scale: _down ? widget.pressedScale : 1.0,
        duration: widget.duration,
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}
