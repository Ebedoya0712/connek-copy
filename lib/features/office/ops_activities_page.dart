import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/page_top_clearance.dart';

import 'staff/providers/activity_feed_provider.dart';
import 'staff/providers/time_tracking_provider.dart';
import 'staff/providers/tasks_provider.dart';
import 'staff/providers/teams_provider.dart';
import 'staff/pages/staff_activity_feed_page.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

bool _isValidUrl(String? url) =>
    url != null &&
    url.isNotEmpty &&
    (url.startsWith('http://') || url.startsWith('https://'));

// ─────────────────────────────────────────────────────────────────────────────
// Entry point — wraps required providers.
// ─────────────────────────────────────────────────────────────────────────────
class OpsActivitiesPage extends StatelessWidget {
  final int businessId;
  final int employeeId;

  const OpsActivitiesPage({
    super.key,
    required this.businessId,
    required this.employeeId,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ActivityFeedProvider()),
        ChangeNotifierProvider(create: (_) => TimeTrackingProvider()),
        ChangeNotifierProvider(create: (_) => TasksProvider()),
        ChangeNotifierProvider(create: (_) => TeamsProvider()),
      ],
      child: _OpsActivitiesView(businessId: businessId, employeeId: employeeId),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Activities view — quick assign + activity feed.
// ─────────────────────────────────────────────────────────────────────────────
class _OpsActivitiesView extends StatefulWidget {
  final int businessId;
  final int employeeId;

  const _OpsActivitiesView({
    required this.businessId,
    required this.employeeId,
  });

  @override
  State<_OpsActivitiesView> createState() => _OpsActivitiesViewState();
}

class _OpsActivitiesViewState extends State<_OpsActivitiesView> {
  final _quickTitleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  List<Map<String, dynamic>> _employees = [];
  bool _loadingPeople = true;
  int? _selectedEmployeeId;
  bool _assigning = false;

  // Extra fields
  bool _showMore = false;
  String _priority = 'medium';
  DateTime? _dueDate;

  static const _priorities = [
    (key: 'low', label: 'Baja', color: CkColors.success500, emoji: '🟢'),
    (key: 'medium', label: 'Media', color: CkColors.warning500, emoji: '🟡'),
    (key: 'high', label: 'Alta', color: CkColors.error500, emoji: '🔴'),
    (key: 'urgent', label: 'Urgente', color: CkColors.secondary600, emoji: '🚨'),
  ];

  @override
  void initState() {
    super.initState();
    _loadPeople();
  }

