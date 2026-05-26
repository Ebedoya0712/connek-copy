import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/ui/componentes/widgets/app_bottom_sheet.dart';
import '../../../core/ui/componentes/widgets/app_dialog.dart';
import '../services/office_staff_service.dart';
import 'ai/greg.dart';
import 'ai/luci.dart';
import '../../../../core/theme/locale_provider.dart';
import '../../../core/ui/componentes/widgets/empty_space.dart';
import '../../../core/ui/componentes/widgets/texts.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import '../providers/greg_provider.dart';
import '../providers/luci_provider.dart';
import '../../../core/ui/componentes/widgets/action_button.dart';
import '../providers/office_staff_provider.dart';
import 'add_staff_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class OfficeMyBotsWidget extends ConsumerWidget {
  const OfficeMyBotsWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};
    final gregState = ref.watch(gregProvider);
    final luciState = ref.watch(luciProvider);
    final staffAsync = ref.watch(officeStaffProvider);

    final luciBusinessId = luciState is LuciLoaded
        ? luciState.agent.businessId
        : luciState is LuciNotConfigured
            ? luciState.businessId
            : null;

    return Material(
      color: isDark ? CkBnk.bnk1 : CkColors.neutral50,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                const EmptySpace(),

                // ── Page header ───────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            HeaderText(t['office_my_employees_title'] ?? 'Staff'),
                            const SizedBox(height: 3),
                            Text(
                              t['office_my_employees_subtitle'] ?? 'Your AI bots and human staff.',
                              style: TextStyle(
                                fontSize: 12,
                                color: CkColors.neutral500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      ActionButton(
                        icon: HugeIcons.strokeRoundedAdd01,
                        label: 'Add',
                        onTap: () => showAppBottomSheet(
                          context: context,
                          child: const AddStaffSheet(),
                        ),
                      ),
                    ],
                  ),
                ),

                // ── AI Agents section ─────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: _SectionHeader(
                    title: t['office_section_ai_bots'] ?? 'AI Agents',
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 185,
                  child: gregState is GregLoading
                      ? const Center(child: CircularProgressIndicator())
                      : ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          children: [
                            const GregAgentCard(),
                            const SizedBox(width: 12),
                            const LuciAgentCard(),
                          ],
                        ),
                ),

                const SizedBox(height: 28),

                // ── Staff section ─────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: _SectionHeader(
                    title: t['office_section_staff'] ?? 'Staff',
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 140,
                  child: staffAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, _) => _LoadErrorCard(
                      message: 'No se pudo cargar el equipo',
                      onRetry: () => ref.invalidate(officeStaffProvider),
                    ),
                    data: (employees) => employees.isEmpty
                        ? const _EmptySection(label: 'No staff added yet')
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            itemCount: employees.length,
                            separatorBuilder: (_, i) =>
                                const SizedBox(width: 12),
                            itemBuilder: (context, i) => GestureDetector(
                              onTap: () => showAppBottomSheet(
                                context: context,
                                heightFactor: 0.55,
                                child: _StaffDetailSheet(employee: employees[i]),
                              ),
                              child: _EmployeeCard(employee: employees[i]),
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 100),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SectionHeader
// ─────────────────────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: CkColors.neutral500,
        letterSpacing: 0.4,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _EmptySection
// ─────────────────────────────────────────────────────────────────────────────

class _EmptySection extends StatelessWidget {
  final String label;
  const _EmptySection({required this.label});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            HugeIcons.strokeRoundedAddCircle,
            size: 40,
            color: Theme.of(context).dividerColor,
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _EmployeeCard — compact horizontal scroll card
// ─────────────────────────────────────────────────────────────────────────────

class _EmployeeCard extends StatelessWidget {
  final Map<String, dynamic> employee;

  const _EmployeeCard({required this.employee});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = (employee['name'] ?? 'Unknown').toString();
    final shortName = name.trim().isEmpty ? 'Sin nombre' : name.trim().split(' ').first;
    final initial = shortName[0].toUpperCase();

