import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../features/sell/providers/business_employees_provider.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ── Providers ────────────────────────────────────────────────────────────────

final shiftTemplatesProvider = FutureProvider.autoDispose.family<List<Map<String, dynamic>>, int>((ref, businessId) async {
  final res = await Supabase.instance.client
      .from('shift_templates')
      .select('*, shift_assignments(employee_id, employees(id, name))')
      .eq('business_id', businessId)
      .order('start_time');
  return List<Map<String, dynamic>>.from(res);
});

// ── Page ─────────────────────────────────────────────────────────────────────

class ShiftManagementPage extends ConsumerWidget {
  const ShiftManagementPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final businessData = ref.watch(businessProvider).value;
    final businessId = businessData?.businessProfile?['id'] as int?;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (businessId == null) return const Center(child: CircularProgressIndicator());

    final templatesAsync = ref.watch(shiftTemplatesProvider(businessId));

    return Scaffold(
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral100,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text('Gestión de Turnos', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w800, fontSize: 20)),
        actions: [
          IconButton(
            icon: const Icon(HugeIcons.strokeRoundedAdd01),
            onPressed: () => _showCreateSheet(context, ref, businessId, isDark),
          ),
        ],
      ),
      body: templatesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Error: $e', style: const TextStyle(color: CkColors.error500)),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => ref.invalidate(shiftTemplatesProvider(businessId)),
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
        data: (templates) {
          if (templates.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72, height: 72,
                    decoration: BoxDecoration(
                      color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral100,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Icon(HugeIcons.strokeRoundedClock01, size: 32, color: isDark ? CkColors.white30 : CkColors.neutral400),
                  ),
                  const SizedBox(height: 16),
                  Text('No hay turnos creados', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w600, color: isDark ? CkColors.white54 : CkColors.neutral500)),
                  const SizedBox(height: 8),
                  Text('Crea turnos para organizar\nlos horarios de tu equipo', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: isDark ? CkColors.white38 : CkColors.neutral400)),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: () => _showCreateSheet(context, ref, businessId, isDark),
                    icon: const Icon(HugeIcons.strokeRoundedAdd01, size: 18),
                    label: const Text('Crear Turno'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CkColors.primary600,
                      foregroundColor: CkColors.neutral0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    ),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            itemCount: templates.length,
            itemBuilder: (ctx, i) => _ShiftCard(
              template: templates[i],
              isDark: isDark,
              onEdit: () => _showCreateSheet(context, ref, businessId, isDark, existing: templates[i]),
              onDelete: () => _deleteShift(ref, templates[i]['id'], businessId),
              onAssign: () => _showAssignSheet(context, ref, businessId, templates[i], isDark),
            ),
          );
        },
      ),
    );
  }

  void _showCreateSheet(BuildContext context, WidgetRef ref, int businessId, bool isDark, {Map<String, dynamic>? existing}) {
    final nameCtrl = TextEditingController(text: existing?['name'] ?? '');
    final colorCtrl = TextEditingController(text: existing?['color'] ?? '#3B82F6');
    TimeOfDay startTime = _parseTime(existing?['start_time'] ?? '09:00:00');
    TimeOfDay endTime = _parseTime(existing?['end_time'] ?? '17:00:00');
    List<int> selectedDays = existing?['days_of_week'] != null
        ? List<int>.from(existing!['days_of_week'])
        : [1, 2, 3, 4, 5];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: Container(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              decoration: BoxDecoration(color: bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: CkColors.neutral500.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(2)))),
                    const SizedBox(height: 20),
                    Text(existing != null ? 'Editar Turno' : 'Crear Turno', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 20, fontWeight: FontWeight.w800, color: isDark ? CkColors.neutral0 : CkColors.neutral1000)),
                    const SizedBox(height: 20),

                    // Name
                    TextField(
                      controller: nameCtrl,
                      style: TextStyle(color: isDark ? CkColors.neutral0 : CkColors.neutral1000),
                      decoration: InputDecoration(
                        labelText: 'Nombre del turno',
                        hintText: 'Ej: Turno Mañana',
                        filled: true,
                        fillColor: isDark ? CkBnk.bnk1 : CkColors.neutral100,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Time pickers
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () async {
                              final t = await showTimePicker(context: ctx, initialTime: startTime);
                              if (t != null) setSheetState(() => startTime = t);
                            },
                            child: _TimeBox(label: 'Inicio', time: startTime, isDark: isDark),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: GestureDetector(
                            onTap: () async {
                              final t = await showTimePicker(context: ctx, initialTime: endTime);
                              if (t != null) setSheetState(() => endTime = t);
                            },
                            child: _TimeBox(label: 'Fin', time: endTime, isDark: isDark),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Days of week
                    Text('Días', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w600, color: isDark ? CkColors.white70 : CkColors.black54)),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: List.generate(7, (i) {
                        final day = i + 1;
                        final labels = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
                        final selected = selectedDays.contains(day);
                        return GestureDetector(
                          onTap: () => setSheetState(() {
                            if (selected) { selectedDays.remove(day); } else { selectedDays.add(day); }
                          }),
                          child: Container(
                            width: 40, height: 40,
                            decoration: BoxDecoration(
                              color: selected ? CkColors.primary600 : (isDark ? CkBnk.bnk1 : CkColors.neutral200),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Center(
                              child: Text(labels[i], style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w700, color: selected ? CkColors.neutral0 : (isDark ? CkColors.white54 : CkColors.black54))),
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 24),

                    // Save button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () async {
                          if (nameCtrl.text.trim().isEmpty) return;
                          final data = {
                            'business_id': businessId,
                            'name': nameCtrl.text.trim(),
                            'start_time': '${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}',
                            'end_time': '${endTime.hour.toString().padLeft(2, '0')}:${endTime.minute.toString().padLeft(2, '0')}',
                            'color': colorCtrl.text.trim(),
                            'days_of_week': selectedDays..sort(),
                          };
                          try {
                            if (existing != null) {
                              await Supabase.instance.client.from('shift_templates').update(data).eq('id', existing['id']);
                            } else {
                              await Supabase.instance.client.from('shift_templates').insert(data);
                            }
                            ref.invalidate(shiftTemplatesProvider(businessId));
                            if (ctx.mounted) Navigator.pop(ctx);
                          } catch (e) {
                            if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('Error: $e')));
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CkColors.primary600,
                          foregroundColor: CkColors.neutral0,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: Text(existing != null ? 'Guardar Cambios' : 'Crear Turno', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700, fontSize: 16)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showAssignSheet(BuildContext context, WidgetRef ref, int businessId, Map<String, dynamic> template, bool isDark) {
    final employeesAsync = ref.read(businessEmployeesProvider(businessId));
    final currentAssignments = (template['shift_assignments'] as List?)
        ?.map((a) => a['employee_id'] as int)
        .toSet() ?? {};

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final assigned = Set<int>.from(currentAssignments);
            final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;

            return Container(
              height: MediaQuery.of(ctx).size.height * 0.65,
              decoration: BoxDecoration(color: bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Container(width: 40, height: 4, decoration: BoxDecoration(color: CkColors.neutral500.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(2))),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Expanded(child: Text('Asignar a ${template['name']}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 18, fontWeight: FontWeight.w700, color: isDark ? CkColors.neutral0 : CkColors.neutral1000))),
                        TextButton(
                          onPressed: () async {
                            try {
                              // Delete all existing, re-insert selected
                              await Supabase.instance.client.from('shift_assignments').delete().eq('shift_template_id', template['id']);
                              if (assigned.isNotEmpty) {
                                await Supabase.instance.client.from('shift_assignments').insert(
                                  assigned.map((eid) => {'shift_template_id': template['id'], 'employee_id': eid}).toList(),
                                );
                              }
                              ref.invalidate(shiftTemplatesProvider(businessId));
                              if (ctx.mounted) Navigator.pop(ctx);
                            } catch (e) {
                              if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('Error: $e')));
                            }
                          },
                          child: const Text('Guardar', style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: employeesAsync.when(
                      loading: () => const Center(child: CircularProgressIndicator()),
                      error: (e, _) => Center(child: Text('Error: $e')),
                      data: (employees) {
                        if (employees.isEmpty) return Center(child: Text('No hay empleados', style: TextStyle(color: CkColors.neutral500)));
                        return ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: employees.length,
                          itemBuilder: (_, i) {
                            final emp = employees[i];
                            final empId = emp['id'] as int;
                            final isAssigned = assigned.contains(empId);
                            return CheckboxListTile(
                              value: isAssigned,
                              onChanged: (v) => setSheetState(() {
                                if (v == true) { assigned.add(empId); } else { assigned.remove(empId); }
                              }),
                              title: Text(emp['name'] ?? 'Empleado', style: TextStyle(color: isDark ? CkColors.neutral0 : CkColors.neutral1000, fontWeight: FontWeight.w600)),
                              subtitle: Text(emp['role'] ?? '', style: TextStyle(color: isDark ? CkColors.white54 : CkColors.neutral500, fontSize: 12)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              activeColor: CkColors.primary600,
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _deleteShift(WidgetRef ref, int shiftId, int businessId) async {
    try {
      await Supabase.instance.client.from('shift_templates').delete().eq('id', shiftId);
      ref.invalidate(shiftTemplatesProvider(businessId));
    } catch (_) {}
  }

  TimeOfDay _parseTime(String time) {
    final parts = time.split(':');
    return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
  }
}

// ── Shift Card ───────────────────────────────────────────────────────────────

class _ShiftCard extends StatelessWidget {
  final Map<String, dynamic> template;
  final bool isDark;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onAssign;

  const _ShiftCard({required this.template, required this.isDark, required this.onEdit, required this.onDelete, required this.onAssign});

  @override
  Widget build(BuildContext context) {
    final name = template['name'] as String? ?? 'Turno';
    final startTime = template['start_time'] as String? ?? '09:00';
    final endTime = template['end_time'] as String? ?? '17:00';
    final colorHex = template['color'] as String? ?? '#3B82F6';
    final color = Color(int.parse(colorHex.replaceFirst('#', '0xFF')));
    final days = (template['days_of_week'] as List?)?.cast<int>() ?? [];
    final assignments = (template['shift_assignments'] as List?) ?? [];
    final dayLabels = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: isDark ? CkColors.neutral0.withValues(alpha: 0.07) : CkColors.neutral1000.withValues(alpha: 0.05)),
      ),
      child: Column(
        children: [
          // Color stripe
          Container(
            height: 4,
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36, height: 36,
                      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                      child: Icon(HugeIcons.strokeRoundedClock01, size: 18, color: color),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w700, color: isDark ? CkColors.neutral0 : CkColors.neutral800)),
                          Text('${startTime.substring(0, 5)} - ${endTime.substring(0, 5)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: isDark ? CkColors.white54 : CkColors.neutral500)),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: Icon(HugeIcons.strokeRoundedMoreVertical, color: isDark ? CkColors.white54 : CkColors.neutral500),
                      onSelected: (v) {
                        if (v == 'edit') onEdit();
                        if (v == 'assign') onAssign();
                        if (v == 'delete') onDelete();
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 'edit', child: Text('Editar')),
                        const PopupMenuItem(value: 'assign', child: Text('Asignar empleados')),
                        const PopupMenuItem(value: 'delete', child: Text('Eliminar', style: TextStyle(color: CkColors.error500))),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Days
                Row(
                  children: List.generate(7, (i) {
                    final active = days.contains(i + 1);
                    return Container(
                      width: 30, height: 30,
                      margin: EdgeInsets.only(right: i < 6 ? 6 : 0),
                      decoration: BoxDecoration(
                        color: active ? color.withValues(alpha: 0.15) : (isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral100),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(dayLabels[i], style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700, color: active ? color : (isDark ? CkColors.white30 : CkColors.neutral400))),
                      ),
                    );
                  }),
                ),
                if (assignments.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: assignments.map((a) {
                      final empName = a['employees']?['name'] as String? ?? 'Empleado';
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(empName, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600, color: isDark ? CkColors.white70 : CkColors.neutral600)),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Time Box ─────────────────────────────────────────────────────────────────

class _TimeBox extends StatelessWidget {
  final String label;
  final TimeOfDay time;
  final bool isDark;

  const _TimeBox({required this.label, required this.time, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: isDark ? CkColors.white54 : CkColors.neutral500)),
          const SizedBox(height: 4),
          Text(
            '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 22, fontWeight: FontWeight.w800, color: isDark ? CkColors.neutral0 : CkColors.neutral1000),
          ),
        ],
      ),
    );
  }
}
