import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/ui/ui.dart';

import '../models/task_model.dart';
import '../providers/tasks_provider.dart';
import '../services/task_notification_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

bool _isValidUrl(String? url) =>
    url != null &&
    url.isNotEmpty &&
    (url.startsWith('http://') || url.startsWith('https://'));

class TaskDetailSheet extends StatefulWidget {
  final Task task;
  final int businessId;

  const TaskDetailSheet({
    super.key,
    required this.task,
    required this.businessId,
  });

  /// Opens the task detail bottom sheet.
  static Future<void> show(
    BuildContext context, {
    required Task task,
    required int businessId,
    required TasksProvider provider,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (ctx) => ChangeNotifierProvider.value(
        value: provider,
        child: TaskDetailSheet(task: task, businessId: businessId),
      ),
    );
  }

  @override
  State<TaskDetailSheet> createState() => _TaskDetailSheetState();
}

class _TaskDetailSheetState extends State<TaskDetailSheet> {
  late Task _task;
  bool _editing = false;
  bool _saving = false;
  bool _deleting = false;

  // Edit controllers
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late String _editPriority;
  DateTime? _editDueDate;
  bool _clearDueDate = false;

  // Data
  List<String> _instructionImages = [];
  List<Map<String, dynamic>> _completionPhotos = [];
  bool _loadingData = true;
  bool _uploadingImage = false;

  List<Map<String, dynamic>> _allEmployees = [];
  bool _loadingEmployees = true;

  static const _priorities = [
    ('low', '⚪ Baja', CkColors.neutral400),
    ('medium', '🟢 Media', CkColors.success500),
    ('high', '🟡 Alta', CkColors.warning500),
    ('urgent', '🔴 Urgente', CkColors.error500),
  ];

  static const _statuses = [
    ('pending', 'Pendiente', CkColors.warning500, HugeIcons.strokeRoundedCircle),
    ('in_progress', 'En Curso', CkColors.info500, HugeIcons.strokeRoundedPlayCircle),
    ('completed', 'Completado', CkColors.success500, HugeIcons.strokeRoundedCheckmarkCircle01),
  ];

  @override
  void initState() {
    super.initState();
    _task = widget.task;
    _titleCtrl = TextEditingController(text: _task.title);
    _descCtrl = TextEditingController(text: _task.description ?? '');
    _editPriority = _task.priority;
    _editDueDate = _task.dueDate;
    _loadData();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    await Future.wait([_loadImages(), _loadEmployees()]);
  }

