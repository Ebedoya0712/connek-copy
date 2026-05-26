import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:provider/provider.dart';
import '../models/project_model.dart';
import '../providers/projects_provider.dart';
import '../widgets/project_task_detail_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ProjectDetailPage extends StatefulWidget {
  final ProjectModel project;
  final int businessId;
  final int? employeeId;

  const ProjectDetailPage({
    super.key,
    required this.project,
    required this.businessId,
    this.employeeId,
  });

  @override
  State<ProjectDetailPage> createState() => _ProjectDetailPageState();
}

class _ProjectDetailPageState extends State<ProjectDetailPage> {
  List<ProjectColumnModel> _columns = [];
  Map<String, List<Map<String, dynamic>>> _tasksByColumn = {};
  bool _loading = true;
  String? _loadError;
  late ProjectModel _project;

  @override
  void initState() {
    super.initState();
    _project = widget.project;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });

    final provider = context.read<ProjectsProvider>();

    try {
      final cols = await provider.loadColumns(_project.id);
      final tasks = await provider.loadProjectTasks(_project.id);

      // If no columns exist, try creating defaults in backend.
      if (cols.isEmpty) {
        for (int i = 0; i < _defaultColumns.length; i++) {
          final col = await provider.createColumn(_project.id, {
            'name': _defaultColumns[i]['name'],
            'color': _defaultColumns[i]['color'],
            'order_index': i,
          });
          if (col != null) cols.add(col);
        }
      }

      // If backend column creation fails, keep the board usable with local defaults.
      final effectiveColumns = cols.isNotEmpty
          ? cols
          : List<ProjectColumnModel>.generate(
              _defaultColumns.length,
              (i) => ProjectColumnModel(
                id: -(i + 1),
                projectId: _project.id,
                name: _defaultColumns[i]['name']!,
                color: _defaultColumns[i]['color']!,
                orderIndex: i,
              ),
            );

      // Group tasks by status/name with alias mapping to avoid dumping everything in one lane.
      final byCol = <String, List<Map<String, dynamic>>>{
        for (final col in effectiveColumns) col.name: [],
      };

      String resolveColumnName(String rawStatus) {
        final status = rawStatus.toLowerCase().trim();
        final direct = effectiveColumns.where((c) => c.name.toLowerCase() == status);
        if (direct.isNotEmpty) return direct.first.name;

        if (status == 'todo' || status == 'pending' || status == 'por hacer') {
          final hit = effectiveColumns.where((c) =>
              c.name.toLowerCase() == 'por hacer' || c.name.toLowerCase() == 'pending');
          if (hit.isNotEmpty) return hit.first.name;
        }
        if (status == 'in_progress' || status == 'en progreso' || status == 'doing') {
          final hit = effectiveColumns.where((c) =>
              c.name.toLowerCase() == 'en progreso' || c.name.toLowerCase() == 'in progress');
          if (hit.isNotEmpty) return hit.first.name;
        }
        if (status == 'done' || status == 'completed' || status == 'completado') {
          final hit = effectiveColumns.where((c) =>
              c.name.toLowerCase() == 'completado' || c.name.toLowerCase() == 'done');
          if (hit.isNotEmpty) return hit.first.name;
        }

        return effectiveColumns.first.name;
      }

      for (final task in tasks) {
        final status = (task['status'] ?? 'todo').toString();
        final colName = resolveColumnName(status);
        byCol.putIfAbsent(colName, () => []);
        byCol[colName]!.add(task);
      }

      if (!mounted) return;
      setState(() {
        _columns = effectiveColumns;
        _tasksByColumn = byCol;
        _loading = false;
        _loadError = provider.error;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _columns = [];
        _tasksByColumn = {};
        _loading = false;
        _loadError = 'Error cargando proyecto: $e';
      });
    }
  }

  static const _defaultColumns = [
    {'name': 'Por hacer', 'color': '#6B7280'},
    {'name': 'En progreso', 'color': '#6B4EFF'},
    {'name': 'Completado', 'color': '#22C55E'},
  ];

  Color _parseColor(String hex) {
    try {
      final h = hex.replaceAll('#', '');
      return Color(int.parse('FF$h', radix: 16));
    } catch (_) {
      return CkColors.neutral500;
    }
  }

  void _openTask(Map<String, dynamic> task) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (ctx) => ProjectTaskDetailSheet(
        task: task,
        businessId: widget.businessId,
        onUpdated: _load,
      ),
    );
  }

  void _showAddTaskDialog(String columnName) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Nueva tarea en "$columnName"'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Título de la tarea'),
          onSubmitted: (v) {
            Navigator.pop(ctx);
            _createTask(v.trim(), columnName);
          },
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _createTask(ctrl.text.trim(), columnName);
            },
            child: const Text('Crear'),
          ),
        ],
      ),
    );
  }

  Future<void> _createTask(String title, String columnName) async {
    if (title.isEmpty) return;
    final provider = context.read<ProjectsProvider>();
    await provider.createProjectTask(_project.id, {
      'business_id': widget.businessId,
      'title': title,
      'column_status': columnName,
      if (widget.employeeId != null) 'created_by': widget.employeeId,
    });
    await _load();
  }

  void _showAddColumnDialog() {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nueva columna'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nombre de la columna'),
          onSubmitted: (v) {
            Navigator.pop(ctx);
            _addColumn(v.trim());
          },
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _addColumn(ctrl.text.trim());
            },
            child: const Text('Crear'),
          ),
        ],
      ),
    );
  }

  Future<void> _addColumn(String name) async {
    if (name.isEmpty) return;
    final provider = context.read<ProjectsProvider>();
    await provider.createColumn(_project.id, {
      'name': name,
      'color': '#6B7280',
      'order_index': _columns.length,
    });
    await _load();
  }

  void _longPressColumn(ProjectColumnModel col) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedEdit01),
              title: const Text('Renombrar columna'),
              onTap: () {
                Navigator.pop(ctx);
                _renameColumn(col);
              },
            ),
            ListTile(
              leading:
                  const Icon(HugeIcons.strokeRoundedDelete01, color: CkColors.error500),
              title: const Text('Eliminar columna',
                  style: TextStyle(color: CkColors.error500)),
              onTap: () {
                Navigator.pop(ctx);
                _deleteColumn(col);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _renameColumn(ProjectColumnModel col) async {
    final ctrl = TextEditingController(text: col.name);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Renombrar columna'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nombre'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text),
              child: const Text('OK')),
        ],
      ),
    );
    if (result != null && result.trim().isNotEmpty && mounted) {
      final provider = context.read<ProjectsProvider>();
      await provider.updateColumn(
          _project.id, col.id, {'name': result.trim()});
      await _load();
    }
  }

  Future<void> _deleteColumn(ProjectColumnModel col) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar columna'),
        content: Text(
            '¿Eliminar "${col.name}"? Las tareas no serán eliminadas.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar',
                style: TextStyle(color: CkColors.error500)),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      final provider = context.read<ProjectsProvider>();
      await provider.deleteColumn(_project.id, col.id);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLow,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 140,
            backgroundColor: CkColors.primary500,
            foregroundColor: CkColors.neutral0,
            flexibleSpace: FlexibleSpaceBar(
              title: Text(_project.name,
                  style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: CkColors.neutral0)),
              background: Padding(
                padding:
                    const EdgeInsets.fromLTRB(16, 80, 16, 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${_project.completedTaskCount}/${_project.taskCount} tareas',
                          style: const TextStyle(
                              color: CkColors.white70, fontSize: 12),
                        ),
                        const Spacer(),
                        if (_project.budgetCents != null)
                          Text(
                            _project.budgetFormatted,
                            style: const TextStyle(
                                color: CkColors.neutral0,
                                fontWeight: FontWeight.w600),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: _project.progressPct,
                        minHeight: 4,
                        backgroundColor:
                            CkColors.neutral0.withAlpha(50),
                        valueColor: const AlwaysStoppedAnimation(
                            CkColors.neutral0),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              IconButton(
                icon: const Icon(HugeIcons.strokeRoundedAddSquare),
                onPressed: _showAddColumnDialog,
                tooltip: 'Nueva columna',
              ),
            ],
          ),
          if (_loading)
            const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_columns.isEmpty)
            SliverFillRemaining(
              child: _ProjectLoadErrorState(
                message: _loadError ??
                    'No se pudieron cargar columnas del proyecto.',
                onRetry: _load,
                onCreateColumn: _showAddColumnDialog,
              ),
            )
          else
            SliverFillRemaining(
              hasScrollBody: true,
              child: _buildKanban(theme),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _columns.isNotEmpty
            ? () => _showAddTaskDialog(_columns.first.name)
            : null,
        backgroundColor: CkColors.primary500,
        foregroundColor: CkColors.neutral0,
        icon: const Icon(HugeIcons.strokeRoundedAdd01),
        label: const Text('Nueva tarea'),
      ),
    );
  }

  Widget _buildKanban(ThemeData theme) {
    return ListView.builder(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(12),
      itemCount: _columns.length,
      itemBuilder: (ctx, i) {
        final col = _columns[i];
        final tasks = _tasksByColumn[col.name] ?? [];
        return _KanbanColumn(
          column: col,
          tasks: tasks,
          colColor: _parseColor(col.color),
          onAddTask: () => _showAddTaskDialog(col.name),
          onTapTask: _openTask,
          onLongPressHeader: () => _longPressColumn(col),
        );
      },
    );
  }
}

