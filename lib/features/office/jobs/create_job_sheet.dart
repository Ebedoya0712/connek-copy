import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'package:connek_frontend/core/ui/componentes/widgets/file_upload_widget.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/network/api_client.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/app_dialog.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';

import 'models/job_model.dart';
import 'providers/jobs_provider.dart';
import '../providers/office_staff_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class CreateJobSheet extends ConsumerStatefulWidget {
  final String? initialDescription;
  final List<String> initialFileUrls;
  /// If provided, the sheet opens in edit mode pre-filled with this job.
  final Job? job;
  /// Pre-asigna a un empleado específico al abrir el sheet en modo
  /// creación. Útil cuando un empleado crea su propia tarea desde su
  /// dashboard: la tarea queda asignada a sí mismo por defecto, y puede
  /// re-asignarla a otro miembro del equipo si quiere.
  final int? preAssignedEmployeeId;
  final String? preAssignedEmployeeName;
  /// Forzar el business al que pertenece la tarea. Se usa cuando el
  /// caller está en modo empleado (donde `activeBusinessProvider`
  /// devuelve null porque solo refleja business OWNED). Si no se pasa,
  /// el sheet resuelve el business desde el accountsProvider.
  final int? businessIdOverride;

  const CreateJobSheet({
    super.key,
    this.initialDescription,
    this.initialFileUrls = const [],
    this.job,
    this.preAssignedEmployeeId,
    this.preAssignedEmployeeName,
    this.businessIdOverride,
  });

  @override
  ConsumerState<CreateJobSheet> createState() => _CreateJobSheetState();
}

class _CreateJobSheetState extends ConsumerState<CreateJobSheet> {
  final _nameCtrl = TextEditingController();
  late final TextEditingController _descCtrl;
  int? _selectedEmployeeId;
  String? _selectedEmployeeName;
  DateTime? _dueDate;
  List<PickedFileData> _pickedFiles = [];
  bool _submitting = false;

  bool get _isEditing => widget.job != null;

