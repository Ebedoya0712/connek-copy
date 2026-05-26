import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/app_dialog.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/file_upload_widget.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/core/network/api_client.dart';
import 'package:connek_frontend/core/utils/display.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/map_ui.dart';

import 'models/job_model.dart';
import 'providers/jobs_provider.dart';
import 'create_job_sheet.dart';
import '../providers/office_staff_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class JobDetailsSheet extends ConsumerStatefulWidget {
  final Job job;

  const JobDetailsSheet({super.key, required this.job});

  @override
  ConsumerState<JobDetailsSheet> createState() => _JobDetailsSheetState();
}

class _JobDetailsSheetState extends ConsumerState<JobDetailsSheet> {
  Future<void> _assignStaff(Job job, int staffId, String name) async {
    // Optimistic local update
    ref.read(jobsProvider.notifier).assignEmployee(job.id, name);

    final taskId = int.tryParse(job.id);
    if (taskId == null) return;

    try {
      // Las asignaciones viven en `task_assignments` y se hacen vía el
      // endpoint dedicado /tasks/{id}/assign. Antes se enviaba `staff_id`
      // a PUT /tasks/{id} pero ese campo no existe en la tabla y la
      // asignación se descartaba silenciosamente.
      final clientId = ref.read(clientIdProvider);
      await ref.read(apiClientProvider).postForm(
        '/tasks/$taskId/assign',
        fields: {
          'employee_id': staffId.toString(),
          if (clientId != null) 'assigned_by': clientId.toString(),
        },
      );
      // Refrescar para que la asignación real (con datos del empleado)
      // reemplace al optimistic update local.
      ref.invalidate(jobsProvider);
    } catch (e) {
      debugPrint('_assignStaff error: $e');
    }
  }

