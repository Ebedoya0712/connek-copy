import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import '../../../providers/business_provider.dart';
import '../../../services/scheduled_calls_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Bottom sheet to schedule a call/reminder with a contact.
///
/// - Contact picker (optional prefill from caller).
/// - Date picker (today → 6 months out).
/// - Time picker.
/// - Duration chips (15/30/60).
/// - Reminder chips (5/15/30 min antes).
/// - Toggle is_video.
/// - On overlap, shows inline warning with "Agendar de todas formas" option.
class ScheduleCallSheet extends ConsumerStatefulWidget {
  final int businessId;
  final int? prefilledContactId;
  final String? prefilledContactName;

  const ScheduleCallSheet({
    super.key,
    required this.businessId,
    this.prefilledContactId,
    this.prefilledContactName,
  });

  static Future<bool?> show(
    BuildContext context, {
    required int businessId,
    int? prefilledContactId,
    String? prefilledContactName,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ScheduleCallSheet(
        businessId: businessId,
        prefilledContactId: prefilledContactId,
        prefilledContactName: prefilledContactName,
      ),
    );
  }

  @override
  ConsumerState<ScheduleCallSheet> createState() => _ScheduleCallSheetState();
}

class _ScheduleCallSheetState extends ConsumerState<ScheduleCallSheet> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  int? _contactId;
  String? _contactName;
  DateTime _date = DateTime.now().add(const Duration(hours: 1));
  TimeOfDay _time = TimeOfDay.fromDateTime(
    DateTime.now().add(const Duration(hours: 1)),
  );
  int _duration = 30;
  int _reminder = 15;
  bool _isVideo = false;
  bool _saving = false;
  String? _overlapMsg;
  List<Map<String, dynamic>> _clients = [];
  bool _loadingClients = true;

  static const _durations = [15, 30, 45, 60, 90];
  static const _reminders = [5, 15, 30, 60];

  @override
  void initState() {
    super.initState();
    _contactId = widget.prefilledContactId;
    _contactName = widget.prefilledContactName;
    _titleCtrl.text = widget.prefilledContactName != null
        ? 'Llamada con ${widget.prefilledContactName}'
        : '';
    _loadClients();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadClients() async {
    try {
      // Prefer the already-loaded list in the dashboard state — avoids another
      // Supabase roundtrip. Falls back to the repository fetch if empty.
      final cached = ref.read(businessProvider).value?.clients ?? const [];
      if (cached.isNotEmpty) {
        if (!mounted) return;
        setState(() {
          _clients = List<Map<String, dynamic>>.from(cached);
          _loadingClients = false;
        });
        return;
      }
      final repo = ref.read(businessRepositoryProvider);
      final list = await repo.getClients(widget.businessId);
      if (!mounted) return;
      setState(() {
        _clients = list;
        _loadingClients = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingClients = false);
    }
  }

  DateTime get _startLocal => DateTime(
        _date.year,
        _date.month,
        _date.day,
        _time.hour,
        _time.minute,
      );

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(hours: 1)),
      lastDate: DateTime.now().add(const Duration(days: 180)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _pickContact() async {
    if (_clients.isEmpty) {
      AppToast.showError(context,
          title: 'Sin clientes', description: 'Agrega un cliente primero.');
      return;
    }
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ContactPicker(clients: _clients),
    );
    if (picked != null) {
      setState(() {
        _contactId = picked['id'] is int
            ? picked['id']
            : int.tryParse('${picked['id']}');
        _contactName = [
          picked['first_name'] ?? '',
          picked['last_name'] ?? '',
        ].where((s) => s.toString().isNotEmpty).join(' ').trim();
        if (_titleCtrl.text.trim().isEmpty && _contactName?.isNotEmpty == true) {
          _titleCtrl.text = 'Llamada con $_contactName';
        }
      });
    }
  }

  Future<void> _save({bool force = false}) async {
    if (_contactId == null) {
      AppToast.showError(context,
          title: 'Falta contacto', description: 'Elige con quién agendas.');
      return;
    }
    if (_titleCtrl.text.trim().isEmpty) {
      AppToast.showError(context,
          title: 'Falta título', description: 'Ponle un nombre al evento.');
      return;
    }
    setState(() {
      _saving = true;
      _overlapMsg = null;
    });
    final svc = ref.read(scheduledCallsServiceProvider);
    final res = await svc.create(
      contactId: _contactId!,
      title: _titleCtrl.text.trim(),
      description: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
      startUtc: _startLocal,
      durationMinutes: _duration,
      isVideo: _isVideo,
      reminderMinutes: _reminder,
      businessId: widget.businessId,
      force: force,
    );
    if (!mounted) return;

    if (res['ok'] == true) {
      ref.invalidate(upcomingScheduledCallsProvider);
      AppToast.show(context,
          title: 'Agendado', description: 'Te avisamos $_reminder min antes.');
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      if (res['overlap'] == true) {
        _overlapMsg = res['message']?.toString() ??
            'Ya tienes un evento en ese horario.';
      } else {
        AppToast.showError(context,
            title: 'No se pudo agendar',
            description: res['message']?.toString() ?? 'Intenta de nuevo.');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 10,
        bottom: 16 + bottomInset,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: CkColors.neutral500.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              'Agendar recordatorio',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Te enviamos push antes de la hora',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                color: isDark ? CkColors.white54 : CkColors.black54,
              ),
            ),
            const SizedBox(height: 18),

            // Contact picker row
            _SectionLabel(label: 'Contacto'),
            InkWell(
              onTap: _loadingClients ? null : _pickContact,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                decoration: BoxDecoration(
                  border: Border.all(color: CkColors.neutral500.withValues(alpha: 0.3)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(HugeIcons.strokeRoundedUser02, size: 20,
                        color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _contactName ??
                            (_loadingClients ? 'Cargando contactos…' : 'Elegir contacto'),
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 15,
                          color: _contactName == null
                              ? (isDark ? CkColors.white54 : CkColors.black54)
                              : null,
                        ),
                      ),
                    ),
                    const Icon(Icons.keyboard_arrow_down, size: 20),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Title
            _SectionLabel(label: 'Título'),
            TextField(
              controller: _titleCtrl,
              decoration: InputDecoration(
                hintText: 'Ej: Seguimiento de propuesta',
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              ),
            ),
            const SizedBox(height: 14),

            // Date + Time
            Row(
              children: [
                Expanded(
                  child: _PickerChip(
                    icon: HugeIcons.strokeRoundedCalendar03,
                    label: _formatDate(_date),
                    onTap: _pickDate,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _PickerChip(
                    icon: HugeIcons.strokeRoundedClock01,
                    label: _time.format(context),
                    onTap: _pickTime,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            _SectionLabel(label: 'Duración'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _durations.map((d) {
                final sel = d == _duration;
                return GestureDetector(
                  onTap: () => setState(() => _duration = d),
                  child: _Chip(label: '$d min', selected: sel),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),

            _SectionLabel(label: 'Recordatorio'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _reminders.map((m) {
                final sel = m == _reminder;
                return GestureDetector(
                  onTap: () => setState(() => _reminder = m),
                  child: _Chip(label: '$m min antes', selected: sel),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),

            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Videollamada',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14)),
              value: _isVideo,
              onChanged: (v) => setState(() => _isVideo = v),
            ),

            // Description
            TextField(
              controller: _descCtrl,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                hintText: 'Notas (opcional)',
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              ),
            ),

            if (_overlapMsg != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: CkColors.warning500.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: CkColors.warning500.withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Icon(Icons.warning_amber_rounded, color: CkColors.warning500),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(_overlapMsg!,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _saving ? null : () => _save(force: true),
                        child: const Text('Agendar de todas formas'),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 18),
            SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: _saving ? null : () => _save(),
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: CkColors.neutral0))
                    : Text('Agendar',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime d) {
    const meses = ['Ene','Feb','Mar','Abr','May','Jun','Jul','Ago','Sep','Oct','Nov','Dic'];
    return '${d.day} ${meses[d.month - 1]} ${d.year}';
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel({required this.label});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 2),
        child: Text(label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
                color: Theme.of(context).colorScheme.primary)),
      );
}

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  const _Chip({required this.label, required this.selected});
  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: selected ? primary.withValues(alpha: 0.12) : null,
        border: Border.all(
            color: selected ? primary : CkColors.neutral500.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? primary : null)),
    );
  }
}

class _PickerChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _PickerChip({required this.icon, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          border: Border.all(color: CkColors.neutral500.withValues(alpha: 0.3)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w500)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContactPicker extends StatefulWidget {
  final List<Map<String, dynamic>> clients;
  const _ContactPicker({required this.clients});
  @override
  State<_ContactPicker> createState() => _ContactPickerState();
}

class _ContactPickerState extends State<_ContactPicker> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final filtered = widget.clients.where((c) {
      if (_q.isEmpty) return true;
      final fn = (c['first_name'] ?? '').toString().toLowerCase();
      final ln = (c['last_name'] ?? '').toString().toLowerCase();
      final em = (c['email'] ?? '').toString().toLowerCase();
      return '$fn $ln $em'.contains(_q.toLowerCase());
    }).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.7,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: CkColors.neutral500.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          TextField(
            autofocus: true,
            onChanged: (v) => setState(() => _q = v),
            decoration: InputDecoration(
              hintText: 'Buscar contacto',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text('Sin resultados',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500)))
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const Divider(height: 0),
                    itemBuilder: (_, i) {
                      final c = filtered[i];
                      final name = [
                        c['first_name'] ?? '',
                        c['last_name'] ?? '',
                      ].where((s) => s.toString().isNotEmpty).join(' ').trim();
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .primary
                              .withValues(alpha: 0.15),
                          child: Text(
                            (name.isNotEmpty ? name[0] : '?').toUpperCase(),
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.primary,
                                fontWeight: FontWeight.w700),
                          ),
                        ),
                        title: Text(name.isEmpty ? 'Sin nombre' : name),
                        subtitle: Text((c['email'] ?? c['phone'] ?? '').toString()),
                        onTap: () => Navigator.of(context).pop(c),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
