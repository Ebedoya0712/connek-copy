import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/core/ui/componentes/feedback/toasts.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessResourceSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic>? resourceToEdit;
  const BusinessResourceSheet({super.key, this.resourceToEdit});

  @override
  ConsumerState<BusinessResourceSheet> createState() => _BusinessResourceSheetState();
}

class _BusinessResourceSheetState extends ConsumerState<BusinessResourceSheet> {
  // ── Hot-reload-safe lazy controllers ─────────────────────────────────────────
  // DDC never re-runs constructors for existing state objects on hot reload.
  // All fields use nullable stores + lazy getters so undefined == safe default.

  TextEditingController? _nameCtrlStore;
  TextEditingController get _nameCtrl {
    if (_nameCtrlStore == null) {
      _nameCtrlStore = TextEditingController(text: widget.resourceToEdit?['name'] ?? '');
      _nameCtrlStore!.addListener(() { if (mounted) setState(() {}); });
    }
    return _nameCtrlStore!;
  }

  TextEditingController? _customTypeCtrlStore;
  TextEditingController get _customTypeCtrl {
    if (_customTypeCtrlStore == null) {
      _customTypeCtrlStore = TextEditingController();
      _customTypeCtrlStore!.addListener(() { if (mounted) setState(() {}); });
    }
    return _customTypeCtrlStore!;
  }

  TextEditingController? _stockCtrlStore;
  TextEditingController get _stockCtrl => _stockCtrlStore ??= TextEditingController(
    text: (widget.resourceToEdit?['stock_quantity'] ?? widget.resourceToEdit?['stock'] ?? '').toString());

  TextEditingController? _unitCtrlStore;
  TextEditingController get _unitCtrl => _unitCtrlStore ??= TextEditingController(
    text: (widget.resourceToEdit?['unit'] ?? '').toString());

  TextEditingController? _costCtrlStore;
  TextEditingController get _costCtrl => _costCtrlStore ??= TextEditingController(
    text: _centsToText(widget.resourceToEdit?['unit_cost_cents']));

  TextEditingController? _priceCtrlStore;
  TextEditingController get _priceCtrl => _priceCtrlStore ??= TextEditingController(
    text: _centsToText(widget.resourceToEdit?['unit_price_cents']));

  TextEditingController? _descCtrlStore;
  TextEditingController get _descCtrl => _descCtrlStore ??= TextEditingController(
    text: widget.resourceToEdit?['description'] ?? '');

  // ── Plain state with safe defaults ───────────────────────────────────────────

  String? _selectedTypeStore;
  String get _selectedType => _selectedTypeStore ?? 'Material';
  set _selectedType(String v) { _selectedTypeStore = v; }

  bool? _isActiveStore;
  bool get _isActive => _isActiveStore ?? true;
  set _isActive(bool v) { _isActiveStore = v; }

  bool? _isSavingStore;
  bool get _isSaving => _isSavingStore ?? false;
  set _isSaving(bool v) { _isSavingStore = v; }

  bool? _isUploadingStore;
  bool get _isUploading => _isUploadingStore ?? false;
  set _isUploading(bool v) { _isUploadingStore = v; }

  String? _imageUrlStore;
  String get _imageUrl => _imageUrlStore ?? '';
  set _imageUrl(String v) { _imageUrlStore = v; }

  // ─────────────────────────────────────────────────────────────────────────────

  static const _types = [
    ('Material',  HugeIcons.strokeRoundedPackage,      CkColors.primary500),
    ('Sala',      HugeIcons.strokeRoundedBuilding01,      CkColors.info500),
    ('Oficina',   HugeIcons.strokeRoundedBuilding01,          CkColors.success500),
    ('Equipo',    HugeIcons.strokeRoundedPenTool01,             CkColors.warning500),
    ('Vehículo',  HugeIcons.strokeRoundedCar01,    CkColors.error500),
    ('Sitio',     HugeIcons.strokeRoundedLocation01,             CkColors.secondary500),
    ('Puesto',    HugeIcons.strokeRoundedBriefcase01,       CkColors.info500),
    ('Documento', HugeIcons.strokeRoundedFile01,       CkColors.success400),
    ('Otro',      HugeIcons.strokeRoundedTag01,      CkColors.neutral400),
  ];

