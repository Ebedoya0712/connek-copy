import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/network/api_client.dart';
import '../models/task_model.dart';
import 'task_photo_viewer.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Full-screen detail sheet for an employee viewing/interacting with a task.
/// Shows: description, priority, due date, location, assigned employees,
/// evidence photos, and allows uploading new evidence + status changes.
class EmployeeTaskDetailSheet extends ConsumerStatefulWidget {
  final Task task;
  final int employeeId;
  final String? employeeName;

  const EmployeeTaskDetailSheet({
    super.key,
    required this.task,
    required this.employeeId,
    this.employeeName,
  });

  static void show(BuildContext context, Task task, int employeeId, {String? employeeName}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => EmployeeTaskDetailSheet(
        task: task,
        employeeId: employeeId,
        employeeName: employeeName,
      ),
    );
  }

  @override
  ConsumerState<EmployeeTaskDetailSheet> createState() =>
      _EmployeeTaskDetailSheetState();
}

class _EmployeeTaskDetailSheetState extends ConsumerState<EmployeeTaskDetailSheet> {
  List<Map<String, dynamic>> _photos = [];
  List<String> _instructionImages = [];
  bool _loadingPhotos = true;
  bool _uploading = false;
  bool _updatingStatus = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final db = Supabase.instance.client;

    // Load completion photos
    try {
      // Intentar con caption. Si la columna no existe, reintentar sin ella.
      List<dynamic> photosRes;
      try {
        photosRes = await db
            .from('task_completion_photos')
            .select('id, photo_url, employee_id, caption, created_at')
            .eq('task_id', widget.task.id)
            .order('created_at', ascending: false);
      } catch (_) {
        photosRes = await db
            .from('task_completion_photos')
            .select('id, photo_url, employee_id, created_at')
            .eq('task_id', widget.task.id)
            .order('created_at', ascending: false);
      }
      _photos = List<Map<String, dynamic>>.from(photosRes);
    } catch (_) {}

    // Load instruction images
    try {
      final instrRes = await db
          .from('task_instruction_images')
          .select('image_url')
          .eq('task_id', widget.task.id)
          .order('sort_order');
      _instructionImages = (instrRes as List)
          .map((r) => (r['image_url'] ?? '').toString())
          .where((u) => u.isNotEmpty)
          .toList();
    } catch (_) {}

