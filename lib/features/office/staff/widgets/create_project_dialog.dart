import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:provider/provider.dart';
import '../providers/projects_provider.dart';
import '../models/project_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class CreateProjectDialog extends StatefulWidget {
  final int businessId;
  final int? createdBy;
  final void Function(ProjectModel)? onCreated;

  const CreateProjectDialog({
    super.key,
    required this.businessId,
    this.createdBy,
    this.onCreated,
  });

  @override
  State<CreateProjectDialog> createState() => _CreateProjectDialogState();
}

class _CreateProjectDialogState extends State<CreateProjectDialog> {
  int _step = 0;
  bool _creating = false;

  // Step 1
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String _priority = 'medium';

  // Step 2
  DateTime? _startDate;
  DateTime? _endDate;
  final _fundAmountCtrl = TextEditingController();
  String _fundingSource = 'estimated'; // 'wallet' | 'estimated'

  // Step 3 — initial columns
  final List<_ColDraft> _columns = [
    _ColDraft(name: 'Por hacer', color: '#6B7280'),
    _ColDraft(name: 'En progreso', color: '#6B4EFF'),
    _ColDraft(name: 'Completado', color: '#22C55E'),
  ];
  final _newColCtrl = TextEditingController();

  @override
  void dispose() {
    try {
      _nameCtrl.dispose();
      _descCtrl.dispose();
      _fundAmountCtrl.dispose();
      _newColCtrl.dispose();
    } catch (_) {
      // Web hot reload can leave stale state objects with missing controller refs.
    }
    super.dispose();
  }

  bool get _step1Valid => _nameCtrl.text.trim().isNotEmpty;

