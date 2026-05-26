import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/features/notifications/presentation/providers/notification_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Bell icon with unread-count badge — visual contract matches the
/// `_HeaderIconButton` used in the global app header (header_builder.dart):
///   * blue badge (#2563EB), white/dark border, rounded-rectangle with
///     min 18x18 size and 99+ overflow cap
///   * tap goes to /notifications via context.go (not push) so the shell
///     route mounts correctly when triggered from an embedded sub-page.
class NotificationBell extends ConsumerWidget {
  final double size;
  final Color? color;
  // Default size 24 to match the header's _HeaderIconButton.
  const NotificationBell({super.key, this.size = 24, this.color});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadNotificationCountProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = color ?? (isDark ? CkColors.neutral0 : CkColors.black87);

    final button = Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => context.go('/notifications'),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: Icon(
            HugeIcons.strokeRoundedNotification01,
            size: size,
            color: iconColor,
          ),
        ),
      ),
    );

    if (unread <= 0) return button;

    final label = unread > 99 ? '99+' : '$unread';
    return Stack(
      clipBehavior: Clip.none,
      children: [
        button,
        Positioned(
          top: -2,
          right: -2,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
            decoration: BoxDecoration(
              color: CkColors.info600,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark
                    ? CkBnk.bnk1
                    : CkColors.neutral0,
                width: 1.5,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: const TextStyle(
                color: CkColors.neutral0,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                height: 1.0,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