  @override
  void initState() {
    super.initState();
    final job = widget.job;
    if (job != null) {
      _nameCtrl.text = job.name;
      _descCtrl = TextEditingController(text: job.description);
      _dueDate = job.dueDate;
    } else {
      _descCtrl = TextEditingController(text: widget.initialDescription ?? '');
      // Pre-asignar empleado en modo creación si viene del dashboard de
      // empleado (auto-asigna al creador).
      if (widget.preAssignedEmployeeId != null) {
        _selectedEmployeeId = widget.preAssignedEmployeeId;
        _selectedEmployeeName = widget.preAssignedEmployeeName;
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _nameCtrl.text.trim();
    if (title.isEmpty) return;
    if (_submitting) return;
    setState(() => _submitting = true);

    try {
      if (_isEditing) {
        await _submitEdit(title);
      } else {
        await _submitCreate(title);
      }
    } catch (e) {
      if (!mounted) return;
      showAppDialog(
        context: context,
        title: 'Error',
        description: e.toString(),
        icon: HugeIcons.strokeRoundedAlert01,
        destructive: true,
      );
      setState(() => _submitting = false);
    }
  }

  Future<void> _submitEdit(String title) async {
    final desc = _descCtrl.text.trim();
    final ok = await ref.read(jobsProvider.notifier).updateJob(
      widget.job!.id,
      title: title,
      description: desc,
      dueDate: _dueDate,
      staffId: _selectedEmployeeId,
      staffName: _selectedEmployeeName,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      if (context.mounted) {
        showAppDialog(
          context: context,
          title: 'Job Updated',
          description: 'The job "$title" has been updated.',
          icon: HugeIcons.strokeRoundedCheckmarkCircle01,
        );
      }
    } else {
      showAppDialog(
        context: context,
        title: 'Error',
        description: 'Could not update the job. Please try again.',
        icon: HugeIcons.strokeRoundedAlert01,
        destructive: true,
      );
      setState(() => _submitting = false);
    }
  }

  Future<void> _submitCreate(String title) async {
    // Resolución del businessId en orden de prioridad:
    //   1) override explícito que pasó el caller (modo empleado)
    //   2) activeBusinessProvider (modo dueño)
    //   3) accountsProvider.businessId (cualquier modo con business
    //      vinculado, incluyendo staff donde activeBusinessProvider es null)
    int? businessId = widget.businessIdOverride;
    businessId ??= ref.read(activeBusinessProvider)?.id;
    businessId ??= ref.read(accountsProvider).valueOrNull?.businessId;

    if (businessId == null) {
      if (mounted) {
        showAppDialog(
          context: context,
          title: 'Error',
          description: 'Could not resolve your business profile.',
          icon: HugeIcons.strokeRoundedAlert01,
          destructive: true,
        );
        setState(() => _submitting = false);
      }
      return;
    }

    final api = ref.read(apiClientProvider);
    final desc = _descCtrl.text.trim();

    final fields = <String, dynamic>{
      'business_id': businessId,
      'title': title,
      'created_by': ref.read(clientIdProvider),
      'status': 'pending',
      'priority': 'medium',
    };

    if (desc.isNotEmpty) fields['description'] = desc;
    if (_dueDate != null) {
      fields['due_date'] = _dueDate!.toIso8601String().split('T').first;
    }
    // NOTA: el endpoint POST /tasks no acepta `staff_id`. La asignación
    // se hace después en POST /tasks/{id}/assign (ver más abajo). Antes
    // se enviaba aquí y silenciosamente se ignoraba: la tarea se creaba
    // sin asignar al empleado y por eso ni el dueño ni el empleado
    // veían a quién pertenecía.

    // Build multipart files: newly picked files + pre-filled URLs downloaded as bytes
    final multipartFiles = <http.MultipartFile>[];

    for (final f in _pickedFiles) {
      multipartFiles.add(
        http.MultipartFile.fromBytes('files', f.bytes, filename: f.name),
      );
    }

    for (final url in widget.initialFileUrls) {
      try {
        final res = await http.get(Uri.parse(url));
        if (res.statusCode == 200) {
          final filename = Uri.parse(url).pathSegments.last;
          multipartFiles.add(
            http.MultipartFile.fromBytes('files', res.bodyBytes, filename: filename),
          );
        }
      } catch (_) {}
    }

    final response = await api.postForm(
      '/tasks',
      fields: fields,
      files: multipartFiles.isEmpty ? null : multipartFiles,
    );

    if (!mounted) return;

    final success = response != null && response['success'] == true;

    if (success) {
      final data = response['data'];
      final newTaskId = data is Map ? (data['id'] as num?)?.toInt() : null;

      // Si el dueño/empleado eligió un empleado, asignar la tarea
      // mediante el endpoint dedicado (la tabla tasks no guarda
      // staff_id; las asignaciones viven en task_assignments).
      if (newTaskId != null && _selectedEmployeeId != null) {
        try {
          await api.postForm(
            '/tasks/$newTaskId/assign',
            fields: {
              'employee_id': _selectedEmployeeId,
              if (ref.read(clientIdProvider) != null)
                'assigned_by': ref.read(clientIdProvider),
            },
          );
        } catch (e) {
          // No bloqueamos la creación del job si la asignación falla.
          // El usuario puede asignarlo después desde el detalle.
          debugPrint('CreateJobSheet: post-create assign failed: $e');
        }
      }

      // Refrescar la lista para que la tarea recién creada (con sus
      // asignaciones reales) aparezca en jobs/tareas. Antes solo
      // hacíamos `addJob` con datos parciales y la lista quedaba
      // desincronizada del backend hasta el siguiente refresh manual.
      ref.invalidate(jobsProvider);

      if (!mounted) return;
      Navigator.of(context).pop();
      if (!mounted) return;
      showAppDialog(
        context: context,
        title: 'Job Created',
        description: 'The job "$title" has been created successfully.',
        icon: HugeIcons.strokeRoundedCheckmarkCircle01,
      );
    } else {
      final errorMsg = response?['error']?.toString() ?? 'Unknown error occurred.';
      showAppDialog(
        context: context,
        title: 'Error',
        description: errorMsg,
        icon: HugeIcons.strokeRoundedAlert01,
        destructive: true,
      );
      setState(() => _submitting = false);
    }
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = AppColors.scaffold(context);
    final textColor = AppColors.primary(context);
    final mutedColor = AppColors.muted(context);
    final staffAsync = ref.watch(officeStaffProvider);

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
                      HugeIcons.strokeRoundedCancel01,
                      size: 20,
                      color: mutedColor,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Text(
                  _isEditing ? 'Edit Job' : 'Create Job',
                  style: TextStyle(
                    fontSize: AppTypography.textLg,
                    fontWeight: AppTypography.semibold,
                    color: textColor,
                  ),
                ),
              ],
            ),
          ),

          // ── Form ──
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Name
                  _FieldLabel(label: 'Job Name *', isDark: isDark),
                  const SizedBox(height: 8),
                  _StyledTextField(
                    controller: _nameCtrl,
                    hint: 'e.g. Kitchen Renovation',
                    isDark: isDark,
                  ),

                  const SizedBox(height: 20),

                  // Description
                  _FieldLabel(label: 'Description', isDark: isDark),
                  const SizedBox(height: 8),
                  _StyledTextField(
                    controller: _descCtrl,
                    hint: 'Describe the job...',
                    isDark: isDark,
                    maxLines: 3,
                  ),

                  const SizedBox(height: 20),

