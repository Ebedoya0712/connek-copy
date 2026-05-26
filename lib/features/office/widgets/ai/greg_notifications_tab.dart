import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/theme/locale_provider.dart';
import 'greg_components.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class GregNotificationsTab extends ConsumerWidget {
  final bool notifications;
  final bool isSwitchLoading;
  final ValueChanged<bool> onChanged;

  const GregNotificationsTab({
    super.key,
    required this.notifications,
    required this.isSwitchLoading,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationProvider).value ?? {};

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
      children: [
        GregCard(
          title: t['greg_notif_title'] ?? 'Notifications & Alerts',
          icon: HugeIcons.strokeRoundedNotification01,
          children: [
            Text(
              t['greg_notif_desc'] ?? 'Choose when to receive notifications about Greg.',
              style: TextStyle(
                  color: CkColors.neutral0.withValues(alpha: 0.5), fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 16),
            GregSwitchRow(
              title: t['greg_notif_switch_title'] ?? 'Receive Greg alerts',
              subtitle: t['greg_notif_switch_subtitle'] ??
                  "We'll notify you when Greg needs help or completes important tasks.",
              value: notifications,
              loading: isSwitchLoading,
              onChanged: onChanged,
            ),
          ],
        ),
      ],
    );
  }
}
