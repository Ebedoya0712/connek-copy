import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:provider/provider.dart';
import '../providers/tasks_provider.dart';
import '../models/task_model.dart';
import '../widgets/task_card.dart';
import '../widgets/task_detail_sheet.dart';
import '../widgets/create_task_dialog.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

const _kAmber = CkColors.warning500;
const _kBlue  = CkColors.info500;
const _kGreen = CkColors.success500;

class StaffTasksPage extends StatefulWidget {
  final int businessId;
  const StaffTasksPage({super.key, required this.businessId});

  @override
  State<StaffTasksPage> createState() => _StaffTasksPageState();
}

class _StaffTasksPageState extends State<StaffTasksPage> {
  String? _priorityFilter;
  String _search = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<TasksProvider>().fetchTasks(widget.businessId);
    });
  }

  List<Task> _apply(List<Task> tasks) {
    var r = tasks;
    if (_priorityFilter != null) r = r.where((t) => t.priority == _priorityFilter).toList();
    if (_search.isNotEmpty) r = r.where((t) => t.title.toLowerCase().contains(_search.toLowerCase())).toList();
    return r;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: cs.surface,
      body: Column(
        children: [
          // ── Header ──────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 180, 8, 0),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: cs.onSurface),
                  onPressed: () => Navigator.pop(context),
                ),
                const SizedBox(width: 4),
                Text('Tablero', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const Spacer(),
                // Loading dot when fetching — no refresh button (real-time WS)
                Consumer<TasksProvider>(
                  builder: (_, p, __) => p.isLoading
                      ? const Padding(
                          padding: EdgeInsets.only(right: 8),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                IconButton(
                  icon: Icon(Icons.add_rounded, size: 22, color: cs.onSurface),
                  onPressed: () => _showCreateTaskDialog(context),
                  tooltip: 'Nueva tarea',
                ),
              ],
            ),
          ),

          // ── Stats bar ───────────────────────────────────────────────
          Consumer<TasksProvider>(
            builder: (_, p, __) {
              if (p.isLoading || p.tasks.isEmpty) return const SizedBox.shrink();
              final total = p.tasks.length;
              final done = p.completedTasks.length;
              final overdue = p.tasks.where((t) => t.isOverdue).length;
              final pct = total > 0 ? (done / total * 100).round() : 0;
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                child: Row(
                  children: [
                    _StatBadge(label: '$total tareas', icon: Icons.list_alt_rounded),
                    const SizedBox(width: 10),
                    _StatBadge(label: '$pct% hecho', icon: Icons.check_circle_outline_rounded, color: _kGreen),
                    if (overdue > 0) ...[
                      const SizedBox(width: 10),
                      _StatBadge(label: '$overdue vencida${overdue > 1 ? 's' : ''}', icon: Icons.warning_amber_rounded, color: CkColors.error500),
                    ],
                  ],
                ),
              );
            },
          ),

          // ── Search + filters ────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                // Search field
                Expanded(
                  child: SizedBox(
                    height: 34,
                    child: TextField(
                      onChanged: (v) => setState(() => _search = v),
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Buscar tarea...',
                        hintStyle: TextStyle(fontSize: 12, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
                        prefixIcon: Icon(Icons.search_rounded, size: 18, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
                        prefixIconConstraints: const BoxConstraints(minWidth: 36),
                        filled: true,
                        fillColor: isDark ? CkColors.neutral0.withValues(alpha: 0.05) : CkColors.neutral100,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Priority chips
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: SizedBox(
              height: 30,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _FilterChip(label: 'Todas', selected: _priorityFilter == null, onTap: () => setState(() => _priorityFilter = null)),
                  const SizedBox(width: 6),
                  _FilterChip(label: 'Urgente', color: CkColors.error500, selected: _priorityFilter == 'urgent', onTap: () => setState(() => _priorityFilter = _priorityFilter == 'urgent' ? null : 'urgent')),
                  const SizedBox(width: 6),
                  _FilterChip(label: 'Alta', color: _kAmber, selected: _priorityFilter == 'high', onTap: () => setState(() => _priorityFilter = _priorityFilter == 'high' ? null : 'high')),
                  const SizedBox(width: 6),
                  _FilterChip(label: 'Media', color: _kBlue, selected: _priorityFilter == 'medium', onTap: () => setState(() => _priorityFilter = _priorityFilter == 'medium' ? null : 'medium')),
                  const SizedBox(width: 6),
                  _FilterChip(label: 'Baja', color: CkColors.neutral400, selected: _priorityFilter == 'low', onTap: () => setState(() => _priorityFilter = _priorityFilter == 'low' ? null : 'low')),
                ],
              ),
            ),
          ),

          // ── Board ───────────────────────────────────────────────────
          Expanded(
            child: Consumer<TasksProvider>(
              builder: (context, provider, child) {
                if (provider.isLoading) return _buildSkeleton(theme);

                if (provider.error != null) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.cloud_off_rounded, size: 28, color: cs.error),
                        const SizedBox(height: 8),
                        Text('Error al cargar', style: theme.textTheme.bodySmall?.copyWith(color: cs.error)),
                      ],
                    ),
                  );
                }

                final pending    = _apply(provider.pendingTasks);
                final inProgress = _apply(provider.inProgressTasks);
                final completed  = _apply(provider.completedTasks);

                if (pending.isEmpty && inProgress.isEmpty && completed.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(HugeIcons.strokeRoundedTask01, size: 40, color: cs.onSurfaceVariant.withValues(alpha: 0.25)),
                        const SizedBox(height: 10),
                        Text(
                          _search.isNotEmpty ? 'Sin resultados para "$_search"' :
                          _priorityFilter != null ? 'Sin tareas con esta prioridad' : 'Sin tareas',
                          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        if (_search.isEmpty && _priorityFilter == null) ...[
                          const SizedBox(height: 4),
                          Text('Crea una tarea para empezar', style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                          const SizedBox(height: 14),
                          FilledButton.tonalIcon(
                            onPressed: () => _showCreateTaskDialog(context),
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('Nueva Tarea'),
                          ),
                        ],
                      ],
                    ),
                  );
                }

                return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _KanbanColumn(
                            title: 'POR HACER', tasks: pending, color: _kAmber, status: 'pending',
                            businessId: widget.businessId,
                            onDrop: _moveTaskToStatus, canDrop: _canDropTask,
                            onAdd: () => _showCreateTaskDialog(context),
                            nextStatus: 'in_progress', onSwipeAdvance: _moveTaskToStatus,
                          ),
                          const SizedBox(width: 10),
                          _KanbanColumn(
                            title: 'EN CURSO', tasks: inProgress, color: _kBlue, status: 'in_progress',
                            businessId: widget.businessId,
                            onDrop: _moveTaskToStatus, canDrop: _canDropTask,
                            nextStatus: 'completed', onSwipeAdvance: _moveTaskToStatus,
                          ),
                          const SizedBox(width: 10),
                          _KanbanColumn(
                            title: 'HECHO', tasks: completed, color: _kGreen, status: 'completed',
                            businessId: widget.businessId,
                            onDrop: _moveTaskToStatus, canDrop: _canDropTask,
                          ),
                        ],
                      ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  bool _canDropTask(Task task, String targetStatus) {
    if (task.status == targetStatus) return false;
    if (task.isCancelled) return false;
    if (targetStatus == 'in_progress' && task.assignments.isEmpty) return false;
    return true;
  }

  Future<void> _moveTaskToStatus(Task task, String targetStatus) async {
    if (!_canDropTask(task, targetStatus)) {
      if (targetStatus == 'in_progress' && task.assignments.isEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Asigna un empleado antes de mover a En Curso.')),
        );
      }
      return;
    }
    final ok = await context.read<TasksProvider>().updateTaskStatus(task.id, targetStatus);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(children: [
            const Icon(Icons.check_circle_rounded, color: CkColors.neutral0, size: 16),
            const SizedBox(width: 8),
            Text('Movida a ${_statusName(targetStatus)}'),
          ]),
          duration: const Duration(seconds: 1),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        ),
      );
    } else {
      final err = context.read<TasksProvider>().error ?? 'No se pudo mover';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  String _statusName(String s) => switch (s) {
    'pending' => 'Por Hacer',
    'in_progress' => 'En Curso',
    'completed' => 'Hecho',
    _ => s,
  };

  Widget _buildSkeleton(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final c = isDark ? CkColors.neutral0.withValues(alpha: 0.05) : CkColors.neutral100;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: Row(
        children: List.generate(3, (col) => Expanded(
          child: Padding(
            padding: EdgeInsets.only(left: col > 0 ? 8 : 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(height: 3, margin: const EdgeInsets.only(bottom: 10), decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
                ...List.generate(col == 0 ? 4 : 2, (_) => Container(
                  height: 60, margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(8)),
                )),
              ],
            ),
          ),
        )),
      ),
    );
  }

  void _showCreateTaskDialog(BuildContext context) {
    final tasksProvider = context.read<TasksProvider>();
    showDialog(
      context: context,
      useRootNavigator: false,
      builder: (context) => ChangeNotifierProvider.value(
        value: tasksProvider,
        child: CreateTaskDialog(businessId: widget.businessId),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Stats badge
// ═════════════════════════════════════════════════════════════════════════════
class _StatBadge extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color? color;
  const _StatBadge({required this.label, required this.icon, this.color});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = color ?? cs.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: c),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: c)),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Kanban Column with swipe-to-advance
