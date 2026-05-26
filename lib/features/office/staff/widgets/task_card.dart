import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../models/task_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// Priority colors
const _kUrgent = CkColors.error500;
const _kHigh   = CkColors.warning500;
const _kMedium = CkColors.info500;
const _kLow    = CkColors.neutral400;

/// Jira-style task card used in both business kanban and employee list views.
///
/// [onTap] — opens the task detail sheet (caller decides which one).
/// [showStatusBadge] — true in employee list view (columns don't imply status).
/// [compact] — true for drag feedback (skip image, smaller).
class TaskCard extends StatelessWidget {
  final Task task;
  final VoidCallback? onTap;
  final bool showStatusBadge;
  final bool compact;

  const TaskCard({
    super.key,
    required this.task,
    this.onTap,
    this.showStatusBadge = false,
    this.compact = false,
  });

  Color get _priorityColor => switch (task.priority) {
    'urgent' => _kUrgent,
    'high'   => _kHigh,
    'medium' => _kMedium,
    _        => _kLow,
  };

  IconData get _priorityIcon => switch (task.priority) {
    'urgent' => Icons.keyboard_double_arrow_up_rounded,
    'high'   => Icons.keyboard_arrow_up_rounded,
    'medium' => Icons.remove_rounded,
    _        => Icons.keyboard_arrow_down_rounded,
  };

  String get _priorityLabel => switch (task.priority) {
    'urgent' => 'Urgente',
    'high'   => 'Alta',
    'medium' => 'Media',
    _        => 'Baja',
  };

  Color _statusColor(String s) => switch (s) {
    'pending'     => CkColors.warning500,
    'in_progress' => CkColors.info500,
    'completed'   => CkColors.success500,
    _             => _kLow,
  };

  String _statusLabel(String s) => switch (s) {
    'pending'     => 'Pendiente',
    'in_progress' => 'En curso',
    'completed'   => 'Completada',
    _             => s,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.4)),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: isDark ? 0.18 : 0.05),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Priority stripe across top
              Container(
                height: 3,
                decoration: BoxDecoration(
                  color: _priorityColor,
                  borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(10)),
                ),
              ),

              // Cover image
              if (!compact &&
                  task.coverImage != null &&
                  task.coverImage!.isNotEmpty)
                CachedNetworkImage(
                  imageUrl: task.coverImage!,
                  height: 120,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Container(
                    height: 120,
                    color: cs.surfaceContainerHighest,
                  ),
                  errorWidget: (_, __, ___) => const SizedBox.shrink(),
                ),

              // Content
              Padding(
                padding: EdgeInsets.fromLTRB(
                    10, compact ? 6 : 10, 10, compact ? 6 : 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Labels row
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (showStatusBadge)
                          _Badge(
                            label: _statusLabel(task.status),
                            color: _statusColor(task.status),
                          ),
                        _Badge(
                          label: _priorityLabel,
                          color: _priorityColor,
                          icon: _priorityIcon,
                        ),
                        if (task.isOverdue)
                          const _Badge(
                            label: 'Vencida',
                            color: _kUrgent,
                            icon: HugeIcons.strokeRoundedAlert01,
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    // Title
                    Text(
                      task.title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                        decoration: task.isCompleted
                            ? TextDecoration.lineThrough
                            : null,
                        color: task.isCompleted
                            ? cs.onSurfaceVariant
                            : null,
                      ),
                      maxLines: compact ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                    ),

                    // Description preview
                    if (!compact &&
                        task.description != null &&
                        task.description!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        task.description!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                          height: 1.3,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],

                    const SizedBox(height: 8),

                    // Bottom row: ID + due + avatars
                    Row(
                      children: [
                        // Task ID
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'T-${task.id}',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),

                        // Due date
                        if (task.dueDate != null) ...[
                          const SizedBox(width: 6),
                          Icon(
                            HugeIcons.strokeRoundedClock01,
                            size: 11,
                            color: task.isOverdue
                                ? _kUrgent
                                : cs.onSurfaceVariant.withValues(alpha: 0.5),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            _formatDate(task.dueDate!),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: task.isOverdue
                                  ? _kUrgent
                                  : cs.onSurfaceVariant
                                      .withValues(alpha: 0.5),
                            ),
                          ),
                        ],

                        // Location indicator
                        if (task.hasLocation) ...[
                          const SizedBox(width: 6),
                          Icon(
                            HugeIcons.strokeRoundedLocation01,
                            size: 11,
                            color: cs.onSurfaceVariant.withValues(alpha: 0.5),
                          ),
                        ],

                        const Spacer(),

                        // Assignee avatars (stacked)
                        if (task.assignments.isNotEmpty)
                          SizedBox(
                            height: 22,
                            width: 22.0 +
                                (task.assignments.take(3).length - 1) * 14,
                            child: Stack(
                              children: [
                                for (var i = 0;
                                    i < task.assignments.take(3).length;
                                    i++)
                                  Positioned(
                                    left: i * 14.0,
                                    child: _AvatarCircle(
                                      name: task.assignments[i].employee
                                              ?.name ??
                                          '?',
                                      imageUrl: task.assignments[i].employee
                                          ?.profileImage,
                                      index: i,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(date.year, date.month, date.day);
    if (d == today) return 'Hoy';
    if (d == today.add(const Duration(days: 1))) return 'Manana';
    if (d.isBefore(today)) {
      final diff = today.difference(d).inDays;
      return 'Hace ${diff}d';
    }
    final months = [
      'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
      'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'
    ];
    return '${date.day} ${months[date.month - 1]}';
  }
}

// ── Badge ──────────────────────────────────────────────────────────────────

class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const _Badge({required this.label, required this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 10, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
                fontSize: 10, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

// ── Stacked avatar circle ──────────────────────────────────────────────────

class _AvatarCircle extends StatelessWidget {
  final String name;
  final String? imageUrl;
  final int index;

  const _AvatarCircle({
    required this.name,
    this.imageUrl,
    required this.index,
  });

  static const _colors = [
    CkColors.primary500,
    CkColors.success500,
    CkColors.warning500,
    CkColors.secondary500
  ];

  bool get _hasImage =>
      imageUrl != null &&
      imageUrl!.isNotEmpty &&
      (imageUrl!.startsWith('http://') || imageUrl!.startsWith('https://'));

  @override
  Widget build(BuildContext context) {
    final initial =
        name.isNotEmpty ? name.substring(0, 1).toUpperCase() : '?';
    final color = _colors[index % _colors.length];

    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: _hasImage ? null : color,
        shape: BoxShape.circle,
        border: Border.all(
            color: Theme.of(context).colorScheme.surface, width: 1.5),
        image: _hasImage
            ? DecorationImage(
                image: CachedNetworkImageProvider(imageUrl!),
                fit: BoxFit.cover,
              )
            : null,
      ),
      child: _hasImage
          ? null
          : Center(
              child: Text(initial,
                  style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: CkColors.neutral0)),
            ),
    );
  }
}
