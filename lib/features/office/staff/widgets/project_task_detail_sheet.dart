import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/ui/componentes/widgets/image_viewer.dart';
import '../models/project_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ProjectTaskDetailSheet extends StatefulWidget {
  final Map<String, dynamic> task;
  final int businessId;
  final VoidCallback? onUpdated;

  const ProjectTaskDetailSheet({
    super.key,
    required this.task,
    required this.businessId,
    this.onUpdated,
  });

  @override
  State<ProjectTaskDetailSheet> createState() =>
      _ProjectTaskDetailSheetState();
}

class _ProjectTaskDetailSheetState extends State<ProjectTaskDetailSheet> {
  final _base = ApiConfig.baseUrl;

  late TextEditingController _titleCtrl;
  late TextEditingController _descCtrl;
  late TextEditingController _subtaskCtrl;
  late String _status;
  late String _priority;

  List<SubtaskModel> _subtasks = [];
  List<TaskAttachmentModel> _attachments = [];
  bool _loadingSubtasks = true;
  bool _loadingAttachments = true;
  bool _saving = false;
  bool _uploadingPhoto = false;

  @override
  void initState() {
    super.initState();
    _titleCtrl =
        TextEditingController(text: widget.task['title'] as String? ?? '');
    _descCtrl = TextEditingController(
        text: widget.task['description'] as String? ?? '');
    _subtaskCtrl = TextEditingController();
    _status = widget.task['status'] as String? ?? 'todo';
    _priority = widget.task['priority'] as String? ?? 'medium';
    _loadSubtasks();
    _loadAttachments();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _subtaskCtrl.dispose();
    super.dispose();
  }

  int get _taskId => widget.task['id'] as int;

  Future<void> _loadSubtasks() async {
    try {
      final res =
          await http.get(Uri.parse('$_base/tasks/$_taskId/subtasks'));
      final body = jsonDecode(res.body);
      if (body['success'] == true && mounted) {
        setState(() {
          _subtasks = (body['data'] as List)
              .map((e) =>
                  SubtaskModel.fromJson(e as Map<String, dynamic>))
              .toList();
          _loadingSubtasks = false;
        });
      } else {
        if (mounted) setState(() => _loadingSubtasks = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loadingSubtasks = false);
    }
  }

  Future<void> _loadAttachments() async {
    try {
      final res =
          await http.get(Uri.parse('$_base/tasks/$_taskId/attachments'));
      final body = jsonDecode(res.body);
      if (body['success'] == true && mounted) {
        setState(() {
          _attachments = (body['data'] as List)
              .map((e) =>
                  TaskAttachmentModel.fromJson(e as Map<String, dynamic>))
              .toList();
          _loadingAttachments = false;
        });
      } else {
        if (mounted) setState(() => _loadingAttachments = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loadingAttachments = false);
    }
  }

  Future<void> _addSubtask() async {
    final title = _subtaskCtrl.text.trim();
    if (title.isEmpty) return;
    _subtaskCtrl.clear();
    try {
      final res = await http.post(
        Uri.parse('$_base/tasks/$_taskId/subtasks'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'title': title,
          'order_index': _subtasks.length,
        }),
      );
      final body = jsonDecode(res.body);
      if (body['success'] == true && body['data'] != null && mounted) {
        setState(() {
          _subtasks.add(
              SubtaskModel.fromJson(body['data'] as Map<String, dynamic>));
        });
      }
    } catch (_) {}
  }

  Future<void> _toggleSubtask(SubtaskModel s) async {
    setState(() {
      final idx = _subtasks.indexWhere((x) => x.id == s.id);
      if (idx >= 0) {
        _subtasks[idx] = SubtaskModel(
          id: s.id,
          taskId: s.taskId,
          title: s.title,
          completed: !s.completed,
          orderIndex: s.orderIndex,
        );
      }
    });
    try {
      await http.put(
        Uri.parse('$_base/tasks/$_taskId/subtasks/${s.id}'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'completed': !s.completed}),
      );
    } catch (_) {}
  }

  Future<void> _deleteSubtask(SubtaskModel s) async {
    setState(() => _subtasks.removeWhere((x) => x.id == s.id));
    try {
      await http
          .delete(Uri.parse('$_base/tasks/$_taskId/subtasks/${s.id}'));
    } catch (_) {}
  }

