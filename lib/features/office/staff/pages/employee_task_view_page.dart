import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/page_top_clearance.dart';

import '../providers/tasks_provider.dart';
import '../models/task_model.dart';
import '../widgets/task_card.dart';
import '../widgets/employee_task_detail_sheet.dart';
import '../widgets/create_task_dialog.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

bool _isValidUrl(String? url) =>
    url != null &&
    url.isNotEmpty &&
    (url.startsWith('http://') || url.startsWith('https://'));

// ─────────────────────────────────────────────────────────────────────────────
// Entry — wraps TasksProvider so the page is self-contained.
// ─────────────────────────────────────────────────────────────────────────────
class EmployeeTaskViewPage extends StatelessWidget {
  final int employeeId;
  final int? businessId;
  final String employeeName;
  final String? employeeImageUrl;
  /// When true, hides the top header card (avatar + name) — useful when the
  /// host widget already shows its own header.
  final bool hideHeader;

  const EmployeeTaskViewPage({
    super.key,
    required this.employeeId,
    this.businessId,
    required this.employeeName,
    this.employeeImageUrl,
    this.hideHeader = false,
  });

  @override
  Widget build(BuildContext context) {
    if (hideHeader) {
      // Reuse the ancestor provider — don't wrap again.
      return _EmployeeTaskView(
        employeeId: employeeId,
        businessId: businessId,
        employeeName: employeeName,
        employeeImageUrl: employeeImageUrl,
        hideHeader: true,
      );
    }

    return ChangeNotifierProvider(
      create: (_) => TasksProvider(),
      child: _EmployeeTaskView(
        employeeId: employeeId,
        businessId: businessId,
        employeeName: employeeName,
        employeeImageUrl: employeeImageUrl,
        hideHeader: false,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Main view
// ─────────────────────────────────────────────────────────────────────────────
class _EmployeeTaskView extends StatefulWidget {
  final int employeeId;
  final int? businessId;
  final String employeeName;
  final String? employeeImageUrl;
  final bool hideHeader;

  const _EmployeeTaskView({
    required this.employeeId,
    this.businessId,
    required this.employeeName,
    this.employeeImageUrl,
    this.hideHeader = false,
  });

  @override
  State<_EmployeeTaskView> createState() => _EmployeeTaskViewState();
}

class _EmployeeTaskViewState extends State<_EmployeeTaskView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  static const _tabs = ['Pendiente', 'En Curso', 'Completado'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this, initialIndex: 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context
            .read<TasksProvider>()
            .fetchEmployeeTasks(widget.employeeId);
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _showCreateTask(BuildContext context) {
    final bid = widget.businessId;
    if (bid == null) return;
    final provider = context.read<TasksProvider>();
    showDialog(
      context: context,
      builder: (_) => ChangeNotifierProvider.value(
        value: provider,
        child: CreateTaskDialog(
          businessId: bid,
          preAssignedEmployeeId: widget.employeeId,
          onCreated: () => provider.fetchEmployeeTasks(widget.employeeId),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      floatingActionButton: widget.businessId != null
          ? FloatingActionButton(
              onPressed: () => _showCreateTask(context),
              tooltip: 'Nueva tarea',
              child: const Icon(Icons.add_rounded),
            )
          : null,
      body: SafeArea(
        child: Column(
          children: [
            if (!widget.hideHeader) ...[
              const PageTopSpacer(),

            // ── Header ─────────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: AppCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    // Avatar
                    CircleAvatar(
                      radius: 24,
                      backgroundImage: _isValidUrl(widget.employeeImageUrl)
                          ? NetworkImage(widget.employeeImageUrl!)
                          : null,
                      backgroundColor: theme.colorScheme.primaryContainer,
                      child: !_isValidUrl(widget.employeeImageUrl)
                          ? Text(
                              widget.employeeName.isNotEmpty
                                  ? widget.employeeName[0].toUpperCase()
                                  : '?',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.onPrimaryContainer,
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
                            widget.employeeName,
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Consumer<TasksProvider>(
                            builder: (ctx2, p, child) {
                              final active = p.pendingTasks.length +
                                  p.inProgressTasks.length;
                              return Text(
                                '$active tarea${active == 1 ? '' : 's'} activa${active == 1 ? '' : 's'}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    // Real-time vía max-v-sockets — sin botón refresh
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],

          // ── Tab bar ──────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(50),
              ),
              child: TabBar(
                controller: _tabController,
                indicator: BoxDecoration(
                  color: theme.colorScheme.primary,
                  borderRadius: BorderRadius.circular(50),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelColor: theme.colorScheme.onPrimary,
                unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
                labelStyle: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700),
                unselectedLabelStyle:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                tabs: _tabs.map((t) => Tab(text: t)).toList(),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // ── Task lists ───────────────────────────────────────────────────
          Expanded(
            child: Consumer<TasksProvider>(
              builder: (ctx3, provider, child) {
                if (provider.isLoading) {
                  return const Center(child: CircularProgressIndicator());
                }
                return TabBarView(
                  controller: _tabController,
                  children: [
                    _TaskList(
                      tasks: provider.pendingTasks,
                      employeeId: widget.employeeId,
                      emptyLabel: 'Sin tareas pendientes 🎉',
                    ),
                    _TaskList(
                      tasks: provider.inProgressTasks,
                      employeeId: widget.employeeId,
                      emptyLabel: 'Sin tareas en curso',
                    ),
                    _TaskList(
                      tasks: provider.completedTasks,
                      employeeId: widget.employeeId,
                      emptyLabel: 'Aún no has completado tareas',
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Task list for a single column
// ─────────────────────────────────────────────────────────────────────────────
class _TaskList extends StatelessWidget {
  final List<Task> tasks;
  final int employeeId;
  final String emptyLabel;

  const _TaskList({
    required this.tasks,
    required this.employeeId,
    required this.emptyLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (tasks.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('✅', style: TextStyle(fontSize: 40)),
            const SizedBox(height: 12),
            Text(
              emptyLabel,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
      itemCount: tasks.length,
      separatorBuilder: (context, index) => const SizedBox(height: 10),
      itemBuilder: (ctx, i) => TaskCard(
        task: tasks[i],
        showStatusBadge: true,
        onTap: () => EmployeeTaskDetailSheet.show(ctx, tasks[i], employeeId),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Single task card with status update + photo upload
// ─────────────────────────────────────────────────────────────────────────────
class _EmployeeTaskCard extends StatefulWidget {
  final Task task;
  final int employeeId;

  const _EmployeeTaskCard({required this.task, required this.employeeId});

  @override
  State<_EmployeeTaskCard> createState() => _EmployeeTaskCardState();
}

class _EmployeeTaskCardState extends State<_EmployeeTaskCard> {
  bool _updatingStatus = false;
  bool _uploadingPhoto = false;
  List<String> _completionPhotos = [];

  @override
  void initState() {
    super.initState();
    _loadPhotos();
  }

  Future<void> _loadPhotos() async {
    try {
      final res = await Supabase.instance.client
          .from('task_completion_photos')
          .select('photo_url')
          .eq('task_id', widget.task.id)
          .eq('employee_id', widget.employeeId);
      if (mounted) {
        setState(() {
          _completionPhotos = (res as List)
              .map((p) => (p['photo_url'] ?? '').toString())
              .where((u) => u.isNotEmpty)
              .toList();
        });
      }
    } catch (_) {
      // table may not exist yet — ok
    }
  }

  Future<void> _updateStatus(String newStatus) async {
    setState(() => _updatingStatus = true);
    await context.read<TasksProvider>().updateTaskStatus(
          widget.task.id,
          newStatus,
        );
    if (mounted) setState(() => _updatingStatus = false);
  }

  Future<void> _uploadPhoto() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _uploadingPhoto = true);
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 75,
      );
      if (picked == null) {
        if (mounted) setState(() => _uploadingPhoto = false);
        return;
      }
      final bytes = await picked.readAsBytes();
      final ext = picked.name.split('.').last.toLowerCase();
      final path =
          'task_${widget.task.id}/emp_${widget.employeeId}_${DateTime.now().millisecondsSinceEpoch}.$ext';

      final db = Supabase.instance.client;
      await db.storage.from('task_photos').uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: 'image/$ext', upsert: true),
      );
      final url = db.storage.from('task_photos').getPublicUrl(path);

      try {
        await db.from('task_completion_photos').insert({
          'task_id': widget.task.id,
          'employee_id': widget.employeeId,
          'photo_url': url,
        });
      } catch (_) {}

      if (mounted) {
        setState(() {
          _completionPhotos.add(url);
          _uploadingPhoto = false;
        });
      }
      messenger?.showSnackBar(
        const SnackBar(content: Text('Foto guardada'), duration: Duration(seconds: 2)),
      );
    } catch (e) {
      if (mounted) setState(() => _uploadingPhoto = false);
      messenger?.showSnackBar(
        SnackBar(
          content: Text('Error al subir foto: $e'),
          backgroundColor: CkColors.error700,
          duration: const Duration(seconds: 6),
        ),
      );
    }
  }

  Color _priorityColor() {
    switch (widget.task.priority) {
      case 'urgent':
        return CkColors.error500;
      case 'high':
        return CkColors.warning500;
      case 'medium':
        return CkColors.success500;
      default:
        return CkColors.neutral500;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final task = widget.task;
    final color = _priorityColor();
    final isDone = task.isCompleted;

    return GestureDetector(
      onTap: () => EmployeeTaskDetailSheet.show(context, task, widget.employeeId),
      child: AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Top row ──────────────────────────────────────────────────────
          Row(
            children: [
              // Priority dot
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(right: 8, top: 1),
                decoration:
                    BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              Expanded(
                child: Text(
                  task.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    decoration: isDone
                        ? TextDecoration.lineThrough
                        : TextDecoration.none,
                    color: isDone
                        ? theme.colorScheme.onSurfaceVariant
                        : null,
                  ),
                ),
              ),
            ],
          ),

          if (task.description != null && task.description!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              task.description!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],

          const SizedBox(height: 12),

          // ── Status action buttons ─────────────────────────────────────────
          if (!isDone)
            Row(
              children: [
                if (task.status == 'pending')
                  Expanded(
                    child: _StatusButton(
                      label: '▶ Iniciar',
                      color: CkColors.info500,
                      loading: _updatingStatus,
                      onTap: () => _updateStatus('in_progress'),
                    ),
                  ),
                if (task.status == 'in_progress') ...[
                  Expanded(
                    child: _StatusButton(
                      label: '⏸ Pausar',
                      color: CkColors.warning500,
                      loading: _updatingStatus,
                      onTap: () => _updateStatus('pending'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatusButton(
                      label: '✅ Completar',
                      color: CkColors.success500,
                      loading: _updatingStatus,
                      onTap: () => _updateStatus('completed'),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                // Camera button
                GestureDetector(
                  onTap: _uploadingPhoto ? null : _uploadPhoto,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: theme.colorScheme.outlineVariant),
                    ),
                    child: _uploadingPhoto
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child:
                                CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(HugeIcons.strokeRoundedCamera01,
                            size: 18),
                  ),
                ),
              ],
            ),

          if (isDone) ...[
            Row(
              children: [
                const Icon(HugeIcons.strokeRoundedCheckmarkCircle01,
                    size: 16, color: CkColors.success500),
                const SizedBox(width: 6),
                Text(
                  'Completada',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: CkColors.success500,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: _uploadingPhoto ? null : _uploadPhoto,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _uploadingPhoto
                            ? const SizedBox(
                                width: 12,
                                height: 12,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2))
                            : const Icon(HugeIcons.strokeRoundedCamera01,
                                size: 13),
                        const SizedBox(width: 4),
                        const Text('Foto', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],

          // ── Completion photos ─────────────────────────────────────────────
          if (_completionPhotos.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 64,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _completionPhotos.length,
                separatorBuilder: (context, index) => const SizedBox(width: 6),
                itemBuilder: (ctx, i) => GestureDetector(
                  onTap: () => _showPhoto(ctx, _completionPhotos[i]),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      _completionPhotos[i],
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stack) => Container(
                        width: 64,
                        height: 64,
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: const Icon(HugeIcons.strokeRoundedImageNotFound01,
                            size: 24),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
    );
  }

  void _showPhoto(BuildContext ctx, String url) {
    showDialog(
      context: ctx,
      builder: (_) => Dialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.network(url, fit: BoxFit.contain),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Status action button
// ─────────────────────────────────────────────────────────────────────────────
class _StatusButton extends StatelessWidget {
  final String label;
  final Color color;
  final bool loading;
  final VoidCallback onTap;

  const _StatusButton({
    required this.label,
    required this.color,
    required this.loading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Center(
          child: loading
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: color),
                )
              : Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
        ),
      ),
    );
  }
}
