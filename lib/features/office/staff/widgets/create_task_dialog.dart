import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../providers/tasks_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class CreateTaskDialog extends StatefulWidget {
  final int businessId;
  final int? preAssignedEmployeeId;
  final VoidCallback? onCreated;

  const CreateTaskDialog({
    super.key,
    required this.businessId,
    this.preAssignedEmployeeId,
    this.onCreated,
  });

  @override
  State<CreateTaskDialog> createState() => _CreateTaskDialogState();
}

class _CreateTaskDialogState extends State<CreateTaskDialog> {
  final _pageCtrl = PageController();
  int _step = 0;

  // Step 1 — Basics
  final _titleCtrl = TextEditingController();
  String _priority = 'medium';

  // Step 2 — Details
  final _descCtrl = TextEditingController();
  DateTime? _dueDate;
  final _hoursCtrl = TextEditingController();

  // Step 3 — Assignment
  List<Map<String, dynamic>> _employees = [];
  final List<int> _assigned = [];
  bool _loadingEmps = true;

  // Step 4 — Location
  LatLng? _location;
  final _addressCtrl = TextEditingController();

  // Step 5 — Attachments
  final _picker = ImagePicker();
  final List<_PickedFile> _files = [];

  bool _saving = false;

  static const _totalSteps = 5;