class _KanbanColumn extends StatelessWidget {
  final ProjectColumnModel column;
  final List<Map<String, dynamic>> tasks;
  final Color colColor;
  final VoidCallback onAddTask;
  final void Function(Map<String, dynamic>) onTapTask;
  final VoidCallback onLongPressHeader;

  const _KanbanColumn({
    required this.column,
    required this.tasks,
    required this.colColor,
    required this.onAddTask,
    required this.onTapTask,
    required this.onLongPressHeader,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      width: 280,
      margin: const EdgeInsets.only(right: 10),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.02) : CkColors.neutral50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Color bar
          Container(
            height: 3,
            decoration: BoxDecoration(
              color: colColor,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
            ),
          ),
          // Header
          GestureDetector(
            onLongPress: onLongPressHeader,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
              child: Row(
                children: [
                  Text(
                    column.name.toUpperCase(),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: cs.onSurfaceVariant.withValues(alpha: 0.6)),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: cs.onSurfaceVariant.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(4)),
                    child: Text('${tasks.length}', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant.withValues(alpha: 0.5))),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: onAddTask,
                    borderRadius: BorderRadius.circular(4),
                    child: Icon(Icons.add_rounded, size: 18, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
                  ),
                ],
              ),
            ),
          ),
          // Tasks
          Expanded(
            child: tasks.isEmpty
                ? Center(
                    child: InkWell(
                      onTap: onAddTask,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text('+ Agregar', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant.withValues(alpha: 0.4))),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
                    itemCount: tasks.length,
                    itemBuilder: (ctx, i) => _TaskCard(task: tasks[i], onTap: () => onTapTask(tasks[i])),
                  ),
          ),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  final Map<String, dynamic> task;
  final VoidCallback onTap;

  const _TaskCard({required this.task, required this.onTap});

  static const _priorityColors = {
    'urgent': CkColors.error500,
    'high': CkColors.warning500,
    'medium': CkColors.info500,
    'low': CkColors.neutral400,
  };

  static const _priorityIcons = {
    'urgent': Icons.keyboard_double_arrow_up_rounded,
    'high': Icons.keyboard_arrow_up_rounded,
    'medium': Icons.remove_rounded,
    'low': Icons.keyboard_arrow_down_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final priority = task['priority'] as String? ?? 'medium';
    final pColor = _priorityColors[priority] ?? CkColors.info500;
    final pIcon = _priorityIcons[priority] ?? Icons.remove_rounded;
    final subtaskCount = task['subtask_count'] as int? ?? 0;
    final completedSubtasks = task['completed_subtask_count'] as int? ?? 0;
    final attachmentCount = task['attachment_count'] as int? ?? 0;
    final dueDate = task['due_date'] as String?;
    final taskId = task['id'];

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
          boxShadow: [
            BoxShadow(color: CkColors.neutral1000.withValues(alpha: isDark ? 0.15 : 0.04), blurRadius: 4, offset: const Offset(0, 1)),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Priority stripe
            Container(
              width: 3,
              constraints: const BoxConstraints(minHeight: 50),
              decoration: BoxDecoration(
                color: pColor,
                borderRadius: const BorderRadius.only(topLeft: Radius.circular(8), bottomLeft: Radius.circular(8)),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task['title'] as String? ?? '',
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600, height: 1.3),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        // Task ID
                        if (taskId != null)
                          Text('PT-$taskId', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant.withValues(alpha: 0.5), fontFamily: 'monospace')),
                        const SizedBox(width: 6),
                        // Priority
                        Icon(pIcon, size: 14, color: pColor),
                        // Subtasks
                        if (subtaskCount > 0) ...[
                          const SizedBox(width: 8),
                          Icon(Icons.check_box_outlined, size: 12, color: cs.onSurfaceVariant.withValues(alpha: 0.5)),
                          const SizedBox(width: 2),
                          Text('$completedSubtasks/$subtaskCount', style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant.withValues(alpha: 0.5))),
                        ],
                        // Attachments
                        if (attachmentCount > 0) ...[
                          const SizedBox(width: 6),
                          Icon(Icons.attach_file_rounded, size: 12, color: cs.onSurfaceVariant.withValues(alpha: 0.5)),
                          Text('$attachmentCount', style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant.withValues(alpha: 0.5))),
                        ],
                        const Spacer(),
                        // Due date
                        if (dueDate != null)
                          Text(dueDate.substring(5, 10), style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant.withValues(alpha: 0.5))),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProjectLoadErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onCreateColumn;

  const _ProjectLoadErrorState({
    required this.message,
    required this.onRetry,
    required this.onCreateColumn,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 560),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(HugeIcons.strokeRoundedAlert01, color: theme.colorScheme.error),
                  const SizedBox(width: 8),
                  Text(
                    'No se pudo abrir el tablero',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SelectableText(
                message,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(HugeIcons.strokeRoundedRefresh),
                    label: const Text('Reintentar'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: onCreateColumn,
                    icon: const Icon(HugeIcons.strokeRoundedAddSquare),
                    label: const Text('Crear columna'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