  @override
  void dispose() {
    _quickTitleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPeople() async {
    try {
      final res = await Supabase.instance.client
          .from('employees')
          .select('id, name, image, status')
          .eq('business_id', widget.businessId)
          .eq('status', 'Activo')
          .order('name');
      if (mounted) {
        setState(() {
          _employees = List<Map<String, dynamic>>.from(res);
          _loadingPeople = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingPeople = false);
    }
  }

  Future<void> _quickAssign() async {
    final title = _quickTitleCtrl.text.trim();
    if (title.isEmpty) return;

    setState(() => _assigning = true);

    final provider = context.read<TasksProvider>();
    final task = await provider.createTask(
      businessId: widget.businessId,
      title: title,
      description: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
      priority: _priority,
      dueDate: _dueDate,
    );

    bool assignedOk = true;
    if (task != null && _selectedEmployeeId != null) {
      assignedOk = await provider.assignTask(task.id, _selectedEmployeeId!);
    }

    if (mounted) {
      setState(() {
        _assigning = false;
        _selectedEmployeeId = null;
        _quickTitleCtrl.clear();
        _descCtrl.clear();
        _priority = 'medium';
        _dueDate = null;
        _showMore = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            task == null
                ? 'Error al crear tarea'
                : (_selectedEmployeeId != null && !assignedOk)
                    ? (provider.error ?? 'Tarea creada pero no se pudo asignar')
                    : '✅ Tarea creada',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime(2030),
    );
    if (picked != null && mounted) setState(() => _dueDate = picked);
  }

  String _formatDueDate(DateTime d) {
    const months = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
                    'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];
    return '${d.day} ${months[d.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageTopSpacer(headerContentHeight: 205),

          // ── Quick assign card ────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        HugeIcons.strokeRoundedFlash,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Asignar tarea rápida',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => setState(() => _showMore = !_showMore),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: _showMore
                                ? theme.colorScheme.primary
                                    .withValues(alpha: 0.1)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Más opciones',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _showMore
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                _showMore
                                    ? HugeIcons.strokeRoundedArrowUp01
                                    : HugeIcons.strokeRoundedArrowDown01,
                                size: 14,
                                color: _showMore
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Title + assign button
                  Row(
                    children: [
                      Expanded(
                        child: AppInput.text(
                          controller: _quickTitleCtrl,
                          placeholder: 'Describe la tarea…',
                        ),
                      ),
                      const SizedBox(width: 8),
                      AppButton.primary(
                        text: 'Asignar',
                        icon: HugeIcons.strokeRoundedSent,
                        isLoading: _assigning,
                        onPressed: _assigning ? null : _quickAssign,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // ── Más opciones (expandible) ──────────────────────
                  if (_showMore) ...[
                    const SizedBox(height: 10),
                    // Descripción
                    TextField(
                      controller: _descCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'Descripción (opcional)…',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Prioridad
                    Row(
                      children: [
                        Text(
                          'Prioridad:',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: _priorities.map((p) {
                                final sel = _priority == p.key;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: GestureDetector(
                                    onTap: () =>
                                        setState(() => _priority = p.key),
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 150),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: sel
                                            ? p.color.withValues(alpha: 0.15)
                                            : theme.colorScheme
                                                .surfaceContainerHighest,
                                        borderRadius:
                                            BorderRadius.circular(20),
                                        border: Border.all(
                                          color: sel
                                              ? p.color
                                              : theme
                                                  .colorScheme.outlineVariant,
                                        ),
                                      ),
                                      child: Text(
                                        '${p.emoji} ${p.label}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: sel
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: sel
                                              ? p.color
                                              : theme.colorScheme
                                                  .onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Fecha límite
                    GestureDetector(
                      onTap: _pickDueDate,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: _dueDate != null
                              ? theme.colorScheme.primary.withValues(alpha: 0.08)
                              : theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _dueDate != null
                                ? theme.colorScheme.primary.withValues(alpha: 0.4)
                                : theme.colorScheme.outlineVariant,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              HugeIcons.strokeRoundedCalendar01,
                              size: 15,
                              color: _dueDate != null
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _dueDate != null
                                  ? 'Vence: ${_formatDueDate(_dueDate!)}'
                                  : 'Fecha límite (opcional)',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: _dueDate != null
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                color: _dueDate != null
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            if (_dueDate != null) ...[
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () =>
                                    setState(() => _dueDate = null),
                                child: Icon(
                                  HugeIcons.strokeRoundedCancel01,
                                  size: 14,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),

                  // Employee chips
                  if (_loadingPeople)
                    const SizedBox(height: 2, child: LinearProgressIndicator())
                  else if (_employees.isNotEmpty) ...[
                    Text(
                      'Para quién:',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _employees.map((emp) {
                          final id = (emp['id'] as num).toInt();
                          final name = (emp['name'] ?? '').toString();
                          final imageUrl = (emp['image'] ?? '').toString();
                          final initials = name.isNotEmpty
                              ? name.substring(0, 1).toUpperCase()
                              : '?';
                          final isSelected = _selectedEmployeeId == id;

                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: GestureDetector(
                              onTap: () => setState(() {
                                _selectedEmployeeId = isSelected ? null : id;
                              }),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                padding: const EdgeInsets.only(
                                  left: 4,
                                  right: 10,
                                  top: 4,
                                  bottom: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? theme.colorScheme.primary
                                      : theme
                                            .colorScheme
                                            .surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(50),
                                  border: Border.all(
                                    color: isSelected
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.outlineVariant,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CircleAvatar(
                                      radius: 12,
                                      backgroundImage: _isValidUrl(imageUrl)
                                          ? NetworkImage(imageUrl)
                                          : null,
                                      backgroundColor: isSelected
                                          ? theme.colorScheme.onPrimary
                                                .withValues(alpha: 0.3)
                                          : theme.colorScheme.primaryContainer,
                                      child: !_isValidUrl(imageUrl)
                                          ? Text(
                                              initials,
                                              style: TextStyle(
                                                fontSize: 9,
                                                fontWeight: FontWeight.w700,
                                                color: isSelected
                                                    ? theme.colorScheme.primary
                                                    : theme
                                                          .colorScheme
                                                          .onPrimaryContainer,
                                              ),
                                            )
                                          : null,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      name,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: isSelected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: isSelected
                                            ? theme.colorScheme.onPrimary
                                            : theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                      ),
                                    ),
                                    if (isSelected) ...[
                                      const SizedBox(width: 4),
                                      Icon(
                                        HugeIcons.strokeRoundedCheckmarkCircle01,
                                        size: 12,
                                        color: theme.colorScheme.onPrimary,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // ── Activity feed ────────────────────────────────────────────────
          Expanded(child: StaffActivityFeedPage(businessId: widget.businessId)),
        ],
      ),
    );
  }
}
