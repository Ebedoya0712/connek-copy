import 'package:flutter/material.dart';

/// A [SizedBox] that inserts the exact vertical space needed to clear the
/// floating glass header above page content.
///
/// Pages where `applyMainTopPadding` is `false` (Business, Office, etc.) must
/// place this as the **first child** of their scrollable content so the header
/// never obscures the top of the page.
///
/// Standard [headerContentHeight] values:
///   - Client with pill tabs : `122.0`  (114 px content + 8 px breathing room)
///   - Business / Office     : `134.0`  (default)
class PageTopSpacer extends StatelessWidget {
  /// Height of the glass-header content below the device status bar.
  ///
  /// Defaults to `134.0`, which is correct for Business and Office views.
  final double headerContentHeight;

  const PageTopSpacer({
    this.headerContentHeight = 114.0,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.paddingOf(context).top + headerContentHeight,
    );
  }
}