    if (mounted) setState(() => _loadingPhotos = false);
  }

  static const int _maxFileBytes = 10 * 1024 * 1024; // 10 MB
  static const Set<String> _allowedExts = {'jpg', 'jpeg', 'png', 'webp', 'heic'};

  // Bucket usado: el bucket "task_photos" no existe en Storage, reusamos "business".
  static const String _bucket = 'business';

  Future<void> _uploadEvidence({bool fromCamera = true}) async {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);

    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 80,
    );
    if (picked == null || !mounted) return;

    final rawExt = picked.name.contains('.')
        ? picked.name.split('.').last.toLowerCase()
        : 'jpg';
    final ext = _allowedExts.contains(rawExt) ? rawExt : 'jpg';

    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    if (bytes.lengthInBytes > _maxFileBytes) {
      messenger?.showSnackBar(SnackBar(
        content: Text('La imagen supera el límite de 10 MB '
            '(tamaño: ${(bytes.lengthInBytes / 1024 / 1024).toStringAsFixed(1)} MB)'),
        backgroundColor: CkColors.error700,
      ));
      return;
    }
    if (bytes.isEmpty) {
      messenger?.showSnackBar(SnackBar(
        content: const Text('Archivo vacío o ilegible'),
        backgroundColor: CkColors.error700,
      ));
      return;
    }

    // Mostrar preview + caption antes de subir.
    final caption = await showDialog<String?>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _EvidencePreviewDialog(bytes: bytes),
    );
    if (caption == null || !mounted) return; // canceló

    setState(() => _uploading = true);

    final db = Supabase.instance.client;
    String? storagePath;
    try {
      storagePath =
          'tasks/${widget.task.id}/emp_${widget.employeeId}_${DateTime.now().millisecondsSinceEpoch}.$ext';

      await db.storage.from(_bucket).uploadBinary(
        storagePath,
        bytes,
        fileOptions: FileOptions(
          contentType: ext == 'jpg' ? 'image/jpeg' : 'image/$ext',
          upsert: false,
        ),
      );
      final url = db.storage.from(_bucket).getPublicUrl(storagePath);

      Map<String, dynamic>? inserted;
      try {
        // Intento con caption. Si la columna no existe, reintentar sin ella.
        try {
          final res = await db.from('task_completion_photos').insert({
            'task_id': widget.task.id,
            'employee_id': widget.employeeId,
            'photo_url': url,
            if (caption.isNotEmpty) 'caption': caption,
          }).select().single();
          inserted = Map<String, dynamic>.from(res);
        } catch (e) {
          if (e.toString().toLowerCase().contains('caption')) {
            final res = await db.from('task_completion_photos').insert({
              'task_id': widget.task.id,
              'employee_id': widget.employeeId,
              'photo_url': url,
            }).select().single();
            inserted = Map<String, dynamic>.from(res);
            if (caption.isNotEmpty) inserted['caption'] = caption;
          } else {
            rethrow;
          }
        }
      } catch (e) {
        try {
          await db.storage.from(_bucket).remove([storagePath]);
        } catch (_) {}
        throw Exception('No se pudo registrar en la base de datos: $e');
      }

      if (mounted) {
        setState(() {
          _photos.insert(0, inserted!);
          _uploading = false;
        });
      }

      // Fire notification to task creator + other assignees (fire-and-forget)
      try {
        final api = ref.read(apiClientProvider);
        await api.post(
          '/tasks/${widget.task.id}/notify-evidence',
          body: {
            'employee_id': widget.employeeId,
            'photo_id': inserted['id'],
          },
        );
      } catch (_) {}

      messenger?.showSnackBar(
        const SnackBar(content: Text('Evidencia guardada'), duration: Duration(seconds: 2)),
      );
    } catch (e) {
      if (mounted) setState(() => _uploading = false);
      messenger?.showSnackBar(
        SnackBar(
          content: Text('Error: $e'),
          backgroundColor: CkColors.error700,
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: 'Reintentar',
            textColor: CkColors.neutral0,
            onPressed: () => _uploadEvidence(fromCamera: fromCamera),
          ),
        ),
      );
    }
  }

  Future<void> _updateStatus(String newStatus) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _updatingStatus = true);
    try {
      final api = ref.read(apiClientProvider);
      final res = await api.put('/tasks/${widget.task.id}', body: {'status': newStatus});
      if (res is Map && res['success'] == false) {
        throw Exception(res['error'] ?? 'Error actualizando estado');
      }
    } catch (e) {
      // Fallback: write direct to Supabase so the user isn't blocked if backend is down
      try {
        await Supabase.instance.client
            .from('tasks')
            .update({'status': newStatus})
            .eq('id', widget.task.id);
      } catch (e2) {
        if (mounted) setState(() => _updatingStatus = false);
        messenger?.showSnackBar(SnackBar(
          content: Text('No se pudo actualizar estado: $e2'),
          backgroundColor: CkColors.error700,
        ));
        return;
      }
    }
    if (mounted) {
      setState(() => _updatingStatus = false);
      Navigator.pop(context);
    }
  }

  Color _priorityColor() {
    switch (widget.task.priority) {
      case 'urgent': return CkColors.error500;
      case 'high': return CkColors.warning500;
      case 'medium': return CkColors.info500;
      default: return CkColors.neutral500;
    }
  }

  String _priorityLabel() {
    switch (widget.task.priority) {
      case 'urgent': return 'Urgente';
      case 'high': return 'Alta';
      case 'medium': return 'Media';
      default: return 'Baja';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final task = widget.task;
    final h = MediaQuery.of(context).size.height * 0.9;

    return Container(
      height: h,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Handle
          const SizedBox(height: 8),
          Center(
            child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
            child: Row(
              children: [
                Container(
                  width: 10, height: 10,
                  decoration: BoxDecoration(
                    color: _priorityColor(),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    task.title,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(HugeIcons.strokeRoundedCancel01),
                ),
              ],
            ),
          ),

          // Status bar
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Row(
              children: [
                _statusChip('Pendiente', 'pending', task.status, theme),
                const SizedBox(width: 6),
                _statusChip('En Curso', 'in_progress', task.status, theme),
                const SizedBox(width: 6),
                _statusChip('Completada', 'completed', task.status, theme),
              ],
            ),
          ),

          const SizedBox(height: 8),
          const Divider(height: 1),

          // Content
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Priority + Due date
                  Row(
                    children: [
                      _infoBadge(
                        icon: HugeIcons.strokeRoundedFlag01,
                        label: _priorityLabel(),
                        color: _priorityColor(),
                        isDark: isDark,
                      ),
                      const SizedBox(width: 8),
                      if (task.dueDate != null)
                        _infoBadge(
                          icon: HugeIcons.strokeRoundedCalendar01,
                          label: _formatDate(task.dueDate!),
                          color: task.isOverdue
                              ? CkColors.error500
                              : theme.colorScheme.primary,
                          isDark: isDark,
                        ),
                      if (task.estimatedHours != null) ...[
                        const SizedBox(width: 8),
                        _infoBadge(
                          icon: HugeIcons.strokeRoundedClock01,
                          label: '${task.estimatedHours}h',
                          color: theme.colorScheme.secondary,
                          isDark: isDark,
                        ),
                      ],
                    ],
                  ),

                  // Description
                  if (task.description != null && task.description!.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('Descripción', style: _sectionStyle(theme)),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? CkBnk.bnk2 : CkColors.neutral100,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        task.description!,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],

                  // Location
                  if (task.hasLocation) ...[
                    const SizedBox(height: 16),
                    Text('Ubicación', style: _sectionStyle(theme)),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? CkBnk.bnk2 : CkColors.neutral100,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(HugeIcons.strokeRoundedLocation01, size: 16, color: CkColors.neutral500),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              task.address ?? '${task.latitude}, ${task.longitude}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Instruction images
                  if (_instructionImages.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('Instrucciones', style: _sectionStyle(theme)),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 100,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _instructionImages.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (ctx, i) => GestureDetector(
                          onTap: () => _showPhotoDialog(ctx, _instructionImages[i]),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.network(
                              _instructionImages[i],
                              width: 100, height: 100, fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],

                  // Evidence section
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Text('Evidencia', style: _sectionStyle(theme)),
                      const Spacer(),
                      Text(
                        '${_photos.length} foto${_photos.length == 1 ? '' : 's'}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Upload buttons
                  Row(
                    children: [
                      Expanded(
                        child: _uploadButton(
                          theme: theme,
                          icon: HugeIcons.strokeRoundedCamera01,
                          label: 'Tomar foto',
                          onTap: _uploading ? null : () => _uploadEvidence(fromCamera: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _uploadButton(
                          theme: theme,
                          icon: HugeIcons.strokeRoundedImage01,
                          label: 'Galería',
                          onTap: _uploading ? null : () => _uploadEvidence(fromCamera: false),
                        ),
                      ),
                    ],
                  ),

                  if (_uploading)
                    const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: Center(child: LinearProgressIndicator()),
                    ),

                  // Photo grid
                  if (_loadingPhotos)
                    const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  else if (_photos.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 6,
                        mainAxisSpacing: 6,
                      ),
                      itemCount: _photos.length,
                      itemBuilder: (ctx, i) {
                        final photo = _photos[i];
                        final url = (photo['photo_url'] ?? '').toString();
                        final pid = photo['id'];
                        final caption =
                            (photo['caption'] ?? '').toString().trim();
                        final hasCaption = caption.isNotEmpty;
                        return GestureDetector(
                          onTap: () {
                            if (hasCaption) {
                              _showPhotoWithCaption(ctx, url, caption);
                            } else if (pid != null) {
                              TaskPhotoViewer.show(
                                ctx,
                                taskId: widget.task.id,
                                photoId: int.tryParse(pid.toString()) ?? 0,
                                photoUrl: url,
                                authorType: 'employee',
                                authorId: widget.employeeId,
                                authorName: widget.employeeName,
                              );
                            } else {
                              _showPhotoDialog(ctx, url);
                            }
                          },
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.network(
                                  url,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    color: theme.colorScheme.surfaceContainerHighest,
                                    child: const Icon(HugeIcons.strokeRoundedImageNotFound01),
                                  ),
                                ),
                              ),
                              if (hasCaption)
                                Positioned(
                                  left: 4, right: 4, bottom: 4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: CkColors.neutral1000.withValues(alpha: 0.65),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          HugeIcons.strokeRoundedMessage01,
                                          size: 10,
                                          color: CkColors.neutral0,
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            caption,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 10,
                                              color: CkColors.neutral0,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              else
                                Positioned(
                                  right: 4, bottom: 4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: CkColors.neutral1000.withValues(alpha: 0.55),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(HugeIcons.strokeRoundedMessage01,
                                            size: 10, color: CkColors.neutral0),
                                        SizedBox(width: 3),
                                        Text('Ver', style: TextStyle(fontSize: 9, color: CkColors.neutral0, fontWeight: FontWeight.w600)),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Center(
                        child: Text(
                          'Sin evidencia aún. Sube una foto.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),

                  const SizedBox(height: 24),

                  // Status action buttons
                  if (!task.isCompleted && !task.isCancelled) ...[
                    if (task.isPending)
                      _actionButton(
                        label: 'Iniciar tarea',
                        icon: HugeIcons.strokeRoundedPlay,
                        color: CkColors.info500,
                        onTap: () => _updateStatus('in_progress'),
                      ),
                    if (task.isInProgress) ...[
                      _actionButton(
                        label: 'Completar tarea',
                        icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                        color: CkColors.success500,
                        onTap: () => _updateStatus('completed'),
                      ),
                      const SizedBox(height: 8),
                      _actionButton(
                        label: 'Pausar',
                        icon: HugeIcons.strokeRoundedPauseCircle,
                        color: CkColors.warning500,
                        onTap: () => _updateStatus('pending'),
                        outlined: true,
                      ),
                    ],
                  ],

                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Helpers ──

  Widget _statusChip(String label, String status, String current, ThemeData theme) {
    final isActive = current == status;
    final color = status == 'pending'
        ? CkColors.warning500
        : (status == 'in_progress'
            ? CkColors.info500
            : CkColors.success500);

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? color.withValues(alpha: 0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isActive ? color : theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
              color: isActive ? color : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoBadge({
    required IconData icon,
    required String label,
    required Color color,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
        ],
      ),
    );
  }

  Widget _uploadButton({
    required ThemeData theme,
    required IconData icon,
    required String label,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: theme.colorScheme.primaryContainer.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: theme.colorScheme.primary.withValues(alpha: 0.2),
            style: BorderStyle.solid,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: theme.colorScheme.primary),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.primary,
            )),
          ],
        ),
      ),
    );
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    bool outlined = false,
  }) {
    if (outlined) {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _updatingStatus ? null : onTap,
          icon: Icon(icon, size: 16),
          label: Text(label),
          style: OutlinedButton.styleFrom(
            foregroundColor: color,
            minimumSize: const Size.fromHeight(46),
            side: BorderSide(color: color.withValues(alpha: 0.4)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: _updatingStatus ? null : onTap,
        icon: _updatingStatus
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: CkColors.neutral0))
            : Icon(icon, size: 16),
        label: Text(label),
        style: FilledButton.styleFrom(
          backgroundColor: color,
          minimumSize: const Size.fromHeight(46),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  TextStyle _sectionStyle(ThemeData theme) => TextStyle(fontFamily: 'GoogleSansFlex', 
    fontSize: 14,
    fontWeight: FontWeight.w700,
    color: theme.colorScheme.onSurface,
  );

  String _formatDate(DateTime date) {
    final months = ['Ene','Feb','Mar','Abr','May','Jun','Jul','Ago','Sep','Oct','Nov','Dic'];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  void _showPhotoDialog(BuildContext context, String url) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        child: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(url, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }

  void _showPhotoWithCaption(BuildContext context, String url, String caption) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(url, fit: BoxFit.contain),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: CkColors.neutral1000.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(HugeIcons.strokeRoundedMessage01,
                      size: 16, color: CkColors.white70),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      caption,
                      style: const TextStyle(
                        color: CkColors.neutral0,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context),
              style: TextButton.styleFrom(foregroundColor: CkColors.neutral0),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// Dialog de preview + comentario antes de subir evidencia
// ════════════════════════════════════════════════════════════════════════════

class _EvidencePreviewDialog extends StatefulWidget {
  final List<int> bytes;
  const _EvidencePreviewDialog({required this.bytes});

  @override
  State<_EvidencePreviewDialog> createState() => _EvidencePreviewDialogState();
}

class _EvidencePreviewDialogState extends State<_EvidencePreviewDialog> {
  final TextEditingController _captionCtrl = TextEditingController();

  @override
  void dispose() {
    _captionCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.all(16),
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Evidencia',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context, null),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: Image.memory(
                  Uint8List.fromList(widget.bytes),
                  fit: BoxFit.contain,
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _captionCtrl,
              maxLines: 3,
              minLines: 2,
              maxLength: 280,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Comentario (opcional)',
                hintText: 'Describe lo que muestra la foto…',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                prefixIcon: const Icon(HugeIcons.strokeRoundedMessage01),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, null),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () =>
                        Navigator.pop(context, _captionCtrl.text.trim()),
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(HugeIcons.strokeRoundedUpload04, size: 18),
                    label: const Text('Subir'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