    return SizedBox(
      width: 86,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: theme.colorScheme.outline.withValues(alpha: 0.3),
            ),
            child: CircleAvatar(
              radius: 34,
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Text(
                initial,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            shortName,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _LoadErrorCard extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _LoadErrorCard({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: AppCard(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(HugeIcons.strokeRoundedAlert01, color: theme.colorScheme.error),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              TextButton(onPressed: onRetry, child: const Text('Reintentar')),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _StaffDetailSheet — shown when tapping an employee card
// ─────────────────────────────────────────────────────────────────────────────

class _StaffDetailSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic> employee;
  const _StaffDetailSheet({required this.employee});

  @override
  ConsumerState<_StaffDetailSheet> createState() => _StaffDetailSheetState();
}

class _StaffDetailSheetState extends ConsumerState<_StaffDetailSheet> {
  List<Map<String, dynamic>> _tasks = [];
  bool _loadingTasks = true;

  @override
  void initState() {
    super.initState();
    _loadAssignedWork();
  }

  Future<void> _loadAssignedWork() async {
    final employeeId = (widget.employee['id'] as num?)?.toInt();
    if (employeeId == null) {
      if (mounted) setState(() => _loadingTasks = false);
      return;
    }
    try {
      final assignments = await Supabase.instance.client
          .from('task_assignments')
          .select('tasks(id, title, status, priority)')
          .eq('employee_id', employeeId);

      final tasks = <Map<String, dynamic>>[];
      for (final a in assignments) {
        final t = a['tasks'];
        if (t is Map) tasks.add(Map<String, dynamic>.from(t));
      }
      if (mounted) setState(() { _tasks = tasks; _loadingTasks = false; });
    } catch (_) {
      if (mounted) setState(() => _loadingTasks = false);
    }
  }

  void _handleFire(String name) {
    final staffId = (widget.employee['id'] as num?)?.toInt();
    if (staffId == null) return;
    showAppDialog(
      context: context,
      title: 'Remove Staff',
      description: 'Remove $name from your team? This cannot be undone.',
      okText: 'Remove',
      cancelText: 'Cancel',
      destructive: true,
      icon: HugeIcons.strokeRoundedUserMinus01,
      okCallback: () => _doFireStaff(staffId, name),
    );
  }

  Future<void> _doFireStaff(int staffId, String name) async {
    final res = await ref.read(officeStaffServiceProvider).deleteStaff(staffId);
    if (!mounted) return;
    if (res['success'] == true) {
      ref.invalidate(officeStaffProvider);
      Navigator.of(context).pop();
    } else {
      showAppDialog(
        context: context,
        title: 'Error',
        description: res['error']?.toString() ?? 'Could not remove staff.',
        icon: HugeIcons.strokeRoundedAlert01,
        destructive: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final name = (widget.employee['name'] ?? 'Unknown').toString();

    final acceptedOnRaw = widget.employee['staff_accepted_on']?.toString();
    final inviteSentOnRaw = widget.employee['invite_sent_on']?.toString();
    final acceptedOn = acceptedOnRaw != null ? DateTime.tryParse(acceptedOnRaw) : null;
    final inviteSentOn = inviteSentOnRaw != null ? DateTime.tryParse(inviteSentOnRaw) : null;

    return Material(
      color: bg,
      child: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            // ── Handle ────────────────────────────────────────────────
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: CkColors.neutral500.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // ── Avatar + name ─────────────────────────────────────────
            Center(
              child: CircleAvatar(
                radius: 38,
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: Text(
                name,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 4),

            // ── Invite / joined status ────────────────────────────────
            if (acceptedOn != null) ...[
              Center(
                child: Text(
                  'Joined ${DateFormat.yMMMd().format(acceptedOn)}',
                  style: TextStyle(fontSize: 13, color: CkColors.neutral500),
                ),
              ),
            ] else if (inviteSentOn != null) ...[
              Center(
                child: Text(
                  'Invite sent ${DateFormat.yMMMd().format(inviteSentOn)}',
                  style: TextStyle(fontSize: 13, color: CkColors.neutral500),
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: OutlinedButton.icon(
                  onPressed: () => showAppDialog(
                    context: context,
                    title: 'Coming Soon',
                    description: 'Resending invites will be available soon.',
                    icon: HugeIcons.strokeRoundedMail01,
                  ),
                  icon: const Icon(HugeIcons.strokeRoundedMail01, size: 16),
                  label: const Text('Resend Invite'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: CkColors.neutral600,
                    side: BorderSide(color: CkColors.neutral500.withValues(alpha: 0.4)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 28),

            // ── Assigned work ─────────────────────────────────────────
            Text(
              'Assigned work',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            if (_loadingTasks)
              const Center(child: Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(strokeWidth: 2),
              ))
            else if (_tasks.isEmpty)
              Text(
                'No tasks assigned.',
                style: TextStyle(fontSize: 13, color: CkColors.neutral500),
              )
            else
              ..._tasks.map((t) => _TaskRow(task: t)),

            const SizedBox(height: 28),

            // ── Fire button ───────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                onPressed: () => _handleFire(name),
                icon: const Icon(
                  HugeIcons.strokeRoundedUserMinus01,
                  size: 18,
                  color: CkColors.error500,
                ),
                label: const Text('Remove Staff'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: CkColors.error500,
                  side: const BorderSide(color: CkColors.error500),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  final Map<String, dynamic> task;
  const _TaskRow({required this.task});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final title = (task['title'] ?? 'Untitled').toString();
    final status = (task['status'] ?? 'pending').toString().toLowerCase();
    final priority = (task['priority'] ?? '').toString().toLowerCase();

    final statusColor = switch (status) {
      'completed' || 'done' => CkColors.success500,
      'in_progress' || 'in progress' => CkColors.info500,
      _ => CkColors.warning500,
    };

    final statusLabel = switch (status) {
      'completed' || 'done' => 'Completada',
      'in_progress' || 'in progress' => 'En progreso',
      _ => 'Pendiente',
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.05)
            : CkColors.neutral1000.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.08)
              : CkColors.neutral1000.withValues(alpha: 0.06),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: statusColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (priority.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    priority,
                    style: TextStyle(
                      fontSize: 11,
                      color: CkColors.neutral500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Text(
            statusLabel,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: statusColor,
            ),
          ),
        ],
      ),
    );
  }
}
