import 'package:flutter/material.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// A widget that wraps its child and allows swiping from the left edge
/// to navigate back (iOS-style back swipe gesture).
///
/// Works by detecting a horizontal drag starting near the left edge,
/// animating the child sliding to the right, and popping/calling onBack
/// when the threshold is exceeded.
class SwipeBackWrapper extends StatefulWidget {
  final Widget child;

  /// Called when the swipe-back gesture completes.
  /// If null, defaults to Navigator.pop(context).
  final VoidCallback? onBack;

  /// The minimum horizontal distance ratio (0.0 - 1.0) the user must swipe
  /// to trigger the back action. Default is 0.25 (25% of screen width).
  final double swipeThreshold;

  /// Maximum starting x position (in logical pixels) from the left edge
  /// to recognize as a back-swipe. Default is 60.
  final double edgeWidth;

  /// Whether the swipe back gesture is enabled. Default is true.
  final bool enabled;

  const SwipeBackWrapper({
    super.key,
    required this.child,
    this.onBack,
    this.swipeThreshold = 0.25,
    this.edgeWidth = 60.0,
    this.enabled = true,
  });

  @override
  State<SwipeBackWrapper> createState() => _SwipeBackWrapperState();
}

class _SwipeBackWrapperState extends State<SwipeBackWrapper>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  double _dragOffset = 0.0;
  bool _isDragging = false;
  bool _isAnimatingBack = false;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    if (!widget.enabled || _isAnimatingBack) return;
    _isDragging = true;
    _dragOffset = 0.0;
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (!_isDragging || _isAnimatingBack) return;
    setState(() {
      _dragOffset = (_dragOffset + details.delta.dx).clamp(
        0.0,
        MediaQuery.of(context).size.width,
      );
    });
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (!_isDragging || _isAnimatingBack) return;

    final screenWidth = MediaQuery.of(context).size.width;
    final ratio = _dragOffset / screenWidth;
    final velocity = details.primaryVelocity ?? 0;

    if (ratio >= widget.swipeThreshold || velocity > 600) {
      // ── Threshold exceeded → slide out entirely then navigate back ──
      _isAnimatingBack = true;
      final startOffset = _dragOffset;
      final remaining = screenWidth - startOffset;

      _animController.reset();
      _animController.duration = Duration(
        milliseconds: (remaining / screenWidth * 200).clamp(80, 200).toInt(),
      );

      late final VoidCallback listener;
      listener = () {
        if (mounted) {
          setState(() {
            _dragOffset = startOffset + remaining * _animController.value;
          });
        }
      };
      _animController.addListener(listener);

      _animController.forward().then((_) {
        _animController.removeListener(listener);
        if (mounted) {
          if (widget.onBack != null) {
            widget.onBack!();
          } else {
            Navigator.of(context).maybePop();
          }
          // Reset state after navigation
          Future.delayed(const Duration(milliseconds: 50), () {
            if (mounted) {
              setState(() {
                _dragOffset = 0.0;
                _isDragging = false;
                _isAnimatingBack = false;
              });
              _animController.reset();
            }
          });
        }
      });
    } else {
      // ── Below threshold → snap back ──
      final startOffset = _dragOffset;

      _animController.reset();
      _animController.duration = const Duration(milliseconds: 200);

      late final VoidCallback listener;
      listener = () {
        if (mounted) {
          setState(() {
            _dragOffset = startOffset * (1.0 - _animController.value);
          });
        }
      };
      _animController.addListener(listener);

      _animController.forward().then((_) {
        _animController.removeListener(listener);
        if (mounted) {
          setState(() {
            _dragOffset = 0.0;
            _isDragging = false;
          });
          _animController.reset();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;

    final screenWidth = MediaQuery.of(context).size.width;
    final ratio = screenWidth > 0 ? (_dragOffset / screenWidth) : 0.0;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: _onHorizontalDragStart,
      onHorizontalDragUpdate: _onHorizontalDragUpdate,
      onHorizontalDragEnd: _onHorizontalDragEnd,
      child: Stack(
        children: [
          // Shadow / scrim behind the page during swipe
          if (_dragOffset > 0)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: CkColors.neutral1000.withValues(alpha: 0.4 * (1.0 - ratio)),
                ),
              ),
            ),

          // The actual page content, translated
          Transform.translate(
            offset: Offset(_dragOffset, 0),
            child: widget.child,
          ),

          // Left-edge drag indicator
          if (_dragOffset > 8)
            Positioned(
              left: _dragOffset - 22,
              top: MediaQuery.of(context).size.height * 0.45,
              child: Opacity(
                opacity: ratio.clamp(0.0, 1.0),
                child: Container(
                  width: 22,
                  height: 40,
                  decoration: BoxDecoration(
                    color: CkColors.neutral0.withValues(alpha: 0.18),
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(10),
                    ),
                  ),
                  child: Icon(
                    Icons.chevron_left_rounded,
                    color: CkColors.neutral0.withValues(
                      alpha: ratio.clamp(0.3, 0.9),
                    ),
                    size: 18,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
