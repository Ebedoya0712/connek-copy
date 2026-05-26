import 'package:flutter/material.dart';
import 'layout.dart';

/// Base scaffold for pages inside the shell (with app bar + nav bar).
///
/// Exposes [topClearance] and [bottomClearance] so scroll views can use
/// them as padding. Content fills the full screen and scrolls behind
/// both the glass header and the bottom nav bar.
///
/// ```dart
/// class MyPage extends StatelessWidget {
///   Widget build(BuildContext context) {
///     return AppPage(
///       builder: (topClearance, bottomClearance) => ListView(
///         padding: EdgeInsets.only(
///           top: topClearance,
///           bottom: bottomClearance,
///           left: 20, right: 20,
///         ),
///         children: [ ... ],
///       ),
///     );
///   }
/// }
/// ```
class AppPage extends StatelessWidget {
  /// Builder that receives top and bottom clearance values.
  /// Use these as padding inside your scroll view.
  final Widget Function(double topClearance, double bottomClearance) builder;

  /// Height of the glass header content below the status bar.
  final double headerHeight;

  /// Whether to constrain content width.
  final double? maxWidth;

  const AppPage({
    super.key,
    required this.builder,
    this.headerHeight = 120.0,
    this.maxWidth,
  });

  @override
  Widget build(BuildContext context) {
    final topClearance =
        MediaQuery.paddingOf(context).top + headerHeight;
    final bottomClearance = AppLayoutMetrics.bottomNavOf(context);

    Widget content = builder(topClearance, bottomClearance);

    if (maxWidth != null) {
      content = Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth!),
          child: content,
        ),
      );
    }

    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: content,
    );
  }
}
