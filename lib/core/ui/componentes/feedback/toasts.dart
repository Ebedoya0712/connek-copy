import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Global key used by [AppToast] to reach the overlay state.
final appToastOverlayKey = GlobalKey<AppToastOverlayState>();

/// Renders toast notifications above **all** other content — including modals
/// and bottom sheets.
///
/// Must be placed in [ShadApp.builder] so it sits above the navigator.
class AppToastOverlay extends StatefulWidget {
  final Widget child;
  AppToastOverlay({required this.child}) : super(key: appToastOverlayKey);

  @override
  State<AppToastOverlay> createState() => AppToastOverlayState();
}

class AppToastOverlayState extends State<AppToastOverlay> {
  final List<_ToastEntry> _queue = [];

  void show(ShadToast toast) {
    final entry = _ToastEntry(toast);
    setState(() => _queue.add(entry));
    entry.timer = Timer(const Duration(seconds: 5), () => _dismiss(entry));
  }

  void _dismiss(_ToastEntry entry) {
    entry.timer?.cancel();
    if (mounted && _queue.remove(entry)) setState(() {});
  }

  @override
  void dispose() {
    for (final e in _queue) {
      e.timer?.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_queue.isNotEmpty)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: _queue
                      .map((e) => GestureDetector(
                            onTap: () => _dismiss(e),
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: e.toast,
                            ),
                          ))
                      .toList(),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ToastEntry {
  final ShadToast toast;
  Timer? timer;
  _ToastEntry(this.toast);
}

/// Design System: Toast Helpers
class AppToast {
  /// Show a simple message toast (above all overlays).
  static void show(
    BuildContext context, {
    required String title,
    String? description,
    Widget? action,
  }) {
    appToastOverlayKey.currentState?.show(
      ShadToast(
        title: Text(title),
        description: description != null ? Text(description) : null,
        action: action,
      ),
    );
  }

  /// Show a destructive/error toast (above all overlays).
  static void showError(
    BuildContext context, {
    required String title,
    String? description,
    Widget? action,
  }) {
    appToastOverlayKey.currentState?.show(
      ShadToast.destructive(
        title: Text(title),
        description: description != null ? Text(description) : null,
        action: action,
      ),
    );
  }
}