  void _deleteStorageFile(String url) {
    try {
      final uri = Uri.parse(url);
      final segments = uri.pathSegments;
      final bucketIndex = segments.indexOf('business');
      if (bucketIndex >= 0 && bucketIndex < segments.length - 1) {
        final filePath = segments.sublist(bucketIndex + 1).join('/');
        Supabase.instance.client.storage.from('business').remove([filePath]);
      }
    } catch (e) {
      debugPrint('_deleteStorageFile error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final locale = ref.watch(localeProvider);
    final bgColor = AppColors.scaffold(context);
    final cardColor = AppColors.surface(context);
    final textColor = AppColors.primary(context);
    final mutedColor = AppColors.muted(context);

    // Watch provider for live updates
    final liveJob = ref.watch(jobsProvider).value
            ?.where((j) => j.id == widget.job.id)
            .firstOrNull ??
        widget.job;

    return Scaffold(
      backgroundColor: bgColor,
      body: Column(
        children: [
          // ── Header ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.06)
                          : CkColors.neutral1000.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      HugeIcons.strokeRoundedArrowLeft01,
                      size: 20,
                      color: mutedColor,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Text(
                  'Job Details',
                  style: TextStyle(
                    fontSize: AppTypography.textLg,
                    fontWeight: AppTypography.semibold,
                    color: textColor,
                  ),
                ),
                const Spacer(),
                // Edit button
                GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        fullscreenDialog: true,
                        builder: (_) => CreateJobSheet(job: liveJob),
                      ),
                    );
                  },
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.06)
                          : CkColors.neutral1000.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      HugeIcons.strokeRoundedPencilEdit01,
                      size: 18,
                      color: mutedColor,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Delete button
                GestureDetector(
                  onTap: () => _handleDelete(liveJob),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: CkColors.error500.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      HugeIcons.strokeRoundedDelete01,
                      size: 18,
                      color: CkColors.error500,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Content ──
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Job info card ──
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark
                            ? CkColors.neutral0.withValues(alpha: 0.06)
                            : CkColors.neutral1000.withValues(alpha: 0.06),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Name
                        Text(
                          liveJob.name,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),

                        // Description
                        if (liveJob.description.trim().isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Text(
                            liveJob.description,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.6,
                              color: textColor.withValues(alpha: 0.8),
                            ),
                          ),
                        ],

                        const SizedBox(height: 20),

                        // ── Detail rows ──
                        _DetailRow(
                          icon: HugeIcons.strokeRoundedCalendar03,
                          label: 'Created',
                          value: formatDisplayDate(
                            liveJob.createdAt,
                            locale: locale,
                          ),
                          isDark: isDark,
                          textColor: textColor,
                          mutedColor: mutedColor,
                        ),

                        if (liveJob.dueDate != null) ...[
                          const SizedBox(height: 12),
                          _DetailRow(
                            icon: HugeIcons.strokeRoundedClock01,
                            label: 'Due Date',
                            value: formatDisplayDate(
                              liveJob.dueDate!,
                              locale: locale,
                            ),
                            isDark: isDark,
                            textColor: textColor,
                            mutedColor: mutedColor,
                          ),
                        ],

                        if (liveJob.location != null) ...[
                          const SizedBox(height: 12),
                          _DetailRow(
                            icon: HugeIcons.strokeRoundedLocation01,
                            label: 'Location',
                            value: liveJob.location!,
                            isDark: isDark,
                            textColor: textColor,
                            mutedColor: mutedColor,
                          ),
                        ],

                        const SizedBox(height: 12),
                        _DetailRow(
                          icon: HugeIcons.strokeRoundedUser,
                          label: 'Assigned',
                          value: liveJob.assignedEmployeeName ?? 'Unassigned',
                          isDark: isDark,
                          textColor: textColor,
                          mutedColor: mutedColor,
                          valueColor: liveJob.assignedEmployeeName != null
                              ? null
                              : CkColors.neutral500,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // ── Assign Employee button ──
                  GestureDetector(
                    onTap: () => _showAssignEmployeeModal(
                      liveJob,
                      isDark,
                      textColor,
                      mutedColor,
                    ),
                    child: Container(
                      width: double.infinity,
                      height: 52,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [CkColors.primary500, CkColors.primary700],
                        ),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: CkColors.primary500
                                .withValues(alpha: 0.3),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            HugeIcons.strokeRoundedUserAdd01,
                            size: 18,
                            color: CkColors.neutral0,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            liveJob.assignedEmployeeName != null
                                ? 'Reassign Employee'
                                : 'Assign Employee',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: CkColors.neutral0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ── Map ──
                  if (liveJob.latitude != null &&
                      liveJob.longitude != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Location',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                    if (liveJob.location != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            HugeIcons.strokeRoundedLocation01,
                            size: 14,
                            color: mutedColor,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              liveJob.location!,
                              style: TextStyle(
                                fontSize: 13,
                                color: mutedColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    MapUi(
                      latitude: liveJob.latitude!,
                      longitude: liveJob.longitude!,
                      label: liveJob.location,
                    ),
                  ],

                  // ── Attachments ──
                  const SizedBox(height: 24),
                  Text(
                    'Attachments',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FileUploadWidget(
                    mediaOnly: false,
                    maxFiles: 5,
                    maxFileSizeMB: 10,
                    bucket: 'business',
                    pathPrefix: 'tasks/${liveJob.id}',
                    autoUpload: true,
                    initialUrls: liveJob.files,
                    onRemoveUrl: _deleteStorageFile,
                  ),

                  const SizedBox(height: 24),

                  // ── Status actions ──
                  Text(
                    'Update Status',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: JobStatus.values.map((status) {
                      final isActive = liveJob.status == status;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right:
                                status != JobStatus.values.last ? 8.0 : 0.0,
                          ),
                          child: GestureDetector(
                            onTap: () {
                              ref
                                  .read(jobsProvider.notifier)
                                  .updateStatus(liveJob.id, status);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              height: 44,
                              decoration: BoxDecoration(
                                gradient: isActive
                                    ? LinearGradient(
                                        colors: [
                                          status.color,
                                          status.color.withValues(alpha: 0.8),
                                        ],
                                      )
                                    : null,
                                color: isActive
                                    ? null
                                    : (isDark
                                        ? CkColors.neutral0.withValues(alpha: 0.06)
                                        : CkColors.neutral1000
                                            .withValues(alpha: 0.04)),
                                borderRadius: BorderRadius.circular(12),
                                border: isActive
                                    ? null
                                    : Border.all(
                                        color: isDark
                                            ? CkColors.neutral0
                                                .withValues(alpha: 0.08)
                                            : CkColors.neutral1000
                                                .withValues(alpha: 0.06),
                                      ),
                              ),
                              child: Center(
                                child: Text(
                                  status.label,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: isActive
                                        ? CkColors.neutral0
                                        : mutedColor,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAssignEmployeeModal(
    Job job,
    bool isDark,
    Color textColor,
    Color mutedColor,
  ) {
    final staff = ref.read(officeStaffProvider).value ?? [];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? CkBnk.bnk2 : CkColors.neutral0,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(20),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.15)
                      : CkColors.neutral1000.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(
                  children: [
                    Text(
                      'Assign Employee',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                    const Spacer(),
                    if (job.assignedEmployeeName != null)
                      GestureDetector(
                        onTap: () {
                          ref
                              .read(jobsProvider.notifier)
                              .assignEmployee(job.id, null);
                          Navigator.pop(ctx);
                        },
                        child: Text(
                          'Unassign',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: CkColors.error500,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (staff.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: Text(
                    'No staff found.',
                    style: TextStyle(fontSize: 13, color: CkColors.neutral500),
                  ),
                )
              else
                ...staff.map((emp) {
                  final name = (emp['name'] ?? '').toString();
                  final empId = (emp['id'] as num).toInt();
                  final isSelected = job.assignedEmployeeName == name;
                  return InkWell(
                    onTap: () {
                      Navigator.pop(ctx);
                      _assignStaff(job, empId, name);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? CkColors.primary500
                                      .withValues(alpha: 0.12)
                                  : (isDark
                                      ? CkColors.neutral0.withValues(alpha: 0.06)
                                      : CkColors.neutral1000.withValues(alpha: 0.04)),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Center(
                              child: Text(
                                name.isNotEmpty
                                    ? name.trim().split(' ').map((w) => w[0]).join()
                                    : '?',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: isSelected
                                      ? CkColors.primary500
                                      : mutedColor,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              name,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: textColor,
                              ),
                            ),
                          ),
                          if (isSelected)
                            const Icon(
                              HugeIcons.strokeRoundedCheckmarkCircle01,
                              size: 20,
                              color: CkColors.primary500,
                            ),
                        ],
                      ),
                    ),
                  );
                }),
              SizedBox(
                height: MediaQuery.of(ctx).padding.bottom + 16,
              ),
            ],
          ),
        );
      },
    );
  }

  void _handleDelete(Job job) {
    showAppDialog(
      context: context,
      title: 'Delete Job',
      description: 'This action cannot be undone. Are you sure?',
      okText: 'Delete',
      cancelText: 'Cancel',
      destructive: true,
      icon: HugeIcons.strokeRoundedDelete01,
      okCallback: () async {
        final ok = await ref.read(jobsProvider.notifier).deleteJob(job.id);
        if (!mounted) return;
        if (ok) {
          Navigator.of(context).pop();
          if (context.mounted) {
            showAppDialog(
              context: context,
              title: 'Job Deleted',
              description: '"${job.name}" has been deleted.',
              icon: HugeIcons.strokeRoundedCheckmarkCircle01,
            );
          }
        } else {
          showAppDialog(
            context: context,
            title: 'Error',
            description: 'Could not delete the job. Please try again.',
            icon: HugeIcons.strokeRoundedDelete01,
            destructive: true,
          );
        }
      },
    );
  }
}

// ─── DETAIL ROW ─────────────────────────────────────────────────────────────

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool isDark;
  final Color textColor;
  final Color mutedColor;
  final Color? valueColor;

  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.isDark,
    required this.textColor,
    required this.mutedColor,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.06)
                : CkColors.neutral1000.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: mutedColor),
        ),
        const SizedBox(width: 12),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: mutedColor,
          ),
        ),
        const Spacer(),
        Flexible(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: valueColor ?? textColor,
            ),
            textAlign: TextAlign.end,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