// ═════════════════════════════════════════════════════════════════════════════
class _KanbanColumn extends StatelessWidget {
  final String title;
  final List<Task> tasks;
  final Color color;
  final String status;
  final int businessId;
  final Future<void> Function(Task, String) onDrop;
  final bool Function(Task, String) canDrop;
  final VoidCallback? onAdd;
  final String? nextStatus;
  final Future<void> Function(Task, String)? onSwipeAdvance;

  const _KanbanColumn({
    required this.title, required this.tasks, required this.color,
    required this.status, required this.businessId,
    required this.onDrop, required this.canDrop,
    this.onAdd, this.nextStatus, this.onSwipeAdvance,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    // Estimated hours
    final hours = tasks.fold<double>(0, (sum, t) => sum + (t.estimatedHours ?? 0));

    return DragTarget<Task>(
      onWillAcceptWithDetails: (d) => canDrop(d.data, status),
      onAcceptWithDetails: (d) => onDrop(d.data, status),
      builder: (context, candidates, rejected) {
        final hovering = candidates.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 280,
          decoration: BoxDecoration(
            color: hovering
                ? color.withValues(alpha: 0.08)
                : isDark ? CkColors.neutral0.withValues(alpha: 0.02) : CkColors.neutral50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: hovering ? color.withValues(alpha: 0.4) : (isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral200),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Color bar
              Container(
                height: 3,
                decoration: BoxDecoration(color: color, borderRadius: const BorderRadius.vertical(top: Radius.circular(10))),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 4),
                child: Row(
                  children: [
                    Text(title, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: cs.onSurfaceVariant.withValues(alpha: 0.6))),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: cs.onSurfaceVariant.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(4)),
                      child: Text('${tasks.length}', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant.withValues(alpha: 0.5))),
                    ),
                    if (hours > 0) ...[
                      const SizedBox(width: 6),
                      Icon(Icons.timer_outlined, size: 10, color: cs.onSurfaceVariant.withValues(alpha: 0.35)),
                      const SizedBox(width: 2),
                      Text('${hours.toStringAsFixed(hours == hours.roundToDouble() ? 0 : 1)}h', style: TextStyle(fontSize: 9, color: cs.onSurfaceVariant.withValues(alpha: 0.35))),
                    ],
                    const Spacer(),
                    if (onAdd != null)
                      InkWell(
                        onTap: onAdd,
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(Icons.add_rounded, size: 18, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
                        ),
                      ),
                  ],
                ),
              ),
              // Task list
              Expanded(
                child: tasks.isEmpty
                    ? Center(
                        child: hovering
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.move_down_rounded, size: 20, color: color.withValues(alpha: 0.5)),
                                  const SizedBox(height: 4),
                                  Text('Suelta aqui', style: TextStyle(fontSize: 11, color: color.withValues(alpha: 0.5))),
                                ],
                              )
                            : onAdd != null
                                ? InkWell(
                                    onTap: onAdd,
                                    borderRadius: BorderRadius.circular(8),
                                    child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.add_circle_outline_rounded, size: 24, color: cs.onSurfaceVariant.withValues(alpha: 0.2)),
                                          const SizedBox(height: 4),
                                          Text('Crear tarea', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant.withValues(alpha: 0.3))),
                                        ],
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
                        itemCount: tasks.length,
                        itemBuilder: (context, i) {
                          final task = tasks[i];
                          Widget card = TaskCard(
                            task: task,
                            onTap: () => TaskDetailSheet.show(
                              context,
                              task: task,
                              businessId: businessId,
                              provider: context.read<TasksProvider>(),
                            ),
                          );

                          // Swipe right to advance to next column
                          if (nextStatus != null && onSwipeAdvance != null && canDrop(task, nextStatus!)) {
                            card = Dismissible(
                              key: ValueKey('task-${task.id}'),
                              direction: DismissDirection.startToEnd,
                              confirmDismiss: (_) async {
                                await onSwipeAdvance!(task, nextStatus!);
                                return false; // Don't remove from list (provider rebuilds)
                              },
                              background: Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                decoration: BoxDecoration(
                                  color: _kGreen.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                alignment: Alignment.centerLeft,
                                padding: const EdgeInsets.only(left: 16),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.arrow_forward_rounded, size: 16, color: _kGreen),
                                    const SizedBox(width: 4),
                                    Text(
                                      nextStatus == 'in_progress' ? 'Iniciar' : 'Completar',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _kGreen),
                                    ),
                                  ],
                                ),
                              ),
                              child: card,
                            );
                          }

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: LongPressDraggable<Task>(
                              data: task,
                              feedback: Material(
                                color: Colors.transparent,
                                child: SizedBox(width: 260, child: Opacity(opacity: 0.92, child: TaskCard(task: task, compact: true))),
                              ),
                              childWhenDragging: Opacity(opacity: 0.3, child: card),
                              child: card,
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Filter Chip
// ═════════════════════════════════════════════════════════════════════════════
class _FilterChip extends StatelessWidget {
  final String label;
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({required this.label, this.color, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = color ?? (isDark ? CkColors.white70 : CkColors.neutral700);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? c.withValues(alpha: 0.15) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? c.withValues(alpha: 0.4) : (isDark ? CkColors.neutral0.withValues(alpha: 0.1) : CkColors.neutral200)),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 11, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? c : (isDark ? CkColors.white54 : CkColors.neutral500)),
        ),
      ),
    );
  }
}