  Future<void> _submit() async {
    if (_creating) return;
    setState(() => _creating = true);
    final provider = context.read<ProjectsProvider>();
    final data = <String, dynamic>{
      'business_id': widget.businessId,
      'name': _nameCtrl.text.trim(),
      'priority': _priority,
    };
    if (_descCtrl.text.isNotEmpty) data['description'] = _descCtrl.text.trim();
    if (_startDate != null) {
      data['start_date'] = _startDate!.toIso8601String().substring(0, 10);
    }
    if (_endDate != null) {
      data['end_date'] = _endDate!.toIso8601String().substring(0, 10);
    }
    final amount =
        int.tryParse(_fundAmountCtrl.text.replaceAll(',', '').replaceAll('.', ''));
    if (amount != null && amount > 0) {
      data['budget_cents'] = amount * 100;
      data['funding_source'] = _fundingSource;
      if (_fundingSource == 'wallet') {
        data['wallet_fund_cents'] = amount * 100;
      } else {
        data['estimated_fund_cents'] = amount * 100;
      }
    }
    if (widget.createdBy != null) data['created_by'] = widget.createdBy;

    final project = await provider.createProject(data);
    if (project != null) {
      // Create columns
      for (int i = 0; i < _columns.length; i++) {
        await provider.createColumn(project.id, {
          'name': _columns[i].name,
          'color': _columns[i].color,
          'order_index': i,
        });
      }
      if (mounted) {
        Navigator.pop(context);
        widget.onCreated?.call(project);
      }
    } else {
      setState(() => _creating = false);
      if (mounted) {
        final msg = provider.error ?? 'Error al crear proyecto';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: CkColors.error500),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.all(20),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Step indicator
            Row(
              children: List.generate(3, (i) {
                final active = i == _step;
                final done = i < _step;
                return Expanded(
                  child: Container(
                    margin: EdgeInsets.only(right: i < 2 ? 4 : 0),
                    height: 4,
                    decoration: BoxDecoration(
                      color: done || active
                          ? CkColors.primary500
                          : theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 16),
            Text(
              ['Nuevo Proyecto', 'Fechas y Fondos', 'Columnas Kanban'][_step],
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: [_buildStep1(), _buildStep2(), _buildStep3()][_step],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                if (_step > 0)
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          _creating ? null : () => setState(() => _step--),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Atrás'),
                    ),
                  ),
                if (_step > 0) const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _creating
                        ? null
                        : _step < 2
                            ? (_step1Valid
                                ? () => setState(() => _step++)
                                : null)
                            : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: CkColors.primary500,
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: _creating
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                color: CkColors.neutral0, strokeWidth: 2))
                        : Text(_step < 2 ? 'Siguiente' : 'Crear Proyecto',
                            style: const TextStyle(
                                fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep1() {
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey(0),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _nameCtrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Nombre del proyecto *',
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _descCtrl,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: 'Descripción (opcional)',
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 12),
        Text('Prioridad',
            style: theme.textTheme.labelMedium
                ?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final e in {
              'low': 'Baja',
              'medium': 'Media',
              'high': 'Alta'
            }.entries)
              Expanded(
                child: Builder(builder: (context) {
                  final sel = _priority == e.key;
                  final color = e.key == 'high'
                      ? CkColors.error500
                      : e.key == 'low'
                          ? CkColors.success500
                          : CkColors.warning500;
                  return GestureDetector(
                    onTap: () => setState(() => _priority = e.key),
                    child: Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color:
                            sel ? color.withAlpha(30) : Colors.transparent,
                        border: Border.all(
                            color: sel
                                ? color
                                : theme.colorScheme.outlineVariant),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(e.value,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: sel ? color : null)),
                      ),
                    ),
                  );
                }),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildStep2() {
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey(1),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _datePicker('Inicio', _startDate, (d) {
              setState(() => _startDate = d);
            })),
            const SizedBox(width: 12),
            Expanded(child: _datePicker('Fin', _endDate, (d) {
              setState(() => _endDate = d);
            })),
          ],
        ),
        const SizedBox(height: 12),
        Text('Origen de fondos',
            style: theme.textTheme.labelMedium
                ?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: _FundingOptionChip(
                label: 'Billetera empresario',
                icon: HugeIcons.strokeRoundedWallet01,
                selected: _fundingSource == 'wallet',
                color: CkColors.info500,
                onTap: () => setState(() => _fundingSource = 'wallet'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _FundingOptionChip(
                label: 'Fondo estimado',
                icon: HugeIcons.strokeRoundedCalculator,
                selected: _fundingSource == 'estimated',
                color: CkColors.primary500,
                onTap: () => setState(() => _fundingSource = 'estimated'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _fundAmountCtrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: _fundingSource == 'wallet'
              ? 'Monto desde billetera (\$)'
              : 'Fondo estimado (\$)',
            prefixText: '\$ ',
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _fundingSource == 'wallet'
              ? 'Este monto se registrara como fondo proveniente de billetera.'
              : 'Este monto se registrara como fondo estimado inicial.',
          style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _datePicker(
      String label, DateTime? value, void Function(DateTime) onPick) {
    return GestureDetector(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: value ?? DateTime.now(),
          firstDate: DateTime(2020),
          lastDate: DateTime(2040),
        );
        if (picked != null) onPick(picked);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            const Icon(HugeIcons.strokeRoundedCalendar01, size: 16),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                value != null
                    ? value.toIso8601String().substring(0, 10)
                    : label,
                style: TextStyle(
                  fontSize: 13,
                  color: value != null
                      ? null
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep3() {
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey(2),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Arrastra para reordenar. Toca para editar.',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 10),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          onReorder: (oldIdx, newIdx) {
            setState(() {
              if (newIdx > oldIdx) newIdx--;
              final item = _columns.removeAt(oldIdx);
              _columns.insert(newIdx, item);
            });
          },
          children: _columns
              .asMap()
              .entries
              .map((entry) => _ColChip(
                    key: ValueKey(entry.key),
                    col: entry.value,
                    onDelete: _columns.length > 1
                        ? () => setState(() => _columns.removeAt(entry.key))
                        : null,
                    onEdit: (newName) => setState(
                        () => _columns[entry.key] =
                            _ColDraft(name: newName, color: entry.value.color)),
                  ))
              .toList(),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _newColCtrl,
                decoration: InputDecoration(
                  hintText: 'Nueva columna...',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                  contentPadding: const EdgeInsets.all(10),
                  isDense: true,
                ),
                onSubmitted: (v) {
                  if (v.trim().isNotEmpty) {
                    setState(() {
                      _columns.add(_ColDraft(name: v.trim()));
                      _newColCtrl.clear();
                    });
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: () {
                final v = _newColCtrl.text.trim();
                if (v.isNotEmpty) {
                  setState(() {
                    _columns.add(_ColDraft(name: v));
                    _newColCtrl.clear();
                  });
                }
              },
              icon: const Icon(HugeIcons.strokeRoundedAdd01, size: 18),
              style: IconButton.styleFrom(
                  backgroundColor: CkColors.primary500,
                  foregroundColor: CkColors.neutral0),
            ),
          ],
        ),
      ],
    );
  }
}

class _ColDraft {
  String name;
  String color;
  _ColDraft({required this.name, this.color = '#6B7280'});
}

class _FundingOptionChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _FundingOptionChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.10) : Colors.transparent,
          border: Border.all(
            color: selected ? color : theme.colorScheme.outlineVariant,
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(icon, size: 15, color: selected ? color : theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: selected ? color : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ColChip extends StatelessWidget {
  final _ColDraft col;
  final VoidCallback? onDelete;
  final void Function(String) onEdit;

  const _ColChip({
    super.key,
    required this.col,
    this.onDelete,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: ListTile(
        dense: true,
        leading: const Icon(HugeIcons.strokeRoundedMoreHorizontal, size: 20),
        title: Text(col.name, style: const TextStyle(fontSize: 14)),
        trailing: onDelete != null
            ? IconButton(
                icon: const Icon(HugeIcons.strokeRoundedCancel01, size: 16),
                onPressed: onDelete,
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
              )
            : null,
        onTap: () async {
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
          if (result != null && result.trim().isNotEmpty) {
            onEdit(result.trim());
          }
        },
      ),
    );
  }
}