  bool get _isFormValid {
    final name = _nameCtrlStore?.text.trim() ?? '';
    if (name.isEmpty) return false;
    if (_selectedType == 'Otro' && (_customTypeCtrlStore?.text.trim() ?? '').isEmpty) return false;
    return true;
  }

  bool get _isMaterial => _selectedType == 'Material';

  @override
  void initState() {
    super.initState();
    final r = widget.resourceToEdit;
    if (r != null) {
      _imageUrlStore    = r['profile_image'] ?? '';
      _isActiveStore    = r['active'] ?? true;
      final type        = r['resource_type'] ?? 'Material';
      if (_types.any((t) => t.$1 == type)) {
        _selectedTypeStore = type;
      } else {
        _selectedTypeStore = 'Otro';
        // Pre-fill the custom type controller via the getter (triggers lazy init)
        _customTypeCtrl.text = type;
      }
    }
  }

  @override
  void dispose() {
    _nameCtrlStore?.dispose();
    _customTypeCtrlStore?.dispose();
    _stockCtrlStore?.dispose();
    _unitCtrlStore?.dispose();
    _costCtrlStore?.dispose();
    _priceCtrlStore?.dispose();
    _descCtrlStore?.dispose();
    super.dispose();
  }

  // ── Image upload ─────────────────────────────────────────────────────────────

  Future<void> _pickImage({required bool fromCamera}) async {
    try {
      final xfile = await ImagePicker().pickImage(
        source: fromCamera ? ImageSource.camera : ImageSource.gallery,
        imageQuality: 88, maxWidth: 1800,
      );
      if (xfile == null) return;
      setState(() => _isUploading = true);
      final bytes = await xfile.readAsBytes();
      final ext   = xfile.name.contains('.') ? xfile.name.split('.').last.toLowerCase() : 'jpg';
      final path  = 'resources/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await Supabase.instance.client.storage
          .from('business')
          .uploadBinary(path, bytes, fileOptions: const FileOptions(upsert: true));
      final url = Supabase.instance.client.storage.from('business').getPublicUrl(path);
      if (mounted) setState(() { _imageUrl = url; _isUploading = false; });
    } catch (e) {
      if (mounted) {
        setState(() => _isUploading = false);
        AppToast.showError(context, title: 'Error al subir imagen', description: e.toString());
      }
    }
  }

