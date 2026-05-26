import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../models/activity_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

const _kGreen  = CkColors.success500;
const _kBlue   = CkColors.info500;
const _kAmber  = CkColors.warning500;
const _kViolet = CkColors.secondary500;

bool _isValidUrl(String? url) =>
    url != null &&
    url.isNotEmpty &&
    (url.startsWith('http://') || url.startsWith('https://'));

class ActivityCard extends StatelessWidget {
  final Activity activity;

  const ActivityCard({super.key, required this.activity});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final actColor = _getActivityColor(cs);

    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outlineVariant, width: 1),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Employee + Time
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: cs.primaryContainer,
                backgroundImage: _isValidUrl(activity.employee?.profileImage)
                    ? NetworkImage(activity.employee!.profileImage!)
                    : null,
                child: !_isValidUrl(activity.employee?.profileImage)
                    ? Text(
                        activity.employee?.name.substring(0, 1).toUpperCase() ??
                            '?',
                        style: TextStyle(
                          color: cs.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      activity.employee?.name ?? 'Empleado',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      activity.timeAgo,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),

              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: actColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  activity.activityTypeEmoji,
                  style: const TextStyle(fontSize: 18),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          Text(
            activity.content,
            style: theme.textTheme.bodyMedium,
          ),

          if (activity.task != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Row(
                children: [
                  Icon(HugeIcons.strokeRoundedTask01, size: 14, color: cs.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      activity.task!.title,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Color _getActivityColor(ColorScheme cs) {
    switch (activity.activityType) {
      case 'task_completed':
        return _kGreen;
      case 'time_logged':
        return _kBlue;
      case 'task_assigned':
        return _kAmber;
      case 'status_update':
        return _kViolet;
      default:
        return cs.onSurfaceVariant;
    }
  }
}
