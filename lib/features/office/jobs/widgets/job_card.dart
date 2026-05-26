import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import '../models/job_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class JobCard extends StatelessWidget {
  final Job job;
  final bool isDark;
  final VoidCallback onTap;

  const JobCard({
    super.key,
    required this.job,
    required this.isDark,
    required this.onTap,
  });

  String get _timeAgo {
    final diff = DateTime.now().difference(job.createdAt);
    if (diff.inDays > 0) return '${diff.inDays}d';
    if (diff.inHours > 0) return '${diff.inHours}h';
    return '${diff.inMinutes}m';
  }

  String get _initials {
    final parts = job.name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return job.name.isNotEmpty ? job.name[0].toUpperCase() : 'J';
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk2 : CkColors.neutral0,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.07)
                : CkColors.neutral1000.withValues(alpha: 0.06),
          ),
          boxShadow: isDark
              ? []
              : [
                  BoxShadow(
                    color: CkColors.neutral1000.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Top row: initials + name + time + status ──
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isDark
                          ? job.status.color.withValues(alpha: 0.15)
                          : job.status.backgroundColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Text(
                        _initials,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: job.status.color,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      job.name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? CkColors.neutral0
                            : CkColors.neutral800,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        _timeAgo,
                        style: TextStyle(
                          fontSize: 11,
                          color: CkColors.neutral500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? job.status.backgroundColorDark
                              : job.status.backgroundColor,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          job.status.label,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: job.status.color,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              // ── Description ──
              if (job.description.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  job.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? CkColors.white60 : CkColors.black54,
                    height: 1.4,
                  ),
                ),
              ],

              // ── Bottom row: employee + location ──
              const SizedBox(height: 10),
              Divider(
                height: 1,
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.06)
                    : CkColors.neutral1000.withValues(alpha: 0.06),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (job.assignedEmployeeName != null) ...[
                    Icon(
                      HugeIcons.strokeRoundedUser,
                      size: 14,
                      color: CkColors.primary500,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      job.assignedEmployeeName!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: isDark ? CkColors.white70 : CkColors.black54,
                      ),
                    ),
                  ] else ...[
                    Icon(
                      HugeIcons.strokeRoundedUserAdd01,
                      size: 14,
                      color: CkColors.neutral400,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Unassigned',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: CkColors.neutral400,
                      ),
                    ),
                  ],
                  if (job.location != null) ...[
                    const Spacer(),
                    Icon(
                      HugeIcons.strokeRoundedLocation01,
                      size: 13,
                      color: CkColors.neutral500,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        job.location!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: CkColors.neutral500,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
