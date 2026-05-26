import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connek_frontend/routes/app_router.dart' show subAppBarCollapsedProvider;
import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'header_builder.dart';

/// Spacer that matches the floating header height for the current route.
/// - Hidden routes → 0
/// - Pill-menu routes → status bar + topInset + offset + header + menu + paddings
/// - Everything else → status bar + topInset + offset + header + bottom padding
///
/// IMPORTANT: this MUST mirror the padding math inside [AppHeaderWidget.build]
/// (header_builder.dart). When the header padding changes there, change this
/// helper too — otherwise content slides under the floating header.
///
/// Header layout (from header_builder.dart):
///   padding.top    = clamp(statusBar, 0, 24) + 2 + 40
///   row height     = appBarHeaderHeight (60)
///   pill menu      = appBarMenuHeight (48) + 8 top padding when visible
///   padding.bottom = 8
class EmptySpace extends ConsumerWidget {
  final double? height;
  const EmptySpace({super.key, this.height});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (height != null) return SizedBox(height: height);

    final config = HeaderConfig.of(context);
    if (!config.showHeader) return const SizedBox.shrink();

    final statusBar = MediaQuery.paddingOf(context).top.clamp(0.0, 24.0);

    // status bar inset + extra header offset (matches header_builder.dart:513)
    double h = statusBar + 2 + 40;
    // header row (oculta en /business — pidieron quitar el appbar y
    // dejar solo el pill menu como navegación)
    if (!config.hideTopRow) {
      h += AppComponents.appBarHeaderHeight;
    }
    // bottom padding inside the header container
    h += 8;
    // pill menu (visible when group route + not collapsed)
    if (config.showPillMenu &&
        !ref.watch(subAppBarCollapsedProvider)) {
      h += 8 + AppComponents.appBarMenuHeight;
    }
    // small breathing room so page titles don't touch the glass border
    h += 8;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      height: h,
    );
  }
}
