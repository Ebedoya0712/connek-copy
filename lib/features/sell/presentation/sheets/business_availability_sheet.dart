import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/business_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/animations/animations.dart';

/// Shows the business availability editor as a modal bottom sheet.
void showBusinessAvailabilitySheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _BusinessAvailabilitySheet(),
  );
}

// ── Day model ─────────────────────────────────────────────────────────────────

class _DaySchedule {
  final String key; // e.g. 'monday'
  final String label; // e.g. 'Lunes'
  bool isOpen;
  TimeOfDay openTime = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay closeTime = const TimeOfDay(hour: 18, minute: 0);

  _DaySchedule({
    required this.key,
    required this.label,
    this.isOpen = true,
  });
}

// ── Sheet ─────────────────────────────────────────────────────────────────────

class _BusinessAvailabilitySheet extends ConsumerStatefulWidget {
  const _BusinessAvailabilitySheet();

  @override
  ConsumerState<_BusinessAvailabilitySheet> createState() =>
      _BusinessAvailabilitySheetState();
}

class _BusinessAvailabilitySheetState
    extends ConsumerState<_BusinessAvailabilitySheet> {
  bool _saving = false;

  final List<_DaySchedule> _days = [
    _DaySchedule(key: 'monday', label: 'Lunes'),
    _DaySchedule(key: 'tuesday', label: 'Martes'),
    _DaySchedule(key: 'wednesday', label: 'Miércoles'),
    _DaySchedule(key: 'thursday', label: 'Jueves'),
    _DaySchedule(key: 'friday', label: 'Viernes'),
    _DaySchedule(key: 'saturday', label: 'Sábado', isOpen: false),
    _DaySchedule(key: 'sunday', label: 'Domingo', isOpen: false),
  ];

  @override
  void initState() {
    super.initState();
    _loadFromProfile();
  }

  void _loadFromProfile() {
    final profile =
        ref.read(businessProvider).value?.businessProfile;
    if (profile == null) return;

    final hours = profile['opening_hours'];
    if (hours is! Map) return;

    for (final day in _days) {
      final val = hours[day.key];
      if (val == null || val == 'Closed' || val == 'closed') {
        day.isOpen = false;
      } else if (val is String && val.contains('-')) {
        final parts = val.split('-');
        if (parts.length == 2) {
          final open = _parseTime(parts[0]);
          final close = _parseTime(parts[1]);
          if (open != null) day.openTime = open;
          if (close != null) day.closeTime = close;
          day.isOpen = true;
        }
      }
    }
  }

  TimeOfDay? _parseTime(String s) {
    final parts = s.trim().split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return TimeOfDay(hour: h, minute: m);
  }

  String _formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pickTime(
    _DaySchedule day,
    bool isOpen,
  ) async {
    final initial = isOpen ? day.openTime : day.closeTime;
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (picked == null) return;
    setState(() {
      if (isOpen) {
        day.openTime = picked;
      } else {
        day.closeTime = picked;
      }
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final structuredMap = <String, String>{};
      for (final day in _days) {
        if (day.isOpen) {
          structuredMap[day.key] =
              '${_formatTime(day.openTime)}-${_formatTime(day.closeTime)}';
        } else {
          structuredMap[day.key] = 'Closed';
        }
      }

      // Human-readable summary for the profile 'hours' field
      final openDays = _days
          .where((d) => d.isOpen)
          .map((d) =>
              '${d.label}: ${_formatTime(d.openTime)}–${_formatTime(d.closeTime)}')
          .join(', ');
      final summary = openDays.isEmpty ? 'Cerrado' : openDays;

      final success = await ref
          .read(businessProvider.notifier)
          .updateBusinessProfile({
        'opening_hours': structuredMap,
        'hours': summary,
      });

      if (!mounted) return;
      if (success) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Horarios guardados.')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error al guardar horarios.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk2 : CkColors.neutral0,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
          24, 16, 24, MediaQuery.of(context).viewInsets.bottom + 32),
      child: CkPageEntry(
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle bar
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: CkColors.neutral500.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Horarios de atención',
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              CkPressable(
                onTap: () => Navigator.pop(context),
                pressedScale: 0.85,
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(HugeIcons.strokeRoundedCancel01),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Configura los días y horas en que tu negocio está disponible.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  for (var i = 0; i < _days.length; i++)
                    CkStaggerItem(
                      index: i,
                      child: _DayRow(
                        day: _days[i],
                        isDark: isDark,
                        onToggle: (v) =>
                            setState(() => _days[i].isOpen = v),
                        onPickOpen: () => _pickTime(_days[i], true),
                        onPickClose: () => _pickTime(_days[i], false),
                        formatTime: _formatTime,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: CkPressable(
              onTap: _saving ? null : _save,
              pressedScale: 0.97,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: CkColors.primary500,
                  foregroundColor: CkColors.neutral0,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: _saving
                      ? const SizedBox(
                          key: ValueKey('spinner'),
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: CkColors.neutral0),
                        )
                      : const Text('Guardar horarios',
                          key: ValueKey('label'),
                          style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

// ── Day row ───────────────────────────────────────────────────────────────────

class _DayRow extends StatelessWidget {
  final _DaySchedule day;
  final bool isDark;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPickOpen;
  final VoidCallback onPickClose;
  final String Function(TimeOfDay) formatTime;

  const _DayRow({
    required this.day,
    required this.isDark,
    required this.onToggle,
    required this.onPickOpen,
    required this.onPickClose,
    required this.formatTime,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 100,
                child: Text(
                  day.label,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              Switch(
                value: day.isOpen,
                onChanged: onToggle,
                activeThumbColor: CkColors.primary500,
              ),
              const SizedBox(width: 4),
              Text(
                day.isOpen ? 'Abierto' : 'Cerrado',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: day.isOpen
                      ? CkColors.success500
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (day.isOpen) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                const SizedBox(width: 8),
                _TimePill(
                  label: 'Apertura',
                  time: formatTime(day.openTime),
                  isDark: isDark,
                  onTap: onPickOpen,
                ),
                const SizedBox(width: 8),
                const Icon(HugeIcons.strokeRoundedArrowRight01, size: 14,
                    color: CkColors.neutral500),
                const SizedBox(width: 8),
                _TimePill(
                  label: 'Cierre',
                  time: formatTime(day.closeTime),
                  isDark: isDark,
                  onTap: onPickClose,
                ),
              ],
            ),
          ],
          Divider(
            height: 16,
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.05)
                : CkColors.neutral1000.withValues(alpha: 0.05),
          ),
        ],
      ),
    );
  }
}

class _TimePill extends StatelessWidget {
  final String label;
  final String time;
  final bool isDark;
  final VoidCallback onTap;

  const _TimePill({
    required this.label,
    required this.time,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isDark
              ? CkBnk.bnk2
              : CkColors.neutral100,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.08)
                : CkColors.neutral1000.withValues(alpha: 0.08),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            Text(
              time,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: CkColors.primary500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