  void _showImagePicker(Color bg) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(color: bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(20))),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 36, height: 4, margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(color: CkColors.neutral300, borderRadius: BorderRadius.circular(2))),
          if (!kIsWeb)
            _pickerTile(ctx, HugeIcons.strokeRoundedCamera01, 'Tomar foto', () => _pickImage(fromCamera: true)),
          _pickerTile(ctx, HugeIcons.strokeRoundedImageAdd01, 'Elegir de galería', () => _pickImage(fromCamera: false)),
          if (_imageUrl.isNotEmpty)
            _pickerTile(ctx, HugeIcons.strokeRoundedDelete01, 'Eliminar imagen',
              () => setState(() => _imageUrl = ''), color: CkColors.error500),
        ]),
      ),
    );
  }

  Widget _pickerTile(BuildContext ctx, IconData icon, String label, VoidCallback onTap, {Color? color}) =>
    ListTile(
      leading: Icon(icon, color: color),
      title: Text(label, style: TextStyle(color: color)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onTap: () { Navigator.pop(ctx); onTap(); },
    );

  // ── Build ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg          = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final fillColor   = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final textColor   = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final subColor    = isDark ? CkColors.neutral400 : CkColors.neutral600;
    final borderColor = isDark ? CkBnk.bnk1 : CkColors.neutral200;
    final isEditing   = widget.resourceToEdit != null;
    final imageUrl    = _imageUrl; // safe local copy from getter

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => FocusScope.of(context).unfocus(),
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(children: [
            // Handle
            Container(width: 40, height: 4,
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              decoration: BoxDecoration(color: CkColors.neutral300, borderRadius: BorderRadius.circular(2))),

            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 16, 8),
              child: Row(children: [
                IconButton(
                  icon: Icon(HugeIcons.strokeRoundedCancel01, color: textColor),
                  onPressed: _isSaving ? null : () => Navigator.pop(context),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    isEditing ? 'Editar recurso' : 'Nuevo recurso',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700,
                      color: textColor, fontFamily: 'GoogleSansFlex'),
                  ),
                ),
                _saveButton(textColor),
              ]),
            ),

            Divider(height: 1, color: borderColor),

            // Scrollable body
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

                  // Image picker hero
                  Center(
                    child: GestureDetector(
                      onTap: () => _showImagePicker(bg),
                      child: Stack(children: [
                        Container(
                          width: 110, height: 110,
                          decoration: BoxDecoration(
                            color: fillColor,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: borderColor, width: 1.5),
                          ),
                          child: imageUrl.isNotEmpty
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(18),
                                  child: Image.network(imageUrl, width: 110, height: 110,
                                    fit: BoxFit.cover,
                                    errorBuilder: (ctx, e, s) => _photoPlaceholder(subColor)),
                                )
                              : _photoPlaceholder(subColor),
                        ),
                        if (_isUploading)
                          Positioned.fill(child: Container(
                            decoration: BoxDecoration(color: CkColors.black45, borderRadius: BorderRadius.circular(20)),
                            child: const Center(child: CircularProgressIndicator(color: CkColors.neutral0, strokeWidth: 2)),
                          )),
                        Positioned(bottom: 6, right: 6,
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: isDark ? CkColors.neutral700 : CkColors.neutral0,
                              shape: BoxShape.circle,
                              boxShadow: [BoxShadow(color: CkColors.black26, blurRadius: 4)],
                            ),
                            child: Icon(HugeIcons.strokeRoundedCamera01, size: 14,
                              color: isDark ? CkColors.neutral0 : CkColors.neutral800),
                          )),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Name
                  _label('Nombre del recurso *', textColor),
                  _field(controller: _nameCtrl, hint: 'Ej: Sala de juntas A',
                    fillColor: fillColor, textColor: textColor),
                  const SizedBox(height: 20),

                  // Type grid
                  _label('Tipo de recurso *', textColor),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8,
                    children: [for (final t in _types) _typeChip(t, isDark)]),
                  if (_selectedType == 'Otro') ...[
                    const SizedBox(height: 10),
                    _field(controller: _customTypeCtrl, hint: 'Ej: Proyector 4K',
                      fillColor: fillColor, textColor: textColor),
                  ],
                  const SizedBox(height: 20),

                  // Description
                  _label('Descripción (opcional)', textColor),
                  _field(controller: _descCtrl, hint: 'Notas sobre este recurso...',
                    fillColor: fillColor, textColor: textColor, maxLines: 2),
                  const SizedBox(height: 20),

                  // Inventory (Material only)
                  if (_isMaterial) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: fillColor.withAlpha(isDark ? 180 : 255),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: CkColors.primary500.withAlpha(30),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(HugeIcons.strokeRoundedPackage, size: 16, color: CkColors.primary500),
                          ),
                          const SizedBox(width: 10),
                          Text('Inventario', style: TextStyle(fontSize: 14,
                            fontWeight: FontWeight.w700, color: textColor, fontFamily: 'GoogleSansFlex')),
                          const SizedBox(width: 6),
                          Text('Solo materiales', style: TextStyle(fontSize: 12, color: subColor, fontFamily: 'GoogleSansFlex')),
                        ]),
                        const SizedBox(height: 14),
                        Row(children: [
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            _label('Stock', textColor),
                            _field(controller: _stockCtrl, hint: 'Ej: 25',
                              fillColor: isDark ? CkColors.neutral700 : CkColors.neutral200,
                              textColor: textColor,
                              keyboardType: TextInputType.number,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly]),
                          ])),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            _label('Unidad', textColor),
                            _field(controller: _unitCtrl, hint: 'und, kg, m…',
                              fillColor: isDark ? CkColors.neutral700 : CkColors.neutral200,
                              textColor: textColor),
                          ])),
                        ]),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            _label('Costo unitario (\$)', textColor),
                            _field(controller: _costCtrl, hint: '0.00',
                              fillColor: isDark ? CkColors.neutral700 : CkColors.neutral200,
                              textColor: textColor,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true)),
                          ])),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            _label('Precio cliente (\$)', textColor),
                            _field(controller: _priceCtrl, hint: '0.00',
                              fillColor: isDark ? CkColors.neutral700 : CkColors.neutral200,
                              textColor: textColor,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true)),
                          ])),
                        ]),
                      ]),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Active toggle
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: fillColor,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Disponible / Activo',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
                            color: textColor, fontFamily: 'GoogleSansFlex')),
                        const SizedBox(height: 2),
                        Text('Si está desactivado no se puede asignar.',
                          style: TextStyle(fontSize: 12, color: subColor, fontFamily: 'GoogleSansFlex')),
                      ])),
                      Switch.adaptive(
                        value: _isActive,
                        onChanged: _isSaving ? null : (v) => setState(() => _isActive = v),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 24),

                  // Bottom save button
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: (_isSaving || _isUploading || !_isFormValid) ? null : _saveResource,
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: _isSaving
                          ? const SizedBox(width: 20, height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: CkColors.neutral0))
                          : Text(isEditing ? 'Guardar cambios' : 'Crear recurso',
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────

  Widget _photoPlaceholder(Color color) => Center(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(HugeIcons.strokeRoundedImageAdd01, size: 32, color: color),
      const SizedBox(height: 4),
      Text('Foto', style: TextStyle(fontSize: 11, color: color, fontFamily: 'GoogleSansFlex')),
    ]),
  );

  Widget _label(String text, Color color) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
      color: color, fontFamily: 'GoogleSansFlex')),
  );

  Widget _field({
    required TextEditingController controller,
    required String hint,
    required Color fillColor,
    required Color textColor,
    int maxLines = 1,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
  }) => TextField(
    controller: controller,
    maxLines: maxLines,
    keyboardType: keyboardType,
    inputFormatters: inputFormatters,
    style: TextStyle(color: textColor, fontFamily: 'GoogleSansFlex', fontSize: 14),
    decoration: InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: CkColors.neutral500, fontFamily: 'GoogleSansFlex'),
      filled: true,
      fillColor: fillColor,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: CkColors.primary500, width: 1.5),
      ),
    ),
  );

  Widget _typeChip((String, IconData, Color) type, bool isDark) {
    final selected = _selectedType == type.$1;
    return GestureDetector(
      onTap: () => setState(() {
        _selectedType = type.$1;
        if (type.$1 != 'Otro') _customTypeCtrlStore?.clear();
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? type.$3.withAlpha(isDark ? 50 : 30) : (isDark ? CkBnk.bnk1 : CkColors.neutral100),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? type.$3 : (isDark ? CkColors.neutral700 : CkColors.neutral200),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(type.$2, size: 15, color: selected ? type.$3 : CkColors.neutral500),
          const SizedBox(width: 6),
          Text(type.$1, style: TextStyle(
            fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'GoogleSansFlex',
            color: selected ? type.$3 : (isDark ? CkColors.white70 : CkColors.neutral800),
          )),
        ]),
      ),
    );
  }

  Widget _saveButton(Color textColor) {
    if (_isSaving || _isUploading) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: SizedBox(width: 20, height: 20,
          child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    return FilledButton(
      onPressed: _isFormValid ? _saveResource : null,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      child: Text(widget.resourceToEdit != null ? 'Guardar' : 'Crear',
        style: const TextStyle(fontWeight: FontWeight.w600)),
    );
  }

  // ── Save ──────────────────────────────────────────────────────────────────────

  Future<void> _saveResource() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;

    final businessData = ref.read(businessProvider).value;
    final rawId = businessData?.businessProfile?['id'];
    if (rawId == null) {
      AppToast.showError(context, title: 'Error', description: 'No se encontró el negocio.');
      return;
    }
    final intId = rawId is int ? rawId : int.tryParse('$rawId') ?? 0;
    final type  = _selectedType == 'Otro' ? _customTypeCtrl.text.trim() : _selectedType;

    final unitText  = _unitCtrlStore?.text.trim() ?? '';
    final costText  = _costCtrlStore?.text.trim() ?? '';
    final priceText = _priceCtrlStore?.text.trim() ?? '';
    final descText  = _descCtrlStore?.text.trim() ?? '';

    // Only columns that exist in the resources table
    final payload = <String, dynamic>{
      'name': name,
      'resource_type': type,
      'active': _isActive,
      'track_stock': _isMaterial,
      'stock_quantity': _isMaterial ? (int.tryParse(_stockCtrlStore?.text.trim() ?? '') ?? 0) : 0,
      'service_time': {
        'monday': '09:00 - 17:00', 'tuesday': '09:00 - 17:00',
        'wednesday': '09:00 - 17:00', 'thursday': '09:00 - 17:00',
        'friday': '09:00 - 17:00', 'saturday': 'Closed', 'sunday': 'Closed',
      },
      if (_imageUrl.isNotEmpty)  'profile_image': _imageUrl,
      if (descText.isNotEmpty)   'description': descText,
      if (_isMaterial) ...{
        if (unitText.isNotEmpty)  'unit': unitText,
        if (costText.isNotEmpty)  'unit_cost_cents':  _toCents(costText),
        if (priceText.isNotEmpty) 'unit_price_cents': _toCents(priceText),
      },
    };

    setState(() => _isSaving = true);
    try {
      final db = Supabase.instance.client;
      if (widget.resourceToEdit != null) {
        await db.from('resources')
            .update(payload)
            .eq('id', widget.resourceToEdit!['id'] as int);
        if (!mounted) return;
        ref.invalidate(businessProvider);
        AppToast.show(context, title: 'Recurso actualizado');
        Navigator.pop(context);
      } else {
        payload['business_id'] = intId;
        final result = await db.from('resources').insert(payload).select().single();
        if (!mounted) return;
        // Also invalidate so catalog refreshes
        ref.invalidate(businessProvider);
        AppToast.show(context, title: 'Recurso "${result['name']}" creado');
        Navigator.pop(context);
      }
    } catch (e) {
      if (!mounted) return;
      String msg = e.toString();
      // Extract Supabase error message when possible
      if (msg.contains('message')) {
        final match = RegExp(r'"message":"([^"]+)"').firstMatch(msg);
        if (match != null) msg = match.group(1)!;
      }
      AppToast.showError(context,
        title: 'Error guardando recurso',
        description: msg.length > 150 ? '${msg.substring(0, 150)}…' : msg);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String _centsToText(dynamic cents) {
    final n = cents is num ? cents.toInt() : int.tryParse('$cents');
    if (n == null) return '';
    return (n / 100.0).toStringAsFixed(2);
  }

  int _toCents(String text) {
    final v = double.tryParse(text.replaceAll(',', '.').replaceAll(RegExp(r'[^0-9\.]'), '')) ?? 0;
    return (v * 100).round();
  }
}
