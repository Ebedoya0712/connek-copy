import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import '../../../providers/agenda_provider.dart';
import '../../../services/agenda_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Sheet that lets the owner create (or edit) a time block.
///
/// Block types:
///   personal           — one-off personal thing
///   meeting            — internal meeting
///   vacation           — day/days off (usually all-day)
///   schedule_override  — temporary schedule change
class CreateBlockSheet extends ConsumerStatefulWidget {
  final int businessId;
  final DateTime initialStart;
  final Map<String, dynamic>? existing; // if editing

  const CreateBlockSheet({
    super.key,
    required this.businessId,
    required this.initialStart,
    this.existing,
  });

  static Future<void> show(
    BuildContext context, {
    required int businessId,
    required DateTime initialStart,
    Map<String, dynamic>? existing,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CreateBlockSheet(
        businessId: businessId,
        initialStart: initialStart,
        existing: existing,
      ),
    );
  }

  @override
  ConsumerState<CreateBlockSheet> createState() => _CreateBlockSheetState();
}

class _CreateBlockSheetState extends ConsumerState<CreateBlockSheet> {
  late TextEditingController _titleCtrl;
  late TextEditingController _descCtrl;
  late DateTime _start;
  late DateTime _end;
  bool _allDay = false;
  String _type = 'personal';
  bool _recurring = false;
  final Set<int> _daysOfWeek = {}; // ISO 1-7
  DateTime? _recurUntil;
  bool _saving = false;

  static const _types = [
    ('personal', 'Personal', HugeIcons.strokeRoundedUser, CkColors.primary500),
    ('meeting', 'Reunión', HugeIcons.strokeRoundedUserGroup, CkColors.success500),
    ('vacation', 'Vacaciones', HugeIcons.strokeRoundedBeach, CkColors.warning500),
    ('schedule_override', 'Cambio horario', HugeIcons.strokeRoundedClock01, CkColors.error500),
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: (e?['title'] ?? '').toString());
    _descCtrl = TextEditingController(text: (e?['description'] ?? '').toString());