                  // Due date
                  _FieldLabel(label: 'Due Date', isDark: isDark),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: _pickDueDate,
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: isDark
                            ? CkColors.neutral0.withValues(alpha: 0.06)
                            : CkColors.neutral1000.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.08)
                              : CkColors.neutral1000.withValues(alpha: 0.07),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            HugeIcons.strokeRoundedCalendar03,
                            size: 18,
                            color: mutedColor,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            _dueDate != null
                                ? '${_dueDate!.month}/${_dueDate!.day}/${_dueDate!.year}'
                                : 'Select date...',
                            style: TextStyle(
                              fontSize: 13,
                              color: _dueDate != null
                                  ? textColor
                                  : CkColors.neutral500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Employee
                  _FieldLabel(label: 'Assign Employee', isDark: isDark),
                  const SizedBox(height: 8),
                  staffAsync.when(
                    loading: () => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: mutedColor,
                        ),
                      ),
                    ),
                    error: (e, _) => Text(
                      'Could not load staff.',
                      style: TextStyle(fontSize: 12, color: CkColors.neutral500),
                    ),
                    data: (staff) => staff.isEmpty
                        ? Text(
                            'No staff found.',
                            style: TextStyle(
                              fontSize: 12,
                              color: CkColors.neutral500,
                            ),
                          )
                        : Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: staff.map((emp) {
                              final empId = (emp['id'] as num).toInt();
                              final empName = (emp['name'] ?? 'Employee')
                                  .toString();
                              final isSelected = _selectedEmployeeId == empId;
                              return GestureDetector(
                                onTap: () => setState(() {
                                  if (isSelected) {
                                    _selectedEmployeeId = null;
                                    _selectedEmployeeName = null;
                                  } else {
                                    _selectedEmployeeId = empId;
                                    _selectedEmployeeName = empName;
                                  }
                                }),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: isSelected
                                        ? const LinearGradient(
                                            colors: [CkColors.primary500, CkColors.primary700],
                                          )
                                        : null,
                                    color: isSelected
                                        ? null
                                        : (isDark
                                              ? CkColors.neutral0.withValues(
                                                  alpha: 0.06,
                                                )
                                              : CkColors.neutral1000.withValues(
                                                  alpha: 0.04,
                                                )),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: isSelected
                                          ? Colors.transparent
                                          : (isDark
                                                ? CkColors.neutral0.withValues(
                                                    alpha: 0.1,
                                                  )
                                                : CkColors.neutral1000.withValues(
                                                    alpha: 0.08,
                                                  )),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        isSelected
                                            ? HugeIcons
                                                  .strokeRoundedCheckmarkCircle01
                                            : HugeIcons.strokeRoundedUser,
                                        size: 14,
                                        color: isSelected
                                            ? CkColors.neutral0
                                            : mutedColor,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        empName,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: isSelected
                                              ? CkColors.neutral0
                                              : (isDark
                                                    ? CkColors.white70
                                                    : CkColors.black87),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                  ),

                  const SizedBox(height: 20),

                  // Files
                  _FieldLabel(label: 'Attachments', isDark: isDark),
                  const SizedBox(height: 8),
                  FileUploadWidget(
                    mediaOnly: false,
                    maxFiles: 5,
                    maxFileSizeMB: 10,
                    bucket: 'business',
                    pathPrefix: 'tasks/pending',
                    autoUpload: false,
                    initialUrls: widget.initialFileUrls,
                    onChanged: (files) => setState(() => _pickedFiles = files),
                  ),

                  const SizedBox(height: 32),

                  // ── Submit button ──
                  GestureDetector(
                    onTap: _submitting ? null : _submit,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: double.infinity,
                      height: 52,
                      decoration: BoxDecoration(
                        gradient: _submitting
                            ? null
                            : const LinearGradient(
                                colors: [CkColors.primary500, CkColors.primary700],
                              ),
                        color: _submitting
                            ? (isDark
                                  ? CkColors.neutral0.withValues(alpha: 0.1)
                                  : CkColors.neutral1000.withValues(alpha: 0.08))
                            : null,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: _submitting
                            ? []
                            : [
                                BoxShadow(
                                  color: CkColors.primary500.withValues(alpha: 0.3),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (_submitting)
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: mutedColor,
                              ),
                            )
                          else ...[
                            Icon(
                              _isEditing
                                  ? HugeIcons.strokeRoundedPencilEdit01
                                  : HugeIcons.strokeRoundedBriefcase01,
                              size: 18,
                              color: CkColors.neutral0,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _isEditing ? 'Save Changes' : 'Create Job',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: CkColors.neutral0,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── HELPERS ────────────────────────────────────────────────────────────────

class _FieldLabel extends StatelessWidget {
  final String label;
  final bool isDark;

  const _FieldLabel({required this.label, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: isDark ? CkColors.white70 : CkColors.black87,
      ),
    );
  }
}

class _StyledTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final bool isDark;
  final int maxLines;

  const _StyledTextField({
    required this.controller,
    required this.hint,
    required this.isDark,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.06)
            : CkColors.neutral1000.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.08)
              : CkColors.neutral1000.withValues(alpha: 0.07),
        ),
      ),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(fontSize: 13, color: CkColors.neutral500),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 13,
          ),
        ),
      ),
    );
  }
}
