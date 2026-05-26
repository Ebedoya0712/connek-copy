import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/agenda_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Journal row for the currently selected day.
///
/// Shows mood emojis, 1-5 stars, and a notes TextField. Auto-saves with a
/// 900ms debounce so the owner can type freely without tapping a save button.
class DayNotesPanel extends ConsumerStatefulWidget {
  final int businessId;
  final DateTime day;
  final Map<String, dynamic>? initial; // may be null until first save

  const DayNotesPanel({
    super.key,
    required this.businessId,
    required this.day,
    this.initial,
  });

  @override
  ConsumerState<DayNotesPanel> createState() => _DayNotesPanelState();
}

class _DayNotesPanelState extends ConsumerState<DayNotesPanel> {
  late TextEditingController _notesCtrl;
  int? _rating;
  String? _mood;
  Timer? _debounce;
  bool _saved = false;

  static const _moods = [
    ('great', '😄'),
    ('good', '😊'),
    ('ok', '😐'),
    ('tough', '😓'),
    ('bad', '😞'),
  ];

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    _notesCtrl = TextEditingController(text: (i?['notes'] ?? '').toString());
    _rating = (i?['rating'] as num?)?.toInt();
    _mood = i?['mood'] as String?;
  }

  @override
  void didUpdateWidget(covariant DayNotesPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // If day changed, reset state from the new initial payload.
    if (oldWidget.day != widget.day) {
      final i = widget.initial;
      _notesCtrl.text = (i?['notes'] ?? '').toString();
      _rating = (i?['rating'] as num?)?.toInt();
      _mood = i?['mood'] as String?;
      _saved = false;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _scheduleSave() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 900), _save);
  }

  Future<void> _save() async {
    final res = await ref.read(agendaServiceProvider).upsertDayNote(
          businessId: widget.businessId,
          day: widget.day,
          rating: _rating,
          notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          mood: _mood,
        );
    if (!mounted) return;
    if (res != null) {
      setState(() => _saved = true);
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _saved = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomSafe = MediaQuery.paddingOf(context).bottom;

    const months = ['ene', 'feb', 'mar', 'abr', 'may', 'jun',
                    'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
    final dayLabel =
        '${widget.day.day} ${months[widget.day.month - 1]} · ${_dowLabel(widget.day.weekday)}';

    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottomSafe),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: isDark ? CkColors.white24 : CkColors.neutral300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '¿Cómo fue este día?',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: isDark ? CkColors.neutral0 : CkColors.black87,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dayLabel,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 12,
                        color: CkColors.neutral500,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedOpacity(
                opacity: _saved ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: Text(
                  '✓ Guardado',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 11,
                    color: CkColors.success500,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Mood row (centered)
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: _moods.map((m) {
                final (val, emoji) = m;
                final active = _mood == val;
                return GestureDetector(
                  onTap: () {
                    setState(() => _mood = active ? null : val);
                    _scheduleSave();
                  },
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: active
                          ? CkColors.primary500.withValues(alpha: 0.18)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(emoji, style: const TextStyle(fontSize: 24)),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),

          // Stars (centered, own row — no more overlap with the FAB)
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(5, (i) {
                final active = (_rating ?? 0) > i;
                return GestureDetector(
                  onTap: () {
                    setState(() => _rating = active && _rating == i + 1 ? null : i + 1);
                    _scheduleSave();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(
                      active ? Icons.star : Icons.star_border,
                      size: 26,
                      color: active
                          ? CkColors.warning500
                          : (isDark ? CkColors.white38 : CkColors.neutral400),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 12),

          // Notes
          TextField(
            controller: _notesCtrl,
            maxLines: 2,
            minLines: 1,
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13),
            onChanged: (_) => _scheduleSave(),
            decoration: InputDecoration(
              hintText: 'Notas: ventas, feedback, aprendizajes…',
              hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
              isDense: true,
              filled: true,
              fillColor: isDark ? CkColors.white10 : CkColors.neutral100,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          ),
        ],
      ),
    );
  }

  String _dowLabel(int weekday) {
    const labels = ['lunes', 'martes', 'miércoles', 'jueves',
                    'viernes', 'sábado', 'domingo'];
    return labels[(weekday - 1).clamp(0, 6)];
  }
}