  Future<void> _pickAndUploadPhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickMultiImage(imageQuality: 75);
    if (picked.isEmpty) return;
    setState(() => _uploadingPhoto = true);
    final supabase = Supabase.instance.client;
    for (final xfile in picked) {
      try {
        final bytes = await xfile.readAsBytes();
        final ext = xfile.name.split('.').last;
        final path =
            'task-attachments/$_taskId/${DateTime.now().millisecondsSinceEpoch}.$ext';
        await supabase.storage
            .from('projects')
            .uploadBinary(path, bytes,
                fileOptions: FileOptions(contentType: 'image/$ext'));
        final url = supabase.storage.from('projects').getPublicUrl(path);
        // Record in backend
        final res = await http.post(
          Uri.parse('$_base/tasks/$_taskId/attachments'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'url': url,
            'filename': xfile.name,
          }),
        );
        final body = jsonDecode(res.body);
        if (body['success'] == true && body['data'] != null && mounted) {
          setState(() {
            _attachments.add(TaskAttachmentModel.fromJson(
                body['data'] as Map<String, dynamic>));
          });
        }
      } catch (_) {}
    }
    if (mounted) setState(() => _uploadingPhoto = false);
  }

  Future<void> _deleteAttachment(TaskAttachmentModel att) async {
    setState(() => _attachments.removeWhere((a) => a.id == att.id));
    try {
      await http.delete(
          Uri.parse('$_base/tasks/$_taskId/attachments/${att.id}'));
    } catch (_) {}
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await http.put(
        Uri.parse('$_base/tasks/$_taskId'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'title': _titleCtrl.text.trim(),
          'description': _descCtrl.text.trim(),
          'status': _status,
          'priority': _priority,
        }),
      );
      widget.onUpdated?.call();
      if (mounted) Navigator.pop(context);
    } catch (_) {
      setState(() => _saving = false);
    }
  }

  Color _priorityColor(String p) {
    switch (p) {
      case 'high':
        return CkColors.error500;
      case 'low':
        return CkColors.success500;
      default:
        return CkColors.warning500;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DraggableScrollableSheet(
      initialChildSize: 0.92,
      minChildSize: 0.5,
      maxChildSize: 0.97,
      expand: false,
      builder: (ctx, scroll) => Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            // Handle
            Container(
              margin: const EdgeInsets.symmetric(vertical: 10),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2)),
            ),
            Expanded(
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                children: [
                  // Title
                  TextField(
                    controller: _titleCtrl,
                    style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Título de la tarea',
                    ),
                  ),
                  // Status + Priority chips
                  Row(
                    children: [
                      _buildStatusDropdown(theme),
                      const SizedBox(width: 8),
                      _buildPriorityDropdown(theme),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Description
                  _sectionHeader(theme, 'Descripción'),
                  TextField(
                    controller: _descCtrl,
                    maxLines: null,
                    minLines: 2,
                    decoration: InputDecoration(
                      hintText: 'Agrega una descripción...',
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.all(12),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Subtasks
                  _sectionHeader(theme, 'Subtareas',
                      trailing: _loadingSubtasks
                          ? null
                          : Text(
                              '${_subtasks.where((s) => s.completed).length}/${_subtasks.length}',
                              style: TextStyle(
                                fontSize: 12,
                                color:
                                    theme.colorScheme.onSurfaceVariant,
                              ),
                            )),
                  if (_loadingSubtasks)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child:
                          Center(child: CircularProgressIndicator()),
                    )
                  else ...[
                    ..._subtasks.map((s) => _SubtaskRow(
                          subtask: s,
                          onToggle: () => _toggleSubtask(s),
                          onDelete: () => _deleteSubtask(s),
                        )),
                    // Add subtask input
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _subtaskCtrl,
                            decoration: InputDecoration(
                              hintText: 'Nueva subtarea...',
                              hintStyle: TextStyle(
                                  color: theme
                                      .colorScheme.onSurfaceVariant),
                              border: OutlineInputBorder(
                                  borderRadius:
                                      BorderRadius.circular(10)),
                              contentPadding: const EdgeInsets.all(10),
                              isDense: true,
                            ),
                            onSubmitted: (_) => _addSubtask(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          onPressed: _addSubtask,
                          icon: const Icon(HugeIcons.strokeRoundedAdd01, size: 18),
                          style: IconButton.styleFrom(
                            backgroundColor: CkColors.primary500,
                            foregroundColor: CkColors.neutral0,
                          ),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 20),

                  // Photo evidence
                  _sectionHeader(theme, 'Evidencia fotográfica',
                      trailing: _uploadingPhoto
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2))
                          : TextButton.icon(
                              onPressed: _pickAndUploadPhoto,
                              icon: const Icon(HugeIcons.strokeRoundedImageAdd01,
                                  size: 16),
                              label: const Text('Agregar'),
                              style: TextButton.styleFrom(
                                foregroundColor: CkColors.primary500,
                                padding: EdgeInsets.zero,
                              ),
                            )),
                  if (_loadingAttachments)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child:
                          Center(child: CircularProgressIndicator()),
                    )
                  else if (_attachments.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Sin fotos adjuntas',
                        style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 13),
                      ),
                    )
                  else
                    SizedBox(
                      height: 100,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: _attachments.length,
                        itemBuilder: (ctx, i) {
                          final att = _attachments[i];
                          return GestureDetector(
                            onTap: () =>
                                _viewPhoto(context, att.url),
                            onLongPress: () =>
                                _confirmDeletePhoto(context, att),
                            child: Container(
                              width: 90,
                              height: 90,
                              margin: const EdgeInsets.only(right: 8),
                              decoration: BoxDecoration(
                                borderRadius:
                                    BorderRadius.circular(10),
                                image: DecorationImage(
                                  image: NetworkImage(att.url),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                  const SizedBox(height: 32),

                  // Save button
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: CkColors.primary500,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: _saving
                        ? const CircularProgressIndicator(
                            color: CkColors.neutral0, strokeWidth: 2)
                        : const Text('Guardar cambios',
                            style: TextStyle(
                                fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(ThemeData theme, String title,
      {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _buildStatusDropdown(ThemeData theme) {
    const statuses = {
      'todo': 'Por hacer',
      'in_progress': 'En progreso',
      'review': 'En revisión',
      'done': 'Completado',
    };
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: _status,
        isDense: true,
        borderRadius: BorderRadius.circular(10),
        items: statuses.entries
            .map((e) => DropdownMenuItem(
                value: e.key,
                child: Text(e.value, style: const TextStyle(fontSize: 13))))
            .toList(),
        onChanged: (v) => setState(() => _status = v ?? _status),
      ),
    );
  }

  Widget _buildPriorityDropdown(ThemeData theme) {
    const priorities = {
      'low': 'Baja',
      'medium': 'Media',
      'high': 'Alta',
    };
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: _priority,
        isDense: true,
        borderRadius: BorderRadius.circular(10),
        items: priorities.entries
            .map((e) => DropdownMenuItem(
                value: e.key,
                child: Row(children: [
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                        color: _priorityColor(e.key),
                        shape: BoxShape.circle),
                  ),
                  Text(e.value,
                      style: const TextStyle(fontSize: 13)),
                ])))
            .toList(),
        onChanged: (v) => setState(() => _priority = v ?? _priority),
      ),
    );
  }

  void _viewPhoto(BuildContext context, String url) {
    AppImageViewer.show(context, url);
  }

  void _confirmDeletePhoto(BuildContext context, TaskAttachmentModel att) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar foto'),
        content: const Text('¿Eliminar esta foto?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _deleteAttachment(att);
            },
            child: const Text('Eliminar',
                style: TextStyle(color: CkColors.error500)),
          ),
        ],
      ),
    );
  }
}

class _SubtaskRow extends StatelessWidget {
  final SubtaskModel subtask;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  const _SubtaskRow({
    required this.subtask,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Checkbox(
          value: subtask.completed,
          onChanged: (_) => onToggle(),
          activeColor: CkColors.primary500,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
        Expanded(
          child: Text(
            subtask.title,
            style: TextStyle(
              fontSize: 14,
              decoration:
                  subtask.completed ? TextDecoration.lineThrough : null,
              color: subtask.completed
                  ? Theme.of(context).colorScheme.onSurfaceVariant
                  : null,
            ),
          ),
        ),
        IconButton(
          icon: const Icon(HugeIcons.strokeRoundedCancel01, size: 16),
          onPressed: onDelete,
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
        ),
      ],
    );
  }
}