  Future<void> _loadImages() async {
    try {
      final instrRes = await Supabase.instance.client
          .from('task_instruction_images')
          .select('url')
          .eq('task_id', _task.id)
          .order('created_at');
      _instructionImages = (instrRes as List)
          .map((r) => r['url'] as String)
          .toList();

      final compRes = await Supabase.instance.client
          .from('task_completion_photos')
          .select('url, employee_id, created_at, employees(name, image)')
          .eq('task_id', _task.id)
          .order('created_at', ascending: false);
      _completionPhotos = List<Map<String, dynamic>>.from(compRes as List);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingData = false);
    }
  }

  Future<void> _loadEmployees() async {
    try {
      // Traemos TODOS los empleados del business (incluyendo `status` en la
      // selección para poder mostrar inactivos atenuados si quisiéramos).
      // Antes filtrábamos por `status = 'Activo'` exacto, lo que dejaba
      // fuera filas con valores como 'activo', 'ACTIVE', etc.
      final res = await Supabase.instance.client
          .from('employees')
          .select('id, name, image, status')
          .eq('business_id', widget.businessId)
          .order('name');
      if (mounted) {
        final all = List<Map<String, dynamic>>.from(res);
        // Filtramos en cliente case-insensitive: solo excluimos los
        // explícitamente marcados como inactivo/disabled.
        final activos = all.where((e) {
          final s = (e['status'] ?? '').toString().toLowerCase().trim();
          return s != 'inactivo' && s != 'inactive' && s != 'disabled';
        }).toList();
        setState(() {
          _allEmployees = activos;
          _loadingEmployees = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingEmployees = false);
    }
  }

  Color _priorityColor(String priority) {
    switch (priority) {
      case 'urgent':
        return CkColors.error500;
      case 'high':
        return CkColors.warning500;
      case 'medium':
        return CkColors.success500;
      default:
        return CkColors.neutral400;
    }
  }

  String _priorityLabel(String priority) {
    switch (priority) {
      case 'urgent':
        return '🔴 Urgente';
      case 'high':
        return '🟡 Alta';
      case 'medium':
        return '🟢 Media';
      default:
        return '⚪ Baja';
    }
  }

  Future<void> _changeStatus(String newStatus) async {
    if (newStatus == _task.status) return;
    final provider = context.read<TasksProvider>();
    setState(() => _saving = true);
    final ok = await provider.updateTaskStatus(_task.id, newStatus);
    if (!mounted) return;
    if (ok) {
      final updated = provider.getTaskById(_task.id);
      setState(() {
        if (updated != null) _task = updated;
        _saving = false;
      });
      // Send notification (fire & forget)
      final empIds = _task.assignments.map((a) => a.employeeId).toList();
      TaskNotificationService.notifyStatusChanged(
        taskId: _task.id,
        taskTitle: _task.title,
        newStatus: newStatus,
        employeeIds: empIds,
      );
    } else {
      setState(() => _saving = false);
    }
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    final provider = context.read<TasksProvider>();
    setState(() => _saving = true);
    final ok = await provider.updateTask(
      _task.id,
      title: title,
      description: _descCtrl.text.trim(),
      priority: _editPriority,
      dueDate: _clearDueDate ? null : _editDueDate,
      clearDueDate: _clearDueDate,
    );
    if (!mounted) return;
    if (ok) {
      final updated = provider.getTaskById(_task.id);
      setState(() {
        if (updated != null) _task = updated;
        _editing = false;
        _saving = false;
      });
    } else {
      setState(() => _saving = false);
    }
  }

  Future<void> _uploadInstructionImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 80,
    );
    if (picked == null || !mounted) return;
    setState(() => _uploadingImage = true);
    try {
      final bytes = await picked.readAsBytes();
      final ext = picked.name.split('.').last;
      final path =
          '${widget.businessId}/${_task.id}/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await Supabase.instance.client.storage
          .from('task_instructions')
          .uploadBinary(path, bytes);
      final url = Supabase.instance.client.storage
          .from('task_instructions')
          .getPublicUrl(path);
      await Supabase.instance.client.from('task_instruction_images').insert({
        'task_id': _task.id,
        'url': url,
      });
      if (mounted) setState(() => _instructionImages.add(url));
    } catch (_) {
    } finally {
      if (mounted) setState(() => _uploadingImage = false);
    }
  }

  Future<void> _addEmployee(int empId) async {
    final provider = context.read<TasksProvider>();
    setState(() => _saving = true);
    final ok = await provider.assignTask(_task.id, empId);
    if (!mounted) return;
    if (ok) {
      final updated = provider.getTaskById(_task.id);
      setState(() {
        if (updated != null) _task = updated;
        _saving = false;
      });
      // Notify
      TaskNotificationService.notifyTaskAssigned(
        businessId: widget.businessId,
        taskId: _task.id,
        taskTitle: _task.title,
        employeeIds: [empId],
      );
    } else {
      setState(() => _saving = false);
    }
  }

  Future<void> _removeEmployee(int empId) async {
    final provider = context.read<TasksProvider>();
    setState(() => _saving = true);
    await provider.removeAssignment(_task.id, empId);
    if (!mounted) return;
    final updated = provider.getTaskById(_task.id);
    setState(() {
      if (updated != null) _task = updated;
      _saving = false;
    });
  }

  Future<void> _deleteTask() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('¿Eliminar tarea?'),
        content: Text('Se eliminará "${_task.title}" de forma permanente.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            style: FilledButton.styleFrom(backgroundColor: CkColors.error500),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _deleting = true);
    final provider = context.read<TasksProvider>();
    await provider.deleteTask(_task.id);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _editDueDate ?? now,
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() {
        _editDueDate = picked;
        _clearDueDate = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final screenH = MediaQuery.of(context).size.height;
    final prioColor = _priorityColor(_task.priority);

    return Container(
      height: screenH * 0.92,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // ── Handle ──
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 12, bottom: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // ── Header bar ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: prioColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: Text(
                    _priorityLabel(_task.priority),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: prioColor,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _editing
                      ? TextField(
                          controller: _titleCtrl,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                          decoration: const InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                          ),
                          maxLines: 2,
                        )
                      : Text(
                          _task.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
                const SizedBox(width: 8),
                if (!_editing)
                  IconButton(
                    icon: const Icon(HugeIcons.strokeRoundedEdit01, size: 20),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() {
                      _editing = true;
                      _editPriority = _task.priority;
                      _editDueDate = _task.dueDate;
                      _titleCtrl.text = _task.title;
                      _descCtrl.text = _task.description ?? '';
                    }),
                  ),
                IconButton(
                  icon: const Icon(HugeIcons.strokeRoundedCancel01, size: 20),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          // ── Status selector ──
          _buildStatusBar(theme),

          const Divider(height: 1),

          // ── Scrollable content ──
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Description
                  _SectionHeader(icon: '📝', label: 'Descripción'),
                  const SizedBox(height: 8),
                  _editing
                      ? AppInput.area(
                          controller: _descCtrl,
                          placeholder: 'Describe el trabajo en detalle…',
                          minLines: 3,
                          maxLines: 8,
                        )
                      : _task.description?.isNotEmpty == true
                      ? Text(
                          _task.description!,
                          style: theme.textTheme.bodyMedium,
                        )
                      : Text(
                          'Sin descripción.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontStyle: FontStyle.italic,
                          ),
                        ),

                  const SizedBox(height: 20),

                  // Priority & due date
                  _SectionHeader(icon: '⚙️', label: 'Detalles'),
                  const SizedBox(height: 8),
                  if (_editing) ...[
                    // Priority chips
                    AppLabel(
                      text: 'Prioridad',
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: _priorities.map((p) {
                          final sel = _editPriority == p.$1;
                          return GestureDetector(
                            onTap: () => setState(() => _editPriority = p.$1),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: sel
                                    ? p.$3.withValues(alpha: 0.15)
                                    : theme.colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(50),
                                border: Border.all(
                                  color: sel
                                      ? p.$3
                                      : theme.colorScheme.outlineVariant,
                                ),
                              ),
                              child: Text(
                                p.$2,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: sel
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: sel
                                      ? p.$3
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Due date
                    AppLabel(
                      text: 'Fecha límite',
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: _pickDueDate,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: theme.colorScheme.outlineVariant,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      HugeIcons.strokeRoundedCalendar01,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _editDueDate != null && !_clearDueDate
                                          ? '${_editDueDate!.day}/${_editDueDate!.month}/${_editDueDate!.year}'
                                          : 'Sin fecha',
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (_editDueDate != null && !_clearDueDate) ...[
                            const SizedBox(width: 8),
                            IconButton(
                              icon: const Icon(HugeIcons.strokeRoundedCancel01, size: 18),
                              onPressed: () =>
                                  setState(() => _clearDueDate = true),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ] else ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _InfoChip(
                          icon: HugeIcons.strokeRoundedFlag01,
                          label: _priorityLabel(_task.priority),
                          color: _priorityColor(_task.priority),
                        ),
                        if (_task.dueDate != null)
                          _InfoChip(
                            icon: HugeIcons.strokeRoundedCalendar01,
                            label:
                                '${_task.dueDate!.day}/${_task.dueDate!.month}/${_task.dueDate!.year}',
                            color: _task.isOverdue
                                ? CkColors.error500
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        _InfoChip(
                          icon: HugeIcons.strokeRoundedTime01,
                          label: _task.createdAt.day == DateTime.now().day
                              ? 'Hoy'
                              : '${_task.createdAt.day}/${_task.createdAt.month}/${_task.createdAt.year}',
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 24),

                  // Assigned employees — el botón Agregar SIEMPRE está
                  // disponible (antes solo se mostraba en modo edición, lo
                  // cual obligaba a un paso extra para asignar).
                  Row(
                    children: [
                      const _SectionHeader(icon: '👥', label: 'Asignados'),
                      const Spacer(),
                      _AddEmployeeButton(
                        allEmployees: _allEmployees,
                        assignedIds: _task.assignments
                            .map((a) => a.employeeId)
                            .toList(),
                        loading: _loadingEmployees,
                        onAdd: _addEmployee,
                        saving: _saving,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _task.assignments.isEmpty
                      ? Text(
                          'Sin asignados.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontStyle: FontStyle.italic,
                          ),
                        )
                      : Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _task.assignments.map((a) {
                            final emp = a.employee;
                            final name = emp?.name ?? 'Empleado';
                            final img = emp?.profileImage ?? '';
                            // Botón de quitar siempre disponible: gatear
                            // por modo edición duplicaba el flujo de
                            // asignación que ya es nativo.
                            return _AssigneeChip(
                              name: name,
                              imageUrl: img,
                              canRemove: !_saving,
                              onRemove: () => _removeEmployee(a.employeeId),
                            );
                          }).toList(),
                        ),

                  const SizedBox(height: 24),

                  // Instruction images
                  Row(
                    children: [
                      const _SectionHeader(
                        icon: '📋',
                        label: 'Instrucciones de trabajo',
                      ),
                      const Spacer(),
                      if (!_uploadingImage)
                        IconButton(
                          icon: Icon(
                            HugeIcons.strokeRoundedImageAdd01,
                            color: theme.colorScheme.primary,
                            size: 22,
                          ),
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Agregar imagen',
                          onPressed: _uploadInstructionImage,
                        )
                      else
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_loadingData)
                    const SizedBox(height: 2, child: LinearProgressIndicator())
                  else if (_instructionImages.isEmpty)
                    GestureDetector(
                      onTap: _uploadInstructionImage,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: theme.colorScheme.outlineVariant,
                            style: BorderStyle.solid,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              HugeIcons.strokeRoundedImageAdd01,
                              size: 32,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Agrega fotos o imágenes del trabajo',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    _ImageGrid(
                      imageUrls: _instructionImages,
                      onTap: (url) => _showPhoto(context, url),
                    ),

                  if (_completionPhotos.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const _SectionHeader(
                      icon: '✅',
                      label: 'Fotos de completado',
                    ),
                    const SizedBox(height: 8),
                    _CompletionPhotoGrid(
                      photos: _completionPhotos,
                      onTap: (url) => _showPhoto(context, url),
                    ),
                  ],

                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),

          // ── Action bar ──
          _buildActionBar(theme),
        ],
      ),
    );
  }

  Widget _buildStatusBar(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(50),
        ),
        child: Row(
          children: _statuses.map((s) {
            final isSelected = _task.status == s.$1;
            return Expanded(
              child: GestureDetector(
                onTap: _saving ? null : () => _changeStatus(s.$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? s.$3.withValues(alpha: 0.15)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(50),
                    border: isSelected
                        ? Border.all(color: s.$3.withValues(alpha: 0.4))
                        : null,
                  ),
                  child: _saving && isSelected
                      ? const Center(
                          child: SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              s.$4,
                              size: 13,
                              color: isSelected
                                  ? s.$3
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              s.$2,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: isSelected
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                color: isSelected
                                    ? s.$3
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildActionBar(ThemeData theme) {
    if (!_editing) return const SizedBox.shrink();
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        12 + MediaQuery.of(context).viewInsets.bottom,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          // Delete
          IconButton(
            icon: _deleting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: CkColors.error500,
                    ),
                  )
                : const Icon(HugeIcons.strokeRoundedDelete01, color: CkColors.error500),
            onPressed: _deleting || _saving ? null : _deleteTask,
          ),
          const SizedBox(width: 8),
          // Cancel
          Expanded(
            child: AppButton.outline(
              text: 'Cancelar',
              onPressed: _saving
                  ? null
                  : () => setState(() {
                      _editing = false;
                      _titleCtrl.text = _task.title;
                      _descCtrl.text = _task.description ?? '';
                      _editPriority = _task.priority;
                      _editDueDate = _task.dueDate;
                      _clearDueDate = false;
                    }),
            ),
          ),
          const SizedBox(width: 12),
          // Save
          Expanded(
            child: AppButton.primary(
              text: 'Guardar',
              icon: HugeIcons.strokeRoundedCheckmarkCircle01,
              isLoading: _saving,
              onPressed: _saving ? null : _save,
            ),
          ),
        ],
      ),
    );
  }

  void _showPhoto(BuildContext context, String url) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        child: Stack(
          children: [
            GestureDetector(
              onTap: () => Navigator.pop(ctx),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  errorBuilder: (_, e, st) => const Icon(
                    HugeIcons.strokeRoundedImageNotFound01,
                    size: 60,
                    color: CkColors.neutral0,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                icon: const Icon(HugeIcons.strokeRoundedCancel01, color: CkColors.neutral0),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Supporting Widgets
// ─────────────────────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String icon;
  final String label;

  const _SectionHeader({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(icon, style: const TextStyle(fontSize: 14)),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _InfoChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _AssigneeChip extends StatelessWidget {
  final String name;
  final String imageUrl;
  final bool canRemove;
  final VoidCallback onRemove;

  const _AssigneeChip({
    required this.name,
    required this.imageUrl,
    required this.canRemove,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initials = name.isNotEmpty ? name.substring(0, 1).toUpperCase() : '?';
    return Container(
      padding: const EdgeInsets.only(left: 4, right: 8, top: 4, bottom: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 13,
            backgroundImage: _isValidUrl(imageUrl)
                ? NetworkImage(imageUrl)
                : null,
            backgroundColor: theme.colorScheme.primaryContainer,
            child: !_isValidUrl(imageUrl)
                ? Text(
                    initials,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 7),
          Text(
            name,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          if (canRemove) ...[
            const SizedBox(width: 4),
            GestureDetector(
              onTap: onRemove,
              child: Icon(
                HugeIcons.strokeRoundedCancel01,
                size: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AddEmployeeButton extends StatelessWidget {
  final List<Map<String, dynamic>> allEmployees;
  final List<int> assignedIds;
  final bool loading;
  final bool saving;
  final Future<void> Function(int) onAdd;

  const _AddEmployeeButton({
    required this.allEmployees,
    required this.assignedIds,
    required this.loading,
    required this.saving,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final unassigned = allEmployees
        .where((e) => !assignedIds.contains(e['id']))
        .toList();
    if (unassigned.isEmpty) return const SizedBox.shrink();
    return GestureDetector(
      onTap: saving ? null : () => _showPicker(context, unassigned),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(50),
          border: Border.all(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              HugeIcons.strokeRoundedUserAdd01,
              size: 14,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 5),
            Text(
              'Agregar',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showPicker(BuildContext context, List<Map<String, dynamic>> employees) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                'Asignar empleado',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              ...employees.map((emp) {
                final name = (emp['name'] ?? '').toString();
                final img = (emp['image'] ?? '').toString();
                final id = (emp['id'] as num).toInt();
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundImage: _isValidUrl(img)
                        ? NetworkImage(img)
                        : null,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: !_isValidUrl(img)
                        ? Text(
                            name.isNotEmpty ? name[0].toUpperCase() : '?',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          )
                        : null,
                  ),
                  title: Text(
                    name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  trailing: const Icon(HugeIcons.strokeRoundedAdd01),
                  onTap: () {
                    Navigator.pop(ctx);
                    onAdd(id);
                  },
                );
              }),
            ],
          ),
        );
      },
    );
  }
}

class _ImageGrid extends StatelessWidget {
  final List<String> imageUrls;
  final void Function(String) onTap;

  const _ImageGrid({required this.imageUrls, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 1,
      ),
      itemCount: imageUrls.length,
      itemBuilder: (_, i) => GestureDetector(
        onTap: () => onTap(imageUrls[i]),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.network(
            imageUrls[i],
            fit: BoxFit.cover,
            errorBuilder: (_, e, st) => Container(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Icon(
                HugeIcons.strokeRoundedImageNotFound01,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompletionPhotoGrid extends StatelessWidget {
  final List<Map<String, dynamic>> photos;
  final void Function(String) onTap;

  const _CompletionPhotoGrid({required this.photos, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: photos.map((p) {
        final url = p['url'] as String? ?? '';
        final emp = p['employees'] as Map<String, dynamic>?;
        final name = emp?['name']?.toString() ?? 'Empleado';
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 10,
                    backgroundImage: _isValidUrl(emp?['image'] as String?)
                        ? NetworkImage(emp!['image'] as String)
                        : null,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: !_isValidUrl(emp?['image'] as String?)
                        ? Text(
                            name[0].toUpperCase(),
                            style: TextStyle(
                              fontSize: 8,
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    name,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              GestureDetector(
                onTap: () => onTap(url),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    url,
                    width: double.infinity,
                    height: 160,
                    fit: BoxFit.cover,
                    errorBuilder: (_, e, st) => Container(
                      height: 80,
                      color: Theme.of(
                        context,
                      ).colorScheme.surfaceContainerHighest,
                      child: Icon(
                        HugeIcons.strokeRoundedImageNotFound01,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