    if (e != null) {
      _start = DateTime.parse(e['start_time'].toString()).toLocal();
      _end = DateTime.parse(e['end_time'].toString()).toLocal();
      _allDay = e['all_day'] == true;
      _type = (e['block_type'] ?? 'personal').toString();
      _recurring = e['recurrence'] != null;
      if (e['recurrence_days'] is List) {
        _daysOfWeek.addAll(List<int>.from(e['recurrence_days'] as List));
      }
      if (e['recurrence_until'] != null) {
        _recurUntil = DateTime.parse(e['recurrence_until'].toString()).toLocal();
      }
    } else {
      _start = widget.initialStart;
      _end = widget.initialStart.add(const Duration(hours: 1));
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, ctrl) => Container(
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: CkColors.neutral400,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView(
                controller: ctrl,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: [
                  Text(
                    widget.existing == null ? 'Nuevo bloqueo' : 'Editar bloqueo',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: isDark ? CkColors.neutral0 : CkColors.black87,
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Title
                  _Label(text: 'Título *', isDark: isDark),
                  const SizedBox(height: 6),
                  _textField(isDark, _titleCtrl, 'Ej: Almuerzo con equipo'),
                  const SizedBox(height: 16),

                  // Type chips
                  _Label(text: 'Tipo', isDark: isDark),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _types.map((tup) {
                      final (val, lbl, icon, color) = tup;
                      final active = _type == val;
                      return GestureDetector(
                        onTap: () => setState(() => _type = val),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: active
                                ? color.withValues(alpha: 0.18)
                                : (isDark ? CkColors.white12 : CkColors.neutral100),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: active
                                  ? color.withValues(alpha: 0.45)
                                  : Colors.transparent,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(icon, size: 14, color: active ? color : CkColors.neutral600),
                              const SizedBox(width: 6),
                              Text(
                                lbl,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: active
                                      ? color
                                      : (isDark ? CkColors.white70 : CkColors.neutral700),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),

                  // All-day toggle
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Todo el día',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: isDark ? CkColors.neutral0 : CkColors.black87,
                          ),
                        ),
                      ),
                      Switch.adaptive(
                        value: _allDay,
                        activeColor: CkColors.primary500,
                        onChanged: (v) => setState(() => _allDay = v),
                      ),
                    ],
                  ),

                  // Start / end pickers
                  const SizedBox(height: 4),
                  _dateTimeRow(
                    label: 'Inicio',
                    value: _start,
                    onChange: (d) => setState(() => _start = d),
                    showTime: !_allDay,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 10),
                  _dateTimeRow(
                    label: 'Fin',
                    value: _end,
                    onChange: (d) => setState(() => _end = d),
                    showTime: !_allDay,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 18),

                  // Recurring
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Repetir semanalmente',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: isDark ? CkColors.neutral0 : CkColors.black87,
                          ),
                        ),
                      ),
                      Switch.adaptive(
                        value: _recurring,
                        activeColor: CkColors.primary500,
                        onChanged: (v) => setState(() => _recurring = v),
                      ),
                    ],
                  ),
                  if (_recurring) ...[
                    const SizedBox(height: 10),
                    _weekdayPicker(isDark),
                    const SizedBox(height: 12),
                    _Label(text: 'Hasta (opcional)', isDark: isDark),
                    const SizedBox(height: 6),
                    GestureDetector(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _recurUntil ?? _start.add(const Duration(days: 30)),
                          firstDate: _start,
                          lastDate: _start.add(const Duration(days: 365 * 3)),
                        );
                        if (picked != null) setState(() => _recurUntil = picked);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark ? CkColors.white10 : CkColors.neutral100,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(HugeIcons.strokeRoundedCalendar03,
                                size: 16, color: CkColors.neutral600),
                            const SizedBox(width: 8),
                            Text(
                              _recurUntil == null
                                  ? 'Sin fecha límite'
                                  : _fmtDate(_recurUntil!),
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 13,
                                color: isDark ? CkColors.white70 : CkColors.black87,
                              ),
                            ),
                            const Spacer(),
                            if (_recurUntil != null)
                              GestureDetector(
                                onTap: () => setState(() => _recurUntil = null),
                                child: const Icon(Icons.close, size: 16),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),

                  // Description
                  _Label(text: 'Notas (opcional)', isDark: isDark),
                  const SizedBox(height: 6),
                  _textField(isDark, _descCtrl, 'Detalles, ubicación…', maxLines: 3),
                ],
              ),
            ),
            // Footer
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                child: Row(
                  children: [
                    if (widget.existing != null)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _saving ? null : _delete,
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            foregroundColor: CkColors.error500,
                            side: const BorderSide(color: CkColors.error500),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text('Borrar'),
                        ),
                      ),
                    if (widget.existing != null) const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: _saving ? null : _save,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CkColors.primary500,
                          foregroundColor: CkColors.neutral0,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: _saving
                            ? const SizedBox(
                                width: 18, height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2, color: CkColors.neutral0,
                                ),
                              )
                            : Text(
                                widget.existing == null ? 'Guardar bloqueo' : 'Actualizar',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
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

  Widget _textField(
    bool isDark,
    TextEditingController c,
    String hint, {
    int maxLines = 1,
  }) {
    return TextField(
      controller: c,
      maxLines: maxLines,
      style: TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 14,
        color: isDark ? CkColors.neutral0 : CkColors.black87,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500, fontSize: 14),
        filled: true,
        fillColor: isDark ? CkColors.white10 : CkColors.neutral100,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    );
  }

  Widget _dateTimeRow({
    required String label,
    required DateTime value,
    required ValueChanged<DateTime> onChange,
    required bool showTime,
    required bool isDark,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 48,
          child: Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: CkColors.neutral600,
            ),
          ),
        ),
        Expanded(
          child: GestureDetector(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: value,
                firstDate: DateTime.now().subtract(const Duration(days: 1)),
                lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
              );
              if (picked != null) {
                onChange(DateTime(
                  picked.year, picked.month, picked.day,
                  value.hour, value.minute,
                ));
              }
            },
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark ? CkColors.white10 : CkColors.neutral100,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _fmtDate(value),
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  color: isDark ? CkColors.neutral0 : CkColors.black87,
                ),
              ),
            ),
          ),
        ),
        if (showTime) ...[
          const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay.fromDateTime(value),
                );
                if (picked != null) {
                  onChange(DateTime(
                    value.year, value.month, value.day,
                    picked.hour, picked.minute,
                  ));
                }
              },
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark ? CkColors.white10 : CkColors.neutral100,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    color: isDark ? CkColors.neutral0 : CkColors.black87,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _weekdayPicker(bool isDark) {
    const labels = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
    return Row(
      children: List.generate(7, (i) {
        final iso = i + 1;
        final active = _daysOfWeek.contains(iso);
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i < 6 ? 6 : 0),
            child: GestureDetector(
              onTap: () => setState(() {
                if (active) {
                  _daysOfWeek.remove(iso);
                } else {
                  _daysOfWeek.add(iso);
                }
              }),
              child: Container(
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: active
                      ? CkColors.primary500
                      : (isDark ? CkColors.white12 : CkColors.neutral100),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  labels[i],
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: active ? CkColors.neutral0 : (isDark ? CkColors.white70 : CkColors.black87),
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  String _fmtDate(DateTime d) {
    const months = ['ene', 'feb', 'mar', 'abr', 'may', 'jun',
                    'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El título es requerido')),
      );
      return;
    }
    if (_end.isBefore(_start)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('La hora de fin debe ser después del inicio')),
      );
      return;
    }
    setState(() => _saving = true);

    // All-day normalization: snap to 00:00 → 23:59:59
    DateTime effStart = _start;
    DateTime effEnd = _end;
    if (_allDay) {
      effStart = DateTime(_start.year, _start.month, _start.day, 0, 0);
      effEnd = DateTime(_end.year, _end.month, _end.day, 23, 59, 59);
    }

    final svc = ref.read(agendaServiceProvider);
    bool ok = false;
    if (widget.existing != null) {
      final blockId = (widget.existing!['id'] as num).toInt();
      ok = await svc.updateBlock(
        blockId: blockId,
        patch: {
          'title': title,
          'description': _descCtrl.text.trim(),
          'block_type': _type,
          'start_time': effStart.toUtc().toIso8601String(),
          'end_time': effEnd.toUtc().toIso8601String(),
          'all_day': _allDay,
          'recurrence': _recurring ? 'weekly' : null,
          'recurrence_days': _recurring ? (_daysOfWeek.toList()..sort()) : null,
          'recurrence_until': _recurring && _recurUntil != null
              ? _recurUntil!.toUtc().toIso8601String()
              : null,
        },
      );
    } else {
      final created = await svc.createBlock(
        businessId: widget.businessId,
        title: title,
        description: _descCtrl.text.trim(),
        blockType: _type,
        startTime: effStart,
        endTime: effEnd,
        allDay: _allDay,
        recurrence: _recurring ? 'weekly' : null,
        recurrenceDays: _recurring ? (_daysOfWeek.toList()..sort()) : null,
        recurrenceUntil: _recurring ? _recurUntil : null,
      );
      ok = created != null;
    }

    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      // Force every agenda provider watching this business to refetch.
      ref.invalidate(dayOverviewProvider);
      ref.invalidate(blocksRangeProvider);
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo guardar el bloqueo')),
      );
    }
  }

  Future<void> _delete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Borrar bloqueo'),
        content: const Text('¿Seguro que quieres borrar este bloqueo?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Borrar', style: TextStyle(color: CkColors.error500)),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _saving = true);
    final blockId = (widget.existing!['id'] as num).toInt();
    final ok = await ref.read(agendaServiceProvider).deleteBlock(blockId);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      ref.invalidate(dayOverviewProvider);
      ref.invalidate(blocksRangeProvider);
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo borrar')),
      );
    }
  }
}

class _Label extends StatelessWidget {
  final String text;
  final bool isDark;
  const _Label({required this.text, required this.isDark});
  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: CkColors.neutral600,
          letterSpacing: 0.3,
        ),
      );
}
