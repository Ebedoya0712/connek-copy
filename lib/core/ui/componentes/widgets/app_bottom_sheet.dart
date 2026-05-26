import 'package:flutter/material.dart';
import 'package:connek_frontend/core/theme/app_tokens.dart';

/// Shows a modal bottom sheet with consistent height, rounded corners,
/// and transparent background. Wraps the [child] in a sized, clipped container.
///
/// Usage:
/// ```dart
/// showAppBottomSheet(context: context, child: MyPage());
/// ```
Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required Widget child,
  double? heightFactor,
  bool useRootNavigator = true,
}) {
  final factor = heightFactor ?? AppComponents.bottomSheetHeightFactor;

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: useRootNavigator,
    backgroundColor: Colors.transparent,
    builder: (_) => SizedBox(
      height: MediaQuery.of(context).size.height * factor,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(20),
        ),
        child: child,
      ),
    ),
  );
}