  @override
  void initState() {
    super.initState();
    if (widget.preAssignedEmployeeId != null) {
      _assigned.add(widget.preAssignedEmployeeId!);
    }
    _loadEmployees();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _hoursCtrl.dispose();
    _addressCtrl.dispose();
    _pageCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadEmployees() async {
    try {
      // Traemos todos los empleados del business (incluyendo `status` para
      // filtrar case-insensitive en cliente). Antes el `.eq('status',
      // 'Activo')` excluía filas con valores como 'activo' o 'ACTIVE' y
      // dejaba al usuario sin opciones para asignar.
      final res = await Supabase.instance.client
          .from('employees')
          .select('id, name, image, role, status')
          .eq('business_id', widget.businessId)
          .order('name');
      if (mounted) {
        final all = List<Map<String, dynamic>>.from(res);
        final activos = all.where((e) {
          final s = (e['status'] ?? '').toString().toLowerCase().trim();
          return s != 'inactivo' && s != 'inactive' && s != 'disabled';
        }).toList();
        setState(() {
          _employees = activos;
          _loadingEmps = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingEmps = false);
    }
  }

  void _next() {
    if (_step == 0 && _titleCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('El titulo es requerido')));
      return;
    }
    if (_step < _totalSteps - 1) {
      setState(() => _step++);
      _pageCtrl.animateToPage(_step, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  void _back() {
    if (_step > 0) {
      setState(() => _step--);
      _pageCtrl.animateToPage(_step, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> _pickImages() async {
    final picked = await _picker.pickMultiImage(imageQuality: 80, limit: 5);
    for (final f in picked) {
      final bytes = await f.readAsBytes();
      if (mounted) setState(() => _files.add(_PickedFile(name: f.name, bytes: bytes)));
    }
  }

  Future<void> _submit() async {
    if (_titleCtrl.text.trim().isEmpty) return;
    setState(() => _saving = true);

    final provider = context.read<TasksProvider>();
    final hours = double.tryParse(_hoursCtrl.text);

    final task = await provider.createTask(
      businessId: widget.businessId,
      title: _titleCtrl.text.trim(),
      description: _descCtrl.text.isEmpty ? null : _descCtrl.text.trim(),
      priority: _priority,
      estimatedHours: hours,
      dueDate: _dueDate,
      latitude: _location?.latitude,
      longitude: _location?.longitude,
      address: _addressCtrl.text.isEmpty ? null : _addressCtrl.text.trim(),
    );

    if (task == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(provider.error ?? 'Error al crear')));
        setState(() => _saving = false);
      }
      return;
    }

    // Assign employees
    for (final empId in _assigned) {
      await provider.assignTask(task.id, empId);
    }

    // Upload attachments to Supabase storage + set cover_image
    String? coverUrl;
    for (final file in _files) {
      try {
        final path = 'tasks/${task.id}/${DateTime.now().millisecondsSinceEpoch}_${file.name}';
        await Supabase.instance.client.storage.from('attachments').uploadBinary(path, file.bytes);
        coverUrl ??= Supabase.instance.client.storage.from('attachments').getPublicUrl(path);
      } catch (_) {}
    }
    if (coverUrl != null) {
      await Supabase.instance.client.from('tasks').update({'cover_image': coverUrl}).eq('id', task.id);
    }

    if (mounted) {
      Navigator.pop(context);
      widget.onCreated?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Header ─────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Row(
                children: [
                  Icon(HugeIcons.strokeRoundedTaskAdd01, size: 20, color: cs.onSurface),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Nueva Tarea', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
                  IconButton(
                    icon: Icon(Icons.close_rounded, size: 18, color: cs.onSurfaceVariant),
                    onPressed: () => Navigator.pop(context),
                    style: IconButton.styleFrom(minimumSize: const Size(32, 32)),
                  ),
                ],
              ),
            ),

            // ── Step indicator ──────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: List.generate(_totalSteps, (i) {
                  final labels = ['Basico', 'Detalles', 'Ubicacion', 'Asignar', 'Adjuntos'];
                  final icons = [Icons.title_rounded, Icons.description_outlined, Icons.location_on_outlined, Icons.people_outline_rounded, Icons.attach_file_rounded];
                  final active = i == _step;
                  final done = i < _step;
                  return Expanded(
                    child: GestureDetector(
                      onTap: i <= _step ? () { setState(() => _step = i); _pageCtrl.animateToPage(i, duration: const Duration(milliseconds: 250), curve: Curves.easeOut); } : null,
                      child: Column(
                        children: [
                          Row(
                            children: [
                              if (i > 0) Expanded(child: Container(height: 2, color: done || active ? cs.primary : cs.outlineVariant.withValues(alpha: 0.3))),
                              Container(
                                width: 28, height: 28,
                                decoration: BoxDecoration(
                                  color: active ? cs.primary : done ? cs.primary.withValues(alpha: 0.15) : cs.surfaceContainerHighest,
                                  shape: BoxShape.circle,
                                ),
                                child: Center(
                                  child: done
                                      ? Icon(Icons.check_rounded, size: 14, color: cs.primary)
                                      : Icon(icons[i], size: 14, color: active ? cs.onPrimary : cs.onSurfaceVariant.withValues(alpha: 0.5)),
                                ),
                              ),
                              if (i < _totalSteps - 1) Expanded(child: Container(height: 2, color: done ? cs.primary : cs.outlineVariant.withValues(alpha: 0.3))),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(labels[i], style: TextStyle(fontSize: 9, fontWeight: active ? FontWeight.w700 : FontWeight.w500, color: active ? cs.primary : cs.onSurfaceVariant.withValues(alpha: 0.5))),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),

            // ── Pages ──────────────────────────────────────────────────
            Expanded(
              child: PageView(
                controller: _pageCtrl,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _StepBasics(titleCtrl: _titleCtrl, priority: _priority, onPriorityChanged: (v) => setState(() => _priority = v)),
                  _StepDetails(descCtrl: _descCtrl, hoursCtrl: _hoursCtrl, dueDate: _dueDate, onDateChanged: (d) => setState(() => _dueDate = d)),
                  _StepLocation(
                    location: _location,
                    addressCtrl: _addressCtrl,
                    onLocationChanged: (ll) => setState(() => _location = ll),
                  ),
                  _StepAssign(employees: _employees, assigned: _assigned, loading: _loadingEmps, onToggle: (id) { setState(() { _assigned.contains(id) ? _assigned.remove(id) : _assigned.add(id); }); }),
                  _StepAttachments(files: _files, onPick: _pickImages, onRemove: (i) => setState(() => _files.removeAt(i))),
                ],
              ),
            ),

            // ── Footer ─────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  TextButton(
                    onPressed: _saving ? null : _back,
                    child: Text(_step == 0 ? 'Cancelar' : 'Atras'),
                  ),
                  const Spacer(),
                  if (_step < _totalSteps - 1)
                    FilledButton(
                      onPressed: _next,
                      child: const Text('Siguiente'),
                    )
                  else
                    FilledButton.icon(
                      onPressed: _saving ? null : _submit,
                      icon: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: CkColors.neutral0)) : const Icon(Icons.check_rounded, size: 16),
                      label: Text(_saving ? 'Creando...' : 'Crear Tarea'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══ Step 1: Basics ══════════════════════════════════════════════════════════
class _StepBasics extends StatelessWidget {
  final TextEditingController titleCtrl;
  final String priority;
  final ValueChanged<String> onPriorityChanged;

  const _StepBasics({required this.titleCtrl, required this.priority, required this.onPriorityChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        Text('Titulo *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
        const SizedBox(height: 6),
        TextField(
          controller: titleCtrl,
          autofocus: true,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: 'Ej. Instalar sistema electrico',
            hintStyle: TextStyle(fontSize: 13, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 20),
        Text('Prioridad', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
        const SizedBox(height: 8),
        Row(
          children: [
            _PriorityOption(label: 'Baja', value: 'low', icon: Icons.keyboard_arrow_down_rounded, color: CkColors.neutral400, selected: priority == 'low', onTap: () => onPriorityChanged('low')),
            const SizedBox(width: 8),
            _PriorityOption(label: 'Media', value: 'medium', icon: Icons.remove_rounded, color: CkColors.info500, selected: priority == 'medium', onTap: () => onPriorityChanged('medium')),
            const SizedBox(width: 8),
            _PriorityOption(label: 'Alta', value: 'high', icon: Icons.keyboard_arrow_up_rounded, color: CkColors.warning500, selected: priority == 'high', onTap: () => onPriorityChanged('high')),
            const SizedBox(width: 8),
            _PriorityOption(label: 'Urgente', value: 'urgent', icon: Icons.keyboard_double_arrow_up_rounded, color: CkColors.error500, selected: priority == 'urgent', onTap: () => onPriorityChanged('urgent')),
          ],
        ),
      ],
    );
  }
}

class _PriorityOption extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  const _PriorityOption({required this.label, required this.value, required this.icon, required this.color, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? color : Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.5)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: selected ? color : Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.4)),
              const SizedBox(height: 4),
              Text(label, style: TextStyle(fontSize: 10, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? color : Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.5))),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══ Step 2: Details ═════════════════════════════════════════════════════════
class _StepDetails extends StatelessWidget {
  final TextEditingController descCtrl, hoursCtrl;
  final DateTime? dueDate;
  final ValueChanged<DateTime?> onDateChanged;

  const _StepDetails({required this.descCtrl, required this.hoursCtrl, required this.dueDate, required this.onDateChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        Text('Descripcion', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
        const SizedBox(height: 6),
        TextField(
          controller: descCtrl,
          maxLines: 4,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: 'Detalles del trabajo...',
            hintStyle: TextStyle(fontSize: 13, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            contentPadding: const EdgeInsets.all(14),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Fecha limite', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: dueDate ?? DateTime.now().add(const Duration(days: 1)),
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (d != null) onDateChanged(d);
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: cs.outlineVariant),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.calendar_today_rounded, size: 16, color: dueDate != null ? cs.primary : cs.onSurfaceVariant.withValues(alpha: 0.4)),
                          const SizedBox(width: 8),
                          Text(
                            dueDate != null ? '${dueDate!.day}/${dueDate!.month}/${dueDate!.year}' : 'Seleccionar',
                            style: TextStyle(fontSize: 13, color: dueDate != null ? cs.onSurface : cs.onSurfaceVariant.withValues(alpha: 0.4)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Horas estimadas', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: hoursCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Ej. 4',
                      hintStyle: TextStyle(fontSize: 13, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
                      suffixText: 'h',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ═══ Step 3: Location ════════════════════════════════════════════════════════
class _StepLocation extends StatefulWidget {
  final LatLng? location;
  final TextEditingController addressCtrl;
  final ValueChanged<LatLng?> onLocationChanged;

  const _StepLocation({required this.location, required this.addressCtrl, required this.onLocationChanged});

  @override
  State<_StepLocation> createState() => _StepLocationState();
}

class _StepLocationState extends State<_StepLocation> {
  final _mapCtrl = MapController();
  bool _loadingGps = false;

  Future<void> _useCurrentLocation() async {
    setState(() => _loadingGps = true);
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Permiso de ubicacion denegado')));
        setState(() => _loadingGps = false);
        return;
      }
      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
      final ll = LatLng(pos.latitude, pos.longitude);
      widget.onLocationChanged(ll);
      _mapCtrl.move(ll, 15);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error GPS: $e')));
    }
    if (mounted) setState(() => _loadingGps = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final center = widget.location ?? const LatLng(25.7617, -80.1918); // Miami default

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        Row(
          children: [
            Text('Ubicacion del trabajo', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
            const Spacer(),
            Text('Opcional', style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant.withValues(alpha: 0.4))),
          ],
        ),
        const SizedBox(height: 8),
        // Map
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 180,
            child: FlutterMap(
              mapController: _mapCtrl,
              options: MapOptions(
                initialCenter: center,
                initialZoom: widget.location != null ? 15 : 10,
                onTap: (tapPos, ll) => widget.onLocationChanged(ll),
              ),
              children: [
                TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png'),
                if (widget.location != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: widget.location!,
                        width: 36,
                        height: 36,
                        child: const Icon(Icons.location_pin, size: 36, color: CkColors.error500),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        // GPS button
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _loadingGps ? null : _useCurrentLocation,
                icon: _loadingGps
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.my_location_rounded, size: 16),
                label: const Text('Mi ubicacion'),
              ),
            ),
            if (widget.location != null) ...[
              const SizedBox(width: 8),
              IconButton(
                onPressed: () => widget.onLocationChanged(null),
                icon: Icon(Icons.close_rounded, size: 16, color: cs.error),
                tooltip: 'Quitar ubicacion',
                style: IconButton.styleFrom(minimumSize: const Size(36, 36)),
              ),
            ],
          ],
        ),
        if (widget.location != null) ...[
          const SizedBox(height: 4),
          Text(
            '${widget.location!.latitude.toStringAsFixed(5)}, ${widget.location!.longitude.toStringAsFixed(5)}',
            style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant.withValues(alpha: 0.5), fontFamily: 'monospace'),
          ),
        ],
        const SizedBox(height: 12),
        // Address
        Text('Direccion / referencia', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
        const SizedBox(height: 6),
        TextField(
          controller: widget.addressCtrl,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: 'Ej. Calle 50, Edificio Torres',
            hintStyle: TextStyle(fontSize: 13, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
            prefixIcon: Icon(Icons.place_outlined, size: 18, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
            prefixIconConstraints: const BoxConstraints(minWidth: 36),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
      ],
    );
  }
}

// ═══ Step 4: Assign ══════════════════════════════════════════════════════════
class _StepAssign extends StatelessWidget {
  final List<Map<String, dynamic>> employees;
  final List<int> assigned;
  final bool loading;
  final ValueChanged<int> onToggle;

  const _StepAssign({required this.employees, required this.assigned, required this.loading, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    if (loading) return const Center(child: CircularProgressIndicator());
    if (employees.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.people_outline_rounded, size: 32, color: cs.onSurfaceVariant.withValues(alpha: 0.3)),
            const SizedBox(height: 8),
            Text('Sin empleados activos', style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      itemCount: employees.length,
      itemBuilder: (ctx, i) {
        final emp = employees[i];
        final id = (emp['id'] as num).toInt();
        final name = (emp['name'] ?? '').toString();
        final role = (emp['role'] ?? '').toString();
        final img = (emp['image'] ?? '').toString();
        final sel = assigned.contains(id);
        final initial = name.isNotEmpty ? name.substring(0, 1).toUpperCase() : '?';

        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: InkWell(
            onTap: () => onToggle(id),
            borderRadius: BorderRadius.circular(10),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: sel ? cs.primary.withValues(alpha: 0.08) : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: sel ? cs.primary.withValues(alpha: 0.4) : cs.outlineVariant.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundImage: img.isNotEmpty ? NetworkImage(img) : null,
                    backgroundColor: cs.primaryContainer,
                    child: img.isEmpty ? Text(initial, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.onPrimaryContainer)) : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurface)),
                        if (role.isNotEmpty) Text(role, style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: sel
                        ? Icon(Icons.check_circle_rounded, key: const ValueKey('sel'), size: 22, color: cs.primary)
                        : Icon(Icons.circle_outlined, key: const ValueKey('unsel'), size: 22, color: cs.outlineVariant),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ═══ Step 4: Attachments ═════════════════════════════════════════════════════
class _StepAttachments extends StatelessWidget {
  final List<_PickedFile> files;
  final VoidCallback onPick;
  final ValueChanged<int> onRemove;

  const _StepAttachments({required this.files, required this.onPick, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        // Upload button
        InkWell(
          onTap: onPick,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 28),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cs.outlineVariant, style: BorderStyle.solid),
            ),
            child: Column(
              children: [
                Icon(Icons.cloud_upload_outlined, size: 32, color: cs.primary.withValues(alpha: 0.5)),
                const SizedBox(height: 8),
                Text('Toca para agregar imagenes', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
                Text('JPG, PNG (max 5)', style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant.withValues(alpha: 0.5))),
              ],
            ),
          ),
        ),
        if (files.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('${files.length} archivo${files.length > 1 ? 's' : ''} seleccionado${files.length > 1 ? 's' : ''}',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: cs.primary)),
          const SizedBox(height: 8),
          ...files.asMap().entries.map((e) {
            final i = e.key;
            final f = e.value;
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Image.memory(f.bytes, width: 36, height: 36, fit: BoxFit.cover),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(f.name, style: const TextStyle(fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  IconButton(
                    icon: Icon(Icons.close_rounded, size: 16, color: cs.error),
                    onPressed: () => onRemove(i),
                    style: IconButton.styleFrom(minimumSize: const Size(28, 28)),
                  ),
                ],
              ),
            );
          }),
        ],
      ],
    );
  }
}

// ═══ Picked file model ═══════════════════════════════════════════════════════
class _PickedFile {
  final String name;
  final Uint8List bytes;
  const _PickedFile({required this.name, required this.bytes});
}
