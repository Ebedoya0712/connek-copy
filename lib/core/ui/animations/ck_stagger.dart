import 'package:animate_do/animate_do.dart';
import 'package:flutter/material.dart';

/// Wraps a child so it enters with [FadeInUp] using a per-item delay.
///
/// Useful inside `ListView.builder` / `Column.children.mapIndexed` to
/// stagger a series of cards or rows. Set [index] to the position in
/// the list. Total delay caps at [maxDelayMs] so long lists don't lag.
class CkStaggerItem extends StatelessWidget {
  final int index;
  final Widget child;
  final int delayPerItemMs;
  final int maxDelayMs;
  final int durationMs;
  final double from;

  const CkStaggerItem({
    super.key,
    required this.index,
    required this.child,
    this.delayPerItemMs = 55,
    this.maxDelayMs = 500,
    this.durationMs = 380,
    this.from = 20,
  });

  @override
  Widget build(BuildContext context) {
    final delay = (index * delayPerItemMs).clamp(0, maxDelayMs);
    return FadeInUp(
      duration: Duration(milliseconds: durationMs),
      delay: Duration(milliseconds: delay),
      from: from,
      child: child,
    );
  }
}

/// Convenience: a page-level entrance fade. Wrap the body of a Scaffold
/// or the root widget of a route to give it a premium fade+rise feel.
class CkPageEntry extends StatelessWidget {
  final Widget child;
  final int durationMs;
  final double from;

  const CkPageEntry({
    super.key,
    required this.child,
    this.durationMs = 420,
    this.from = 14,
  });

  @override
  Widget build(BuildContext context) {
    return FadeInUp(
      duration: Duration(milliseconds: durationMs),
      from: from,
      child: child,
    );
  }
}
