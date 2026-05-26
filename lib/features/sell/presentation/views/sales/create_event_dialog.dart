import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Public helper — use this instead of showDialog
// ─────────────────────────────────────────────────────────────────────────────
Future<void> showCreateEventSheet(
  BuildContext context, {
  Map<String, dynamic>? eventData,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => CreateEventDialog(eventData: eventData),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Widget
// ─────────────────────────────────────────────────────────────────────────────
class CreateEventDialog extends ConsumerStatefulWidget {
  final Map<String, dynamic>? eventData;
  const CreateEventDialog({super.key, this.eventData});

  @override
  ConsumerState<CreateEventDialog> createState() => _CreateEventDialogState();
}

class _CreateEventDialogState extends ConsumerState<CreateEventDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController    = TextEditingController();
  final _descController     = TextEditingController();
  final _promoController    = TextEditingController();
  bool _isPromo   = false;
  bool _isLoading = false;
  DateTime? _selectedDate;

  static const kIndigo = CkColors.primary500;
  static const kViolet = CkColors.secondary500;

  @override
  void initState() {
    super.initState();
    final e = widget.eventData;
    if (e != null) {
      _titleController.text   = e['title'] ?? '';
      _descController.text    = e['description'] ?? '';
      _promoController.text   = e['promo_text'] ?? '';
      _isPromo = e['is_promo'] == true || e['isPromo'] == true;
      final raw = e['start_date'] ?? e['event_date'];
      if (raw != null) _selectedDate = DateTime.tryParse(raw.toString());
    }
    _titleController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _promoController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime(2030),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.dark(primary: kIndigo),
        ),
        child: child!,
      ),
    );
    if (date != null) setState(() => _selectedDate = date);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    try {
      final business = ref.read(businessProvider).value;
      if (business?.businessProfile == null) throw Exception('Negocio no encontrado');
      final businessId = (business!.businessProfile!['id'] as num).toInt();
      final repo = ref.read(businessRepositoryProvider);

      final dateStr = _selectedDate != null
          ? _selectedDate!.toIso8601String().split('T').first
          : DateTime.now().toIso8601String().split('T').first;

      final data = {
        'business_id': businessId,
        'title':       _titleController.text.trim(),
        'description': _descController.text.trim(),
        'promo_text':  _promoController.text.trim(),
        'is_promo':    _isPromo,
        'start_date':  dateStr,
      };

      final bool ok = widget.eventData == null
          ? await repo.createEvent(data)
          : await repo.updateEvent(widget.eventData!['id'], data);

      if (!ok) throw Exception('No se pudo guardar el evento');
      ref.invalidate(businessProvider);
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(widget.eventData == null ? 'Evento creado' : 'Evento actualizado'),
        backgroundColor: CkColors.success500,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
            color: Theme.of(context).brightness == Brightness.dark
                ? CkColors.white60
                : CkColors.black54,
          ),
        ),
      );

  InputDecoration _inputDeco(String hint, {Widget? suffix}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 14,
        color: isDark ? CkColors.white30 : CkColors.black26,
      ),
      filled: true,
      fillColor: isDark ? CkBnk.bnk1 : CkColors.neutral100,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: kIndigo, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      suffixIcon: suffix,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg     = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final isEdit = widget.eventData != null;

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Drag handle ─────────────────────────────────────────────
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                decoration: BoxDecoration(
                  color: isDark ? CkColors.white24 : CkColors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // ── Header ──────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [kIndigo, kViolet],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      HugeIcons.strokeRoundedCalendar01,
                      color: CkColors.neutral0,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEdit ? 'Editar evento' : 'Nuevo evento',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                          ),
                        ),
                        Text(
                          isEdit
                              ? 'Modifica los detalles del evento'
                              : 'Completa los detalles para publicar',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            color: isDark ? CkColors.white38 : CkColors.black38,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Divider(
              height: 1,
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.08)
                  : CkColors.neutral1000.withValues(alpha: 0.06),
            ),

            // ── Form body ───────────────────────────────────────────────
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 20,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 24,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Title
                    _label('Título del evento'),
                    TextFormField(
                      controller: _titleController,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
                      decoration: _inputDeco('Ej: Noche de masajes en descuento'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                    ),
                    const SizedBox(height: 16),

                    // Description
                    _label('Descripción'),
                    TextFormField(
                      controller: _descController,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
                      decoration: _inputDeco('Describe tu evento o promoción...'),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 16),

                    // Date picker
                    _label('Fecha del evento'),
                    GestureDetector(
                      onTap: _pickDate,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 13),
                        decoration: BoxDecoration(
                          color: isDark ? CkBnk.bnk1
                              : CkColors.neutral100,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              HugeIcons.strokeRoundedCalendar01,
                              size: 16,
                              color: _selectedDate != null
                                  ? kIndigo
                                  : (isDark ? CkColors.white30 : CkColors.black26),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              _selectedDate != null
                                  ? '${_selectedDate!.day}/${_selectedDate!.month}/${_selectedDate!.year}'
                                  : 'Seleccionar fecha',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 14,
                                color: _selectedDate != null
                                    ? (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                                    : (isDark ? CkColors.white30 : CkColors.black38),
                              ),
                            ),
                            const Spacer(),
                            Icon(
                              HugeIcons.strokeRoundedArrowDown01,
                              size: 14,
                              color: isDark ? CkColors.white30 : CkColors.black26,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Is promo toggle
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: isDark ? CkBnk.bnk1
                            : CkColors.neutral100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(HugeIcons.strokeRoundedTag01,
                              size: 16, color: kIndigo),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Es una promoción',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 14,
                                color: isDark ? CkColors.white70 : CkColors.black87,
                              ),
                            ),
                          ),
                          Switch.adaptive(
                            value: _isPromo,
                            onChanged: (v) => setState(() => _isPromo = v),
                            activeColor: kIndigo,
                          ),
                        ],
                      ),
                    ),

                    // Promo text (conditional)
                    if (_isPromo) ...[
                      const SizedBox(height: 12),
                      _label('Texto promocional'),
                      TextFormField(
                        controller: _promoController,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
                        decoration: _inputDeco('Ej: -20%, 2x1, Gratis...'),
                      ),
                    ],

                    const SizedBox(height: 28),

                    // Submit button
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: _titleController.text.trim().isNotEmpty
                              ? const LinearGradient(colors: [kIndigo, kViolet])
                              : null,
                          color: _titleController.text.trim().isEmpty
                              ? (isDark
                                  ? CkColors.white12
                                  : CkColors.neutral1000.withValues(alpha: 0.08))
                              : null,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: ElevatedButton(
                          onPressed: (_isLoading ||
                                  _titleController.text.trim().isEmpty)
                              ? null
                              : _submit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            foregroundColor: CkColors.neutral0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: CkColors.neutral0,
                                  ),
                                )
                              : Text(
                                  isEdit ? 'Guardar cambios' : 'Crear evento',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                  ),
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
}
