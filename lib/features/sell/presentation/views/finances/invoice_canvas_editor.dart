import 'dart:convert';
import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../../core/network/api_client.dart';
import 'invoice_creator_page.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ── Canvas logical size (A4 portrait ratio) ───────────────────────────────────
const _cW = 390.0;
const _cH = 552.0;
const _prefsKey = 'invoice_canvas_template_v3';
const _handleSz = 14.0;
const _minW = 24.0;
const _minH = 12.0;
const _kToolbarW = 52.0;
const _kPanelW = 220.0;

// ── Design tokens — always dark workspace ─────────────────────────────────────
const _bg      = CkColors.neutral900;
const _panel   = CkColors.neutral900;
const _card    = CkColors.neutral800;
const _border  = CkColors.neutral800;
const _accent  = CkColors.primary500;
const _accentL = CkColors.primary400;
const _green   = CkColors.success500;
const _red     = CkColors.error500;
const _txtPri  = CkColors.neutral200;
const _txtSub  = CkColors.neutral500;

// ── Required element types ────────────────────────────────────────────────────
const _requiredTypes = {
  CanvasElemType.header, CanvasElemType.bizInfo, CanvasElemType.clientInfo,
  CanvasElemType.invoiceDetails, CanvasElemType.itemsTable, CanvasElemType.totals,
};

// ── Font families ─────────────────────────────────────────────────────────────
const _fontFamilies = [
  'Inter', 'Outfit', 'Poppins', 'Montserrat', 'Raleway',
  'Lato', 'Roboto', 'Merriweather', 'Playfair Display',
  'Dancing Script', 'Oswald', 'Nunito',
];

// ── Element types ─────────────────────────────────────────────────────────────
enum CanvasElemType {
  header, bizInfo, clientInfo, invoiceDetails, itemsTable, totals,
  notes, customText, signatureLine,
  rectangle, circle, divider,
  image,
}

class _ElemDef {
  final String label;
  final IconData icon;
  final Color color;
  final double dw, dh;
  final bool isRequired;
  _ElemDef({required this.label, required this.icon, required this.color,
    required this.dw, required this.dh, this.isRequired = false});
}

final _defs = <CanvasElemType, _ElemDef>{
  CanvasElemType.header:         _ElemDef(label: 'Encabezado',  icon: HugeIcons.strokeRoundedBuilding01,    color: CkColors.primary600, dw: _cW, dh: 72,  isRequired: true),
  CanvasElemType.bizInfo:        _ElemDef(label: 'Emisor',      icon: HugeIcons.strokeRoundedContact01,     color: CkColors.info500, dw: 185, dh: 80,  isRequired: true),
  CanvasElemType.clientInfo:     _ElemDef(label: 'Cliente',     icon: HugeIcons.strokeRoundedUser,          color: CkColors.success500, dw: 185, dh: 80,  isRequired: true),
  CanvasElemType.invoiceDetails: _ElemDef(label: 'N°/Fecha',    icon: HugeIcons.strokeRoundedCalendar01,    color: CkColors.secondary600, dw: _cW, dh: 48,  isRequired: true),
  CanvasElemType.itemsTable:     _ElemDef(label: 'Tabla Items', icon: HugeIcons.strokeRoundedMenu01,        color: CkColors.success500, dw: _cW, dh: 160, isRequired: true),
  CanvasElemType.totals:         _ElemDef(label: 'Totales',     icon: HugeIcons.strokeRoundedCalculator,    color: CkColors.warning500, dw: 180, dh: 96,  isRequired: true),
  CanvasElemType.notes:          _ElemDef(label: 'Notas',       icon: HugeIcons.strokeRoundedNote01,        color: CkColors.warning500, dw: _cW, dh: 44),
  CanvasElemType.customText:     _ElemDef(label: 'Texto',       icon: HugeIcons.strokeRoundedTextFont,      color: CkColors.secondary500, dw: 160, dh: 40),
  CanvasElemType.signatureLine:  _ElemDef(label: 'Firma',       icon: HugeIcons.strokeRoundedPen01,         color: CkColors.neutral500, dw: 180, dh: 56),
  CanvasElemType.rectangle:      _ElemDef(label: 'Rect.',       icon: HugeIcons.strokeRoundedSquare,        color: CkColors.neutral500, dw: 120, dh: 60),
  CanvasElemType.circle:         _ElemDef(label: 'Círculo',     icon: HugeIcons.strokeRoundedCircle,        color: CkColors.neutral500, dw: 70,  dh: 70),
  CanvasElemType.divider:        _ElemDef(label: 'Línea',       icon: HugeIcons.strokeRoundedPercentCircle, color: CkColors.neutral500, dw: _cW, dh: 10),
  CanvasElemType.image:          _ElemDef(label: 'Imagen',      icon: HugeIcons.strokeRoundedImage01,       color: CkColors.info500, dw: 120, dh: 120),
};

enum _ResizeDir { tl, tr, bl, br }

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODEL
// ─────────────────────────────────────────────────────────────────────────────
class CanvasElem {
  final String id;
  final CanvasElemType type;
  double x, y, w, h;
  Color accentColor;
  double bgOpacity;
  bool showBorder;
  Color borderColor;
  double borderWidth;
  double cornerRadius;
  String? customText;
  String? imageUrl;
  String fontFamily;
  double fontSize;
  bool boldText, italicText;
  TextAlign textAlign;
  Color textColor;

  CanvasElem({
    required this.id, required this.type,
    required this.x, required this.y, required this.w, required this.h,
    required this.accentColor,
    this.bgOpacity = 0.07, this.showBorder = false,
    Color? borderColor, this.borderWidth = 1.5, this.cornerRadius = 0,
    this.customText, this.imageUrl, this.fontFamily = 'Inter',
    this.fontSize = 12, this.boldText = false, this.italicText = false,
    this.textAlign = TextAlign.left,
    Color? textColor,
  }) : borderColor = borderColor ?? accentColor,
       textColor = textColor ?? CkColors.neutral800;

  Map<String, dynamic> toJson() => {
    'id': id, 'type': type.name, 'x': x, 'y': y, 'w': w, 'h': h,
    'color': accentColor.toARGB32(), 'bgOpacity': bgOpacity,
    'showBorder': showBorder, 'borderColor': borderColor.toARGB32(),
    'borderWidth': borderWidth, 'cornerRadius': cornerRadius,
    'text': customText, 'imageUrl': imageUrl, 'fontFamily': fontFamily,
    'fontSize': fontSize, 'bold': boldText, 'italic': italicText,
    'align': textAlign.index,
    'textColor': textColor.toARGB32(),
  };

  factory CanvasElem.fromJson(Map<String, dynamic> j) => CanvasElem(
    id: j['id'] as String,
    type: CanvasElemType.values.firstWhere((e) => e.name == j['type'],
      orElse: () => CanvasElemType.customText),
    x: (j['x'] as num).toDouble(), y: (j['y'] as num).toDouble(),
    w: (j['w'] as num).toDouble(), h: (j['h'] as num).toDouble(),
    accentColor: Color(j['color'] as int),
    bgOpacity: (j['bgOpacity'] as num?)?.toDouble() ?? 0.07,
    showBorder: j['showBorder'] as bool? ?? false,
    borderColor: Color(j['borderColor'] as int? ?? (j['color'] as int)),
    borderWidth: (j['borderWidth'] as num?)?.toDouble() ?? 1.5,
    cornerRadius: (j['cornerRadius'] as num?)?.toDouble() ?? 0,
    customText: j['text'] as String?,
    imageUrl: j['imageUrl'] as String?,
    fontFamily: j['fontFamily'] as String? ?? 'Inter',
    fontSize: (j['fontSize'] as num?)?.toDouble() ?? 12,
    boldText: j['bold'] as bool? ?? false,
    italicText: j['italic'] as bool? ?? false,
    textAlign: TextAlign.values[j['align'] as int? ?? 0],
    textColor: j['textColor'] != null ? Color(j['textColor'] as int) : null,
  );

  CanvasElem clone() => CanvasElem(
    id: id, type: type, x: x, y: y, w: w, h: h,
    accentColor: accentColor, bgOpacity: bgOpacity,
    showBorder: showBorder, borderColor: borderColor,
    borderWidth: borderWidth, cornerRadius: cornerRadius,
    customText: customText, imageUrl: imageUrl, fontFamily: fontFamily,
    fontSize: fontSize, boldText: boldText, italicText: italicText,
    textAlign: textAlign, textColor: textColor,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// DEFAULT LAYOUT
// ─────────────────────────────────────────────────────────────────────────────
List<CanvasElem> _buildDefaultLayout() {
  int c = 0;
  String id() => 'e${++c}';
  return [
    CanvasElem(id: id(), type: CanvasElemType.header,         x: 0,   y: 0,   w: _cW, h: 72,  accentColor: CkColors.primary600, bgOpacity: 1.0),
    CanvasElem(id: id(), type: CanvasElemType.bizInfo,        x: 0,   y: 80,  w: 185, h: 80,  accentColor: CkColors.neutral800, bgOpacity: 0.0),
    CanvasElem(id: id(), type: CanvasElemType.clientInfo,     x: 205, y: 80,  w: 185, h: 80,  accentColor: CkColors.neutral800, bgOpacity: 0.0),
    CanvasElem(id: id(), type: CanvasElemType.invoiceDetails, x: 0,   y: 168, w: _cW, h: 48,  accentColor: CkColors.primary600, bgOpacity: 0.04),
    CanvasElem(id: id(), type: CanvasElemType.divider,        x: 0,   y: 224, w: _cW, h: 4,   accentColor: CkColors.primary600),
    CanvasElem(id: id(), type: CanvasElemType.itemsTable,     x: 0,   y: 236, w: _cW, h: 160, accentColor: CkColors.primary600, bgOpacity: 0.0),
    CanvasElem(id: id(), type: CanvasElemType.totals,         x: 210, y: 404, w: 180, h: 96,  accentColor: CkColors.primary600, bgOpacity: 0.03),
    CanvasElem(id: id(), type: CanvasElemType.notes,          x: 0,   y: 508, w: _cW, h: 40,  accentColor: CkColors.neutral500, bgOpacity: 0.03),
  ];
}

// ─────────────────────────────────────────────────────────────────────────────
// CANVAS EDITOR  — main page
// ─────────────────────────────────────────────────────────────────────────────
class InvoiceCanvasEditor extends ConsumerStatefulWidget {
  final int? businessId;
  final String? styleId;
  final int? clientId;         // auto-assign template to this client after saving
  final int? designRequestId;  // mark this design request as completed after saving
  const InvoiceCanvasEditor({super.key, this.businessId, this.styleId, this.clientId, this.designRequestId});

  @override
  ConsumerState<InvoiceCanvasEditor> createState() => _InvoiceCanvasEditorState();
}

class _InvoiceCanvasEditorState extends ConsumerState<InvoiceCanvasEditor> {
  List<CanvasElem> _elements = [];
  String? _selectedId;
  bool _previewMode = false;
  bool _gridSnap = true;
  final double _gridSize = 8.0;
  final List<List<CanvasElem>> _history = [];

  // Left sidebar
  String? _activeTool; // 'bloques' | 'formas' | 'imagen' | 'plantillas'
  bool _uploadingImage = false;
  bool _savingToBackend = false;
  List<Map<String, dynamic>> _savedTemplates = [];

  // Move drag
  Offset? _moveStartGlobal;
  double _moveX0 = 0, _moveY0 = 0;
  // Resize drag
  _ResizeDir? _resizingDir;
  Offset? _resizeStartGlobal;
  double _resX0 = 0, _resY0 = 0, _resW0 = 0, _resH0 = 0;

  double _scale = 1.0;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.businessId != null) _loadTemplates();
  }

  // ── Persistence ──────────────────────────────────────────────────────────
  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw != null) {
      try {
        final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
        setState(() => _elements = list.map(CanvasElem.fromJson).toList());
        return;
      } catch (_) {}
    }
    setState(() => _elements = _buildDefaultLayout());
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(_elements.map((e) => e.toJson()).toList()));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Row(children: [
          const Icon(Icons.check_circle_rounded, color: CkColors.neutral0, size: 16),
          const SizedBox(width: 8),
          Text('Diseño guardado localmente', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600, color: CkColors.neutral0)),
        ]),
        backgroundColor: _green,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 2),
      ));
    }
  }

  Future<void> _saveToBackend() async {
    if (widget.businessId == null || _savingToBackend) return;
    // Ask for template name
    final nameCtrl = TextEditingController(text: 'Mi Plantilla');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Guardar en la nube', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 17, fontWeight: FontWeight.w800, color: _txtPri)),
        content: TextField(
          controller: nameCtrl, autofocus: true,
          style: const TextStyle(color: _txtPri),
          cursorColor: _accent,
          decoration: InputDecoration(
            labelText: 'Nombre de la plantilla',
            labelStyle: const TextStyle(color: _txtSub),
            filled: true, fillColor: _bg,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _border)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _accent)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancelar', style: TextStyle(color: _txtSub))),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, nameCtrl.text.trim()),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;

    setState(() => _savingToBackend = true);
    try {
      final api = ref.read(apiClientProvider);
      final layout = _elements.map((e) => e.toJson()).toList();
      final res = await api.post(
        '/${widget.businessId}/invoice-templates',
        body: {'name': name, 'canvas_layout': layout, 'style_id': 'canvas'},
      );

      // Auto-assign template to client if clientId was provided
      final templateId = res?['data']?['id'] as String?;
      if (templateId != null && widget.clientId != null) {
        await api.put(
          '/${widget.businessId}/clients/${widget.clientId}/default-template',
          body: {'template_id': templateId},
        );
      }

      // Mark design request as completed if designRequestId was provided
      if (templateId != null && widget.designRequestId != null) {
        await api.put(
          '/${widget.businessId}/invoice-design-requests/${widget.designRequestId}',
          body: {'status': 'completed', 'template_id': templateId},
        );
      }

      await _loadTemplates();
      if (mounted) {
        final extra = widget.clientId != null ? ' y asignada al cliente' : '';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Row(children: [
            const Icon(Icons.cloud_done_rounded, color: CkColors.neutral0, size: 16),
            const SizedBox(width: 8),
            Expanded(child: Text('Plantilla "$name" guardada$extra', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600, color: CkColors.neutral0))),
          ]),
          backgroundColor: _accent,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          duration: const Duration(seconds: 3),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error al guardar: $e', style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral0)),
          backgroundColor: _red,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
      }
    } finally {
      if (mounted) setState(() => _savingToBackend = false);
    }
  }

  Future<void> _loadTemplates() async {
    if (widget.businessId == null) return;
    try {
      final api = ref.read(apiClientProvider);
      final res = await api.get('/${widget.businessId}/invoice-canvas-templates');
      if (res != null && res['data'] is List) {
        setState(() => _savedTemplates = (res['data'] as List).cast<Map<String, dynamic>>());
      }
    } catch (_) {}
  }

  Future<void> _loadTemplate(Map<String, dynamic> template) async {
    final layout = template['canvas_layout'];
    if (layout is! List) return;
    _push();
    try {
      setState(() {
        _elements = layout.cast<Map<String, dynamic>>().map(CanvasElem.fromJson).toList();
        _selectedId = null;
        _activeTool = null;
      });
    } catch (_) {}
  }

  Future<void> _uploadImage() async {
    if (_uploadingImage) return;
    final picker = ImagePicker();
    final XFile? picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null) return;

    setState(() => _uploadingImage = true);
    try {
      final bytes = await picked.readAsBytes();
      final fileName = picked.name;
      String? url;

      if (widget.businessId != null) {
        final api = ref.read(apiClientProvider);
        final res = await api.postForm(
          '/${widget.businessId}/invoice-templates/upload-image',
          files: [http.MultipartFile.fromBytes('file', bytes, filename: fileName)],
        );
        url = res?['data']?['url'] as String?;
      }

      if (url != null) {
        _addImageElem(url);
      } else {
        // fallback: encode as base64 data URL for local-only use
        final b64 = 'data:image/jpeg;base64,${_base64Encode(bytes)}';
        _addImageElem(b64);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error al subir imagen: $e', style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral0)),
          backgroundColor: _red,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
      }
    } finally {
      if (mounted) setState(() => _uploadingImage = false);
    }
  }

  String _base64Encode(List<int> bytes) {
    // Simple chunked base64 without dart:convert import (already imported)
    return base64Encode(bytes);
  }

  void _addImageElem(String url) {
    final def = _defs[CanvasElemType.image]!;
    double y = 8;
    for (final e in _elements) { y = math.max(y, e.y + e.h + 4); }
    if (y + def.dh > _cH) y = math.max(0, _cH - def.dh - 8);
    _push();
    final elem = CanvasElem(
      id: 'e_${DateTime.now().millisecondsSinceEpoch}',
      type: CanvasElemType.image,
      x: (_cW - def.dw) / 2, y: y,
      w: def.dw, h: def.dh,
      accentColor: def.color,
      bgOpacity: 0,
      imageUrl: url,
    );
    setState(() { _elements.add(elem); _selectedId = elem.id; _activeTool = null; });
  }

  Future<void> _addImageByUrl() async {
    final ctrl = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('URL de imagen', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 17, fontWeight: FontWeight.w800, color: _txtPri)),
        content: TextField(
          controller: ctrl, autofocus: true,
          style: const TextStyle(color: _txtPri),
          cursorColor: _accent,
          decoration: InputDecoration(
            hintText: 'https://...',
            hintStyle: const TextStyle(color: _txtSub),
            filled: true, fillColor: _bg,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _border)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _accent)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancelar', style: TextStyle(color: _txtSub))),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: const Text('Agregar'),
          ),
        ],
      ),
    );
    if (url != null && url.isNotEmpty) _addImageElem(url);
  }

  // ── History ───────────────────────────────────────────────────────────────
  void _push() {
    _history.add(_elements.map((e) => e.clone()).toList());
    if (_history.length > 50) _history.removeAt(0);
  }

  void _undo() {
    if (_history.isEmpty) return;
    setState(() { _elements = _history.removeLast(); _selectedId = null; });
  }

  // ── Element ops ───────────────────────────────────────────────────────────
  void _add(CanvasElemType type) {
    final def = _defs[type]!;
    double y = 8;
    for (final e in _elements) { y = math.max(y, e.y + e.h + 4); }
    if (y + def.dh > _cH) y = math.max(0, _cH - def.dh - 8);
    _push();
    final elem = CanvasElem(
      id: 'e_${DateTime.now().millisecondsSinceEpoch}',
      type: type, x: 0, y: y, w: def.dw, h: def.dh,
      accentColor: def.color,
      showBorder: type == CanvasElemType.rectangle || type == CanvasElemType.circle,
      cornerRadius: type == CanvasElemType.rectangle ? 8 : 0,
    );
    setState(() { _elements.add(elem); _selectedId = elem.id; });
  }

  void _duplicate() {
    final s = _selected; if (s == null) return;
    _push();
    final copy = CanvasElem(
      id: 'e_${DateTime.now().millisecondsSinceEpoch}',
      type: s.type, x: math.min(s.x + 12, _cW - s.w), y: math.min(s.y + 12, _cH - s.h),
      w: s.w, h: s.h, accentColor: s.accentColor, bgOpacity: s.bgOpacity,
      showBorder: s.showBorder, borderColor: s.borderColor,
      borderWidth: s.borderWidth, cornerRadius: s.cornerRadius,
      customText: s.customText, fontFamily: s.fontFamily,
      fontSize: s.fontSize, boldText: s.boldText, italicText: s.italicText, textAlign: s.textAlign,
    );
    setState(() { _elements.add(copy); _selectedId = copy.id; });
  }

  void _delete() {
    if (_selectedId == null) return;
    _push();
    setState(() { _elements.removeWhere((e) => e.id == _selectedId); _selectedId = null; });
  }

  void _toFront() {
    if (_selectedId == null) return; _push();
    final i = _elements.indexWhere((e) => e.id == _selectedId);
    if (i < 0 || i == _elements.length - 1) return;
    final e = _elements.removeAt(i);
    setState(() => _elements.add(e));
  }

  void _toBack() {
    if (_selectedId == null) return; _push();
    final i = _elements.indexWhere((e) => e.id == _selectedId);
    if (i <= 0) return;
    final e = _elements.removeAt(i);
    setState(() => _elements.insert(0, e));
  }

  void _upOne() {
    if (_selectedId == null) return; _push();
    final i = _elements.indexWhere((e) => e.id == _selectedId);
    if (i < 0 || i >= _elements.length - 1) return;
    final e = _elements.removeAt(i);
    setState(() => _elements.insert(i + 1, e));
  }

  void _downOne() {
    if (_selectedId == null) return; _push();
    final i = _elements.indexWhere((e) => e.id == _selectedId);
    if (i <= 0) return;
    final e = _elements.removeAt(i);
    setState(() => _elements.insert(i - 1, e));
  }

  void _reset() {
    _push();
    setState(() { _elements = _buildDefaultLayout(); _selectedId = null; });
  }

  CanvasElem? get _selected =>
    _elements.cast<CanvasElem?>().firstWhere((e) => e!.id == _selectedId, orElse: () => null);

  int get _selectedZ =>
    _selectedId == null ? -1 : _elements.indexWhere((e) => e.id == _selectedId);

  // ── Validation ────────────────────────────────────────────────────────────
  Set<CanvasElemType> get _presentTypes => _elements.map((e) => e.type).toSet();
  Set<CanvasElemType> get _missingRequired => _requiredTypes.difference(_presentTypes);
  bool get _isValid => _missingRequired.isEmpty;

  // ── Move ──────────────────────────────────────────────────────────────────
  void _moveStart(CanvasElem e, DragStartDetails d) {
    if (_resizingDir != null) return;
    _push();
    _moveStartGlobal = d.globalPosition; _moveX0 = e.x; _moveY0 = e.y;
    setState(() => _selectedId = e.id);
  }

  void _moveUpdate(CanvasElem e, DragUpdateDetails d) {
    if (_moveStartGlobal == null || _resizingDir != null) return;
    double nx = (_moveX0 + (d.globalPosition.dx - _moveStartGlobal!.dx) / _scale).clamp(0.0, _cW - e.w);
    double ny = (_moveY0 + (d.globalPosition.dy - _moveStartGlobal!.dy) / _scale).clamp(0.0, _cH - e.h);
    if (_gridSnap) {
      nx = (nx / _gridSize).roundToDouble() * _gridSize;
      ny = (ny / _gridSize).roundToDouble() * _gridSize;
    }
    setState(() { e.x = nx; e.y = ny; });
  }

  void _moveEnd(DragEndDetails d) => _moveStartGlobal = null;

  // ── Resize ────────────────────────────────────────────────────────────────
  void _resizeStart(CanvasElem e, _ResizeDir dir, DragStartDetails d) {
    _resizingDir = dir; _resizeStartGlobal = d.globalPosition;
    _resX0 = e.x; _resY0 = e.y; _resW0 = e.w; _resH0 = e.h;
  }

  void _resizeUpdate(CanvasElem e, _ResizeDir dir, DragUpdateDetails d) {
    if (_resizeStartGlobal == null) return;
    final rdx = (d.globalPosition.dx - _resizeStartGlobal!.dx) / _scale;
    final rdy = (d.globalPosition.dy - _resizeStartGlobal!.dy) / _scale;
    double nx = e.x, ny = e.y, nw = e.w, nh = e.h;
    switch (dir) {
      case _ResizeDir.br: nw = math.max(_minW, _resW0 + rdx); nh = math.max(_minH, _resH0 + rdy);
      case _ResizeDir.bl:
        final dw = rdx.clamp(-_resX0, _resW0 - _minW);
        nx = _resX0 + dw; nw = _resW0 - dw; nh = math.max(_minH, _resH0 + rdy);
      case _ResizeDir.tr:
        nw = math.max(_minW, _resW0 + rdx);
        final dh = rdy.clamp(-_resY0, _resH0 - _minH);
        ny = _resY0 + dh; nh = _resH0 - dh;
      case _ResizeDir.tl:
        final dw = rdx.clamp(-_resX0, _resW0 - _minW);
        nx = _resX0 + dw; nw = _resW0 - dw;
        final dh = rdy.clamp(-_resY0, _resH0 - _minH);
        ny = _resY0 + dh; nh = _resH0 - dh;
    }
    if (_gridSnap) {
      nw = (nw / _gridSize).roundToDouble() * _gridSize;
      nh = (nh / _gridSize).roundToDouble() * _gridSize;
    }
    setState(() {
      e.x = nx.clamp(0, _cW - _minW); e.y = ny.clamp(0, _cH - _minH);
      e.w = nw.clamp(_minW, _cW); e.h = nh.clamp(_minH, _cH);
    });
  }

  void _resizeEnd(DragEndDetails d) => setState(() => _resizingDir = null);

  // ── Pickers ───────────────────────────────────────────────────────────────
  Future<void> _pickColor(CanvasElem elem, {bool isBorder = false, bool isText = false}) async {
    final initial = isText ? elem.textColor : (isBorder ? elem.borderColor : elem.accentColor);
    final result = await showModalBottomSheet<Color>(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (ctx) => _ColorPickerSheet(initial: initial),
    );
    if (result != null) setState(() {
      if (isText) { elem.textColor = result; }
      else if (isBorder) { elem.borderColor = result; }
      else { elem.accentColor = result; }
    });
  }

  Future<void> _pickFont(CanvasElem elem) async {
    final result = await showModalBottomSheet<String>(
      context: context, backgroundColor: Colors.transparent,
      builder: (ctx) => _FontPickerSheet(current: elem.fontFamily),
    );
    if (result != null) setState(() => elem.fontFamily = result);
  }

  // ── Use template ──────────────────────────────────────────────────────────
  Future<void> _useTemplate() async {
    if (!_isValid) { _showMissingDialog(); return; }
    await _save();
    if (!mounted) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => InvoiceCreatorPage(
        styleId: widget.styleId ?? 'connek',
        canvasLayout: _elements.map((e) => e.toJson()).toList(),
      ),
    ));
  }

  void _showMissingDialog() {
    final missing = _missingRequired.map((t) => _defs[t]!.label).join(', ');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Faltan bloques requeridos',
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 17, fontWeight: FontWeight.w800, color: _txtPri)),
        content: Text('Agrega estos bloques antes de usar la plantilla:\n\n$missing',
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: _txtSub)),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text('Entendido', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  void _showResetDialog() {
    showDialog(context: context, builder: (c) => AlertDialog(
      backgroundColor: _card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('Restablecer diseño', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 17, fontWeight: FontWeight.w800, color: _txtPri)),
      content: Text('¿Volver al diseño por defecto? Se perderán tus cambios.', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: _txtSub)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text('Cancelar', style: TextStyle(color: _txtSub))),
        FilledButton(
          onPressed: () { Navigator.pop(c); _reset(); },
          style: FilledButton.styleFrom(backgroundColor: _red),
          child: Text('Restablecer', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700)),
        ),
      ],
    ));
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(child: Column(children: [
        _buildTopBar(),
        Expanded(child: Stack(children: [
          // Row: left toolbar + canvas
          Row(children: [
            if (!_previewMode)
              _LeftToolbar(
                activeTool: _activeTool,
                onTap: (t) => setState(() => _activeTool = _activeTool == t ? null : t),
              ),
            Expanded(child: _buildCanvasArea()),
          ]),
          // Sliding tool panel (overlays the canvas from the left)
          if (_activeTool != null && !_previewMode)
            Positioned(
              left: _kToolbarW, top: 0, bottom: 0,
              child: _ToolPanel(
                activeTool: _activeTool!,
                presentTypes: _presentTypes,
                onAdd: (t) { _add(t); setState(() => _activeTool = null); },
                onUploadImage: _uploadImage,
                onAddImageByUrl: _addImageByUrl,
                onClose: () => setState(() => _activeTool = null),
                savedTemplates: _savedTemplates,
                onSaveToBackend: _saveToBackend,
                onLoadTemplate: _loadTemplate,
                uploadingImage: _uploadingImage,
              ),
            ),
          // Properties drawer overlays bottom when element is selected
          if (_selected != null && !_previewMode)
            Positioned(
              left: 0, right: 0, bottom: 0,
              child: _PropertiesDrawer(
                key: ValueKey(_selectedId),
                elem: _selected!,
                elemZ: _selectedZ,
                total: _elements.length,
                onDelete: _delete,
                onDuplicate: _duplicate,
                onToFront: _toFront, onToBack: _toBack,
                onUpOne: _upOne, onDownOne: _downOne,
                onPickColor: () => _pickColor(_selected!),
                onPickBorderColor: () => _pickColor(_selected!, isBorder: true),
                onPickTextColor: () => _pickColor(_selected!, isText: true),
                onPickFont: () => _pickFont(_selected!),
                onChanged: () => setState(() {}),
              ),
            ),
        ])),
        _CtaButton(
          isValid: _isValid,
          missingCount: _missingRequired.length,
          onUse: _useTemplate,
        ),
      ])),
    );
  }

  // ── Top bar ───────────────────────────────────────────────────────────────
  Widget _buildTopBar() {
    return Container(
      height: 54,
      decoration: BoxDecoration(
        color: _panel,
        border: Border(bottom: BorderSide(color: _border, width: 0.5)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(children: [
        _topBtn(Icons.arrow_back_ios_new_rounded, () => Navigator.pop(context), tooltip: 'Atrás'),
        const SizedBox(width: 10),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Diseñador de Facturas',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w800, color: _txtPri, letterSpacing: -0.3)),
            Text(_previewMode ? 'Vista previa — aspecto real del PDF' : 'Arrastra · redimensiona · personaliza libremente',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: _txtSub)),
          ],
        )),
        Container(width: 1, height: 22, color: _border, margin: const EdgeInsets.symmetric(horizontal: 8)),
        if (!_previewMode) ...[
          _topBtn(
            Icons.grid_4x4_rounded,
            () => setState(() => _gridSnap = !_gridSnap),
            active: _gridSnap, tooltip: 'Grilla magnética',
          ),
          const SizedBox(width: 4),
          _topBtn(
            Icons.undo_rounded,
            _history.isEmpty ? null : _undo,
            tooltip: 'Deshacer',
          ),
          const SizedBox(width: 8),
        ],
        // Preview toggle
        GestureDetector(
          onTap: () => setState(() { _previewMode = !_previewMode; _selectedId = null; }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: _previewMode ? _accent : _card,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: _previewMode ? _accent : _border),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(_previewMode ? Icons.edit_rounded : Icons.visibility_rounded,
                size: 13, color: _previewMode ? CkColors.neutral0 : _accentL),
              const SizedBox(width: 5),
              Text(_previewMode ? 'Editar' : 'Preview',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700,
                  color: _previewMode ? CkColors.neutral0 : _accentL)),
            ]),
          ),
        ),
        const SizedBox(width: 6),
        // Save
        GestureDetector(
          onTap: _save,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [CkColors.success500, CkColors.success600]),
              borderRadius: BorderRadius.circular(9),
              boxShadow: [BoxShadow(color: _green.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.save_alt_rounded, size: 13, color: CkColors.neutral0),
              const SizedBox(width: 5),
              Text('Guardar', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700, color: CkColors.neutral0)),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _topBtn(IconData icon, VoidCallback? onTap, {bool active = false, String tooltip = ''}) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedOpacity(
          opacity: onTap == null ? 0.3 : 1.0,
          duration: const Duration(milliseconds: 150),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 34, height: 34,
            decoration: BoxDecoration(
              color: active ? _accent.withValues(alpha: 0.18) : _card,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: active ? _accent.withValues(alpha: 0.5) : _border),
            ),
            child: Icon(icon, size: 15, color: active ? _accentL : _txtSub),
          ),
        ),
      ),
    );
  }

  // ── Canvas area ───────────────────────────────────────────────────────────
  Widget _buildCanvasArea() {
    return LayoutBuilder(builder: (ctx, constraints) {
      const pad = 20.0;
      final displayW = math.min(constraints.maxWidth - pad * 2, _cW);
      _scale = displayW / _cW;
      final displayH = _cH * _scale;

      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () { if (!_previewMode) setState(() => _selectedId = null); },
        child: Container(
          color: _bg,
          width: double.infinity,
          height: double.infinity,
          child: Stack(children: [
            // Dot grid workspace background
            Positioned.fill(child: CustomPaint(painter: _DotGridPainter())),
            // Scrollable canvas
            SingleChildScrollView(
              padding: const EdgeInsets.all(pad),
              child: Center(child: SizedBox(
                width: displayW,
                height: displayH,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Paper
                    Positioned.fill(child: Container(
                      decoration: BoxDecoration(
                        color: CkColors.neutral0,
                        borderRadius: BorderRadius.circular(3),
                        boxShadow: [
                          BoxShadow(color: CkColors.neutral1000.withValues(alpha: 0.55), blurRadius: 50, offset: const Offset(0, 20), spreadRadius: -5),
                          BoxShadow(color: _accent.withValues(alpha: 0.06), blurRadius: 80, spreadRadius: 8),
                        ],
                      ),
                    )),
                    // Grid lines on paper
                    if (_gridSnap && !_previewMode)
                      Positioned.fill(child: CustomPaint(painter: _GridPainter(gs: _gridSize * _scale))),
                    // Elements
                    ..._elements.asMap().entries.map((entry) => _buildElem(entry.value, entry.key)),
                    // Resize handles
                    if (_selected != null && !_previewMode)
                      ..._buildResizeHandles(_selected!),
                  ],
                ),
              )),
            ),
          ]),
        ),
      );
    });
  }

  Widget _buildElem(CanvasElem e, int zIdx) {
    final isSelected = e.id == _selectedId && !_previewMode;
    return Positioned(
      left: e.x * _scale, top: e.y * _scale,
      width: e.w * _scale, height: e.h * _scale,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () { if (!_previewMode) setState(() => _selectedId = e.id); },
        onPanStart: _previewMode ? null : (d) => _moveStart(e, d),
        onPanUpdate: _previewMode ? null : (d) => _moveUpdate(e, d),
        onPanEnd: _previewMode ? null : _moveEnd,
        onDoubleTap: (!_previewMode && e.type == CanvasElemType.customText) ? () async {
          final ctrl = TextEditingController(text: e.customText ?? '');
          final res = await showDialog<String>(
            context: context,
            builder: (ctx) => AlertDialog(
              backgroundColor: _card,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Text('Texto libre', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 17, fontWeight: FontWeight.w800, color: _txtPri)),
              content: TextField(
                controller: ctrl, maxLines: 5, autofocus: true,
                style: const TextStyle(color: _txtPri),
                cursorColor: _accent,
                decoration: InputDecoration(
                  hintText: 'Escribe aquí...',
                  hintStyle: const TextStyle(color: _txtSub),
                  filled: true, fillColor: _bg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _border)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _accent)),
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancelar', style: TextStyle(color: _txtSub))),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, ctrl.text),
                  style: FilledButton.styleFrom(backgroundColor: _accent),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
          if (res != null) setState(() => e.customText = res);
        } : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 80),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(2),
            border: isSelected ? Border.all(color: _accent, width: 1.5) : null,
            boxShadow: isSelected ? [BoxShadow(color: _accent.withValues(alpha: 0.3), blurRadius: 8, spreadRadius: 1)] : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: _previewMode
              ? _PreviewElem(elem: e, scale: _scale)
              : _EditElem(elem: e, scale: _scale, zIdx: zIdx, isSelected: isSelected),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildResizeHandles(CanvasElem e) {
    final h = _handleSz / 2;
    final ex = e.x * _scale, ey = e.y * _scale, ew = e.w * _scale, eh = e.h * _scale;
    return [
      _handle(ex - h, ey - h, _ResizeDir.tl, e),
      _handle(ex + ew - h, ey - h, _ResizeDir.tr, e),
      _handle(ex - h, ey + eh - h, _ResizeDir.bl, e),
      _handle(ex + ew - h, ey + eh - h, _ResizeDir.br, e),
    ];
  }

  Widget _handle(double l, double t, _ResizeDir dir, CanvasElem e) => Positioned(
    left: l, top: t,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (d) => _resizeStart(e, dir, d),
      onPanUpdate: (d) => _resizeUpdate(e, dir, d),
      onPanEnd: _resizeEnd,
      child: Container(
        width: _handleSz, height: _handleSz,
        decoration: BoxDecoration(
          color: _accent,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: CkColors.neutral0, width: 1.5),
          boxShadow: [BoxShadow(color: _accent.withValues(alpha: 0.6), blurRadius: 6)],
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// PROPERTIES DRAWER — slides up from bottom when element is selected
// ─────────────────────────────────────────────────────────────────────────────
class _PropertiesDrawer extends StatefulWidget {
  final CanvasElem elem;
  final int elemZ, total;
  final VoidCallback onDelete, onDuplicate, onToFront, onToBack, onUpOne, onDownOne;
  final VoidCallback onPickColor, onPickBorderColor, onPickTextColor, onPickFont, onChanged;

  const _PropertiesDrawer({
    super.key,
    required this.elem, required this.elemZ, required this.total,
    required this.onDelete, required this.onDuplicate,
    required this.onToFront, required this.onToBack,
    required this.onUpOne, required this.onDownOne,
    required this.onPickColor, required this.onPickBorderColor,
    required this.onPickTextColor, required this.onPickFont,
    required this.onChanged,
  });

  @override
  State<_PropertiesDrawer> createState() => _PropertiesDrawerState();
}

class _PropertiesDrawerState extends State<_PropertiesDrawer>
    with SingleTickerProviderStateMixin {
  late TabController _tab;

  CanvasElem get e => widget.elem;
  bool get _isText => e.type == CanvasElemType.customText;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: _isText ? 3 : 2, vsync: this);
  }

  @override
  void dispose() { _tab.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final def = _defs[e.type]!;
    return Container(
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(top: BorderSide(color: _border, width: 0.5)),
        boxShadow: [BoxShadow(color: CkColors.neutral1000.withValues(alpha: 0.7), blurRadius: 30, offset: const Offset(0, -8))],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // Drag handle
        Center(child: Container(
          margin: const EdgeInsets.only(top: 8),
          width: 40, height: 4,
          decoration: BoxDecoration(color: _border, borderRadius: BorderRadius.circular(2)),
        )),
        // Header: type badge + layer info + actions
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: def.color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: def.color.withValues(alpha: 0.3)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(def.icon, size: 11, color: def.color),
                const SizedBox(width: 5),
                Text(def.label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700, color: def.color)),
              ]),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(6), border: Border.all(color: _border)),
              child: Text('Z: ${widget.elemZ + 1}/${widget.total}',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w600, color: _txtSub)),
            ),
            const Spacer(),
            _actionBtn(Icons.flip_to_back_rounded, widget.onToBack, 'Al fondo'),
            _actionBtn(Icons.arrow_downward_rounded, widget.onDownOne, 'Bajar'),
            _actionBtn(Icons.arrow_upward_rounded, widget.onUpOne, 'Subir'),
            _actionBtn(Icons.flip_to_front_rounded, widget.onToFront, 'Al frente'),
            Container(width: 1, height: 16, color: _border, margin: const EdgeInsets.symmetric(horizontal: 4)),
            _actionBtn(Icons.copy_rounded, widget.onDuplicate, 'Duplicar'),
            _actionBtn(Icons.delete_outline_rounded, widget.onDelete, 'Eliminar', color: _red),
          ]),
        ),
        // Tabs
        TabBar(
          controller: _tab,
          labelStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700),
          labelColor: _accentL,
          unselectedLabelColor: _txtSub,
          indicatorColor: _accent,
          indicatorSize: TabBarIndicatorSize.label,
          indicatorWeight: 2,
          dividerColor: _border,
          tabs: [
            const Tab(text: 'Posición'),
            const Tab(text: 'Estilo'),
            if (_isText) const Tab(text: 'Texto'),
          ],
        ),
        // Tab views
        SizedBox(
          height: 100,
          child: TabBarView(
            controller: _tab,
            children: [
              _positionTab(),
              _styleTab(),
              if (_isText) _textTab(),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ]),
    );
  }

  Widget _positionTab() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
    child: Row(children: [
      _numField('X', e.x, (v) { e.x = v.clamp(0, _cW - e.w); widget.onChanged(); }),
      const SizedBox(width: 8),
      _numField('Y', e.y, (v) { e.y = v.clamp(0, _cH - e.h); widget.onChanged(); }),
      const SizedBox(width: 8),
      _numField('W', e.w, (v) { e.w = v.clamp(_minW, _cW - e.x); widget.onChanged(); }),
      const SizedBox(width: 8),
      _numField('H', e.h, (v) { e.h = v.clamp(_minH, _cH - e.y); widget.onChanged(); }),
    ]),
  );

  Widget _styleTab() => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        _colorDot('Relleno', e.accentColor, widget.onPickColor),
        const SizedBox(width: 6),
        _colorDot('Texto', e.textColor, widget.onPickTextColor),
        const SizedBox(width: 6),
        _colorDot('Borde', e.borderColor, widget.onPickBorderColor),
        const SizedBox(width: 6),
        _toggleBtn(Icons.border_all_rounded, e.showBorder, (v) { e.showBorder = v; widget.onChanged(); }, label: 'Borde'),
        const SizedBox(width: 12),
        const Icon(Icons.opacity_rounded, size: 13, color: _txtSub),
        const SizedBox(width: 4),
        Expanded(child: SliderTheme(
          data: SliderThemeData(trackHeight: 3, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7), overlayShape: const RoundSliderOverlayShape(overlayRadius: 12), activeTrackColor: e.accentColor, inactiveTrackColor: _border, thumbColor: CkColors.neutral0, overlayColor: e.accentColor.withValues(alpha: 0.2)),
          child: Slider(value: e.bgOpacity.clamp(0.0, 1.0), min: 0, max: 1,
            onChanged: (v) { e.bgOpacity = v; widget.onChanged(); }),
        )),
        Text('${(e.bgOpacity * 100).round()}%', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: _txtSub)),
      ]),
      if (e.type == CanvasElemType.rectangle) ...[
        const SizedBox(height: 8),
        Row(children: [
          const Icon(Icons.rounded_corner_rounded, size: 13, color: _txtSub),
          const SizedBox(width: 6),
          Text('Radio', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: _txtSub)),
          Expanded(child: SliderTheme(
            data: SliderThemeData(trackHeight: 3, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7), overlayShape: const RoundSliderOverlayShape(overlayRadius: 12), activeTrackColor: e.accentColor, inactiveTrackColor: _border, thumbColor: CkColors.neutral0, overlayColor: e.accentColor.withValues(alpha: 0.2)),
            child: Slider(value: e.cornerRadius.clamp(0.0, 40.0), min: 0, max: 40,
              onChanged: (v) { e.cornerRadius = v; widget.onChanged(); }),
          )),
          Text('${e.cornerRadius.round()}px', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: _txtSub)),
        ]),
      ],
    ]),
  );

  Widget _textTab() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
    child: Row(children: [
      GestureDetector(
        onTap: widget.onPickFont,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(8), border: Border.all(color: _border)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(e.fontFamily, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600, color: _txtPri)),
            const SizedBox(width: 4),
            const Icon(Icons.arrow_drop_down_rounded, size: 16, color: _txtSub),
          ]),
        ),
      ),
      const SizedBox(width: 8),
      _toggleBtn(Icons.format_bold_rounded, e.boldText, (v) { e.boldText = v; widget.onChanged(); }),
      const SizedBox(width: 4),
      _toggleBtn(Icons.format_italic_rounded, e.italicText, (v) { e.italicText = v; widget.onChanged(); }),
      const SizedBox(width: 4),
      GestureDetector(
        onTap: () {
          e.textAlign = switch (e.textAlign) {
            TextAlign.left => TextAlign.center,
            TextAlign.center => TextAlign.right,
            _ => TextAlign.left,
          };
          widget.onChanged();
        },
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(8), border: Border.all(color: _border)),
          child: Icon(_alignIcon(e.textAlign), size: 14, color: _accentL),
        ),
      ),
      const SizedBox(width: 12),
      const Icon(Icons.format_size_rounded, size: 13, color: _txtSub),
      SizedBox(
        width: 90,
        child: SliderTheme(
          data: SliderThemeData(trackHeight: 3, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7), overlayShape: const RoundSliderOverlayShape(overlayRadius: 12), activeTrackColor: e.accentColor, inactiveTrackColor: _border, thumbColor: CkColors.neutral0, overlayColor: e.accentColor.withValues(alpha: 0.2)),
          child: Slider(value: e.fontSize.clamp(7.0, 36.0), min: 7, max: 36, divisions: 29,
            onChanged: (v) { e.fontSize = v; widget.onChanged(); }),
        ),
      ),
      Text('${e.fontSize.round()}pt', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: _txtSub)),
    ]),
  );

  Widget _numField(String label, double value, ValueChanged<double> onSet) {
    final ctrl = TextEditingController(text: value.toStringAsFixed(0));
    return SizedBox(
      width: 72,
      child: TextField(
        controller: ctrl,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'\d'))],
        onSubmitted: (s) => onSet(double.tryParse(s) ?? value),
        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w700, color: _txtPri),
        cursorColor: _accent,
        decoration: InputDecoration(
          labelText: label, labelStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: _txtSub),
          filled: true, fillColor: _card,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: _border, width: 0.5)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: _accent, width: 1)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          isDense: true,
        ),
      ),
    );
  }

  Widget _colorDot(String label, Color color, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 28, height: 28,
        decoration: BoxDecoration(
          color: color, borderRadius: BorderRadius.circular(7),
          border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.15), width: 1.5),
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 6, offset: const Offset(0, 2))],
        ),
      ),
      const SizedBox(height: 3),
      Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, fontWeight: FontWeight.w600, color: _txtSub)),
    ]),
  );

  Widget _toggleBtn(IconData icon, bool active, ValueChanged<bool> onTap, {String label = ''}) => GestureDetector(
    onTap: () => onTap(!active),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: active ? _accent.withValues(alpha: 0.18) : _card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: active ? _accent.withValues(alpha: 0.55) : _border),
      ),
      child: Icon(icon, size: 14, color: active ? _accentL : _txtSub),
    ),
  );

  Widget _actionBtn(IconData icon, VoidCallback onTap, String tip, {Color? color}) => Tooltip(
    message: tip,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 30, height: 30,
        margin: const EdgeInsets.only(left: 2),
        decoration: BoxDecoration(
          color: color != null ? color.withValues(alpha: 0.12) : _card,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: color != null ? color.withValues(alpha: 0.3) : _border),
        ),
        child: Icon(icon, size: 14, color: color ?? _txtSub),
      ),
    ),
  );

  static IconData _alignIcon(TextAlign a) => switch (a) {
    TextAlign.center => Icons.format_align_center_rounded,
    TextAlign.right  => Icons.format_align_right_rounded,
    _                => Icons.format_align_left_rounded,
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// LEFT TOOLBAR — icon strip on the left edge
// ─────────────────────────────────────────────────────────────────────────────
class _LeftToolbar extends StatelessWidget {
  final String? activeTool;
  final ValueChanged<String> onTap;
  const _LeftToolbar({required this.activeTool, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _kToolbarW,
      decoration: BoxDecoration(
        color: _panel,
        border: Border(right: BorderSide(color: _border, width: 0.5)),
      ),
      child: Column(children: [
        const SizedBox(height: 10),
        _btn('bloques',   HugeIcons.strokeRoundedLayoutGrid,   'Bloques'),
        _btn('formas',    HugeIcons.strokeRoundedSquare,       'Formas'),
        _btn('imagen',    HugeIcons.strokeRoundedImage01,      'Imagen'),
        const Spacer(),
        _btn('plantillas', HugeIcons.strokeRoundedLayoutGrid, 'Plantillas'),
        const SizedBox(height: 10),
      ]),
    );
  }

  Widget _btn(String tool, IconData icon, String label) {
    final active = activeTool == tool;
    return GestureDetector(
      onTap: () => onTap(tool),
      child: Tooltip(
        message: label,
        preferBelow: false,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: _kToolbarW,
          height: _kToolbarW,
          decoration: BoxDecoration(
            color: active ? _accent.withValues(alpha: 0.18) : Colors.transparent,
            border: Border(
              left: BorderSide(color: active ? _accent : Colors.transparent, width: 2.5),
            ),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 20, color: active ? _accentL : _txtSub),
            const SizedBox(height: 3),
            Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7.5, fontWeight: FontWeight.w600, color: active ? _accentL : _txtSub), textAlign: TextAlign.center),
          ]),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TOOL PANEL — slides out from left over the canvas
// ─────────────────────────────────────────────────────────────────────────────
class _ToolPanel extends StatelessWidget {
  final String activeTool;
  final Set<CanvasElemType> presentTypes;
  final ValueChanged<CanvasElemType> onAdd;
  final VoidCallback onUploadImage;
  final VoidCallback onAddImageByUrl;
  final VoidCallback onClose;
  final List<Map<String, dynamic>> savedTemplates;
  final VoidCallback onSaveToBackend;
  final ValueChanged<Map<String, dynamic>> onLoadTemplate;
  final bool uploadingImage;

  const _ToolPanel({
    required this.activeTool,
    required this.presentTypes,
    required this.onAdd,
    required this.onUploadImage,
    required this.onAddImageByUrl,
    required this.onClose,
    required this.savedTemplates,
    required this.onSaveToBackend,
    required this.onLoadTemplate,
    required this.uploadingImage,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _kPanelW,
      decoration: BoxDecoration(
        color: _panel,
        border: Border(right: BorderSide(color: _border, width: 0.5)),
        boxShadow: [BoxShadow(color: CkColors.neutral1000.withValues(alpha: 0.5), blurRadius: 20, offset: const Offset(4, 0))],
      ),
      child: Column(children: [
        // Header
        Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: _border, width: 0.5))),
          child: Row(children: [
            Text(_panelTitle, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w800, color: _txtPri)),
            const Spacer(),
            GestureDetector(
              onTap: onClose,
              child: Container(
                width: 26, height: 26,
                decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(7), border: Border.all(color: _border)),
                child: const Icon(Icons.close_rounded, size: 14, color: _txtSub),
              ),
            ),
          ]),
        ),
        // Content
        Expanded(child: _panelContent()),
      ]),
    );
  }

  String get _panelTitle => switch (activeTool) {
    'bloques'    => 'Bloques',
    'formas'     => 'Formas',
    'imagen'     => 'Imagen',
    'plantillas' => 'Plantillas',
    _            => 'Elementos',
  };

  Widget _panelContent() => switch (activeTool) {
    'bloques'    => _bloquesPanel(),
    'formas'     => _formasPanel(),
    'imagen'     => _imagenPanel(),
    'plantillas' => _plantillasPanel(),
    _            => const SizedBox(),
  };

  Widget _bloquesPanel() {
    final required = [
      CanvasElemType.header, CanvasElemType.bizInfo, CanvasElemType.clientInfo,
      CanvasElemType.invoiceDetails, CanvasElemType.itemsTable, CanvasElemType.totals,
    ];
    final optional = [
      CanvasElemType.notes, CanvasElemType.customText, CanvasElemType.signatureLine,
    ];
    return ListView(padding: const EdgeInsets.all(10), children: [
      _sectionLabel('REQUERIDOS'),
      const SizedBox(height: 6),
      ...required.map((t) => _elemCard(t)),
      const SizedBox(height: 12),
      _sectionLabel('OPCIONALES'),
      const SizedBox(height: 6),
      ...optional.map((t) => _elemCard(t)),
    ]);
  }

  Widget _formasPanel() => ListView(padding: const EdgeInsets.all(10), children: [
    _sectionLabel('FORMAS'),
    const SizedBox(height: 6),
    _elemCard(CanvasElemType.rectangle),
    _elemCard(CanvasElemType.circle),
    _elemCard(CanvasElemType.divider),
  ]);

  Widget _imagenPanel() => ListView(padding: const EdgeInsets.all(10), children: [
    _sectionLabel('AGREGAR IMAGEN'),
    const SizedBox(height: 10),
    _actionBtn(
      icon: uploadingImage ? Icons.hourglass_top_rounded : Icons.upload_rounded,
      label: uploadingImage ? 'Subiendo...' : 'Subir desde galería',
      color: _accent,
      onTap: uploadingImage ? null : onUploadImage,
    ),
    const SizedBox(height: 8),
    _actionBtn(
      icon: Icons.link_rounded,
      label: 'Pegar URL de imagen',
      color: CkColors.info500,
      onTap: onAddImageByUrl,
    ),
    const SizedBox(height: 16),
    Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(10), border: Border.all(color: _border)),
      child: Text('Formatos: JPG, PNG, GIF, WebP, SVG\nTamaño máx: 5 MB', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: _txtSub, height: 1.6)),
    ),
  ]);

  Widget _plantillasPanel() => ListView(padding: const EdgeInsets.all(10), children: [
    _actionBtn(
      icon: Icons.cloud_upload_rounded,
      label: 'Guardar en la nube',
      color: _green,
      onTap: onSaveToBackend,
    ),
    if (savedTemplates.isNotEmpty) ...[
      const SizedBox(height: 16),
      _sectionLabel('MIS PLANTILLAS (${savedTemplates.length})'),
      const SizedBox(height: 6),
      ...savedTemplates.map((t) => _templateCard(t)),
    ] else ...[
      const SizedBox(height: 20),
      Center(child: Column(children: [
        Icon(HugeIcons.strokeRoundedLayoutGrid, size: 32, color: _txtSub.withValues(alpha: 0.5)),
        const SizedBox(height: 8),
        Text('No tienes plantillas guardadas', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: _txtSub), textAlign: TextAlign.center),
      ])),
    ],
  ]);

  Widget _elemCard(CanvasElemType type) {
    final def = _defs[type]!;
    final isPresent = presentTypes.contains(type);
    final isMissing = def.isRequired && !isPresent;
    final isDone = def.isRequired && isPresent;
    return GestureDetector(
      onTap: () => onAdd(type),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: isMissing ? _red.withValues(alpha: 0.07) : isDone ? _green.withValues(alpha: 0.06) : _card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isMissing ? _red.withValues(alpha: 0.35) : isDone ? _green.withValues(alpha: 0.3) : _border),
        ),
        child: Row(children: [
          Container(
            width: 28, height: 28,
            decoration: BoxDecoration(color: def.color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(7)),
            child: Icon(def.icon, size: 14, color: def.color),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(def.label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w600, color: _txtPri))),
          if (isDone) const Icon(Icons.check_circle_rounded, size: 14, color: _green),
          if (isMissing) const Icon(Icons.error_rounded, size: 14, color: _red),
          if (!def.isRequired) const Icon(Icons.add_rounded, size: 14, color: _txtSub),
        ]),
      ),
    );
  }

  Widget _templateCard(Map<String, dynamic> t) => GestureDetector(
    onTap: () => onLoadTemplate(t),
    child: Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: _card, borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: Row(children: [
        Container(
          width: 28, height: 28,
          decoration: BoxDecoration(color: _accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(7)),
          child: const Icon(HugeIcons.strokeRoundedLayoutGrid, size: 14, color: _accent),
        ),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t['name'] as String? ?? 'Plantilla', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w600, color: _txtPri), overflow: TextOverflow.ellipsis),
          Text('Toca para cargar', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: _txtSub)),
        ])),
        const Icon(Icons.arrow_forward_ios_rounded, size: 10, color: _txtSub),
      ]),
    ),
  );

  Widget _actionBtn({required IconData icon, required String label, required Color color, VoidCallback? onTap}) => GestureDetector(
    onTap: onTap,
    child: AnimatedOpacity(
      opacity: onTap == null ? 0.5 : 1.0,
      duration: const Duration(milliseconds: 150),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w600, color: color))),
        ]),
      ),
    ),
  );

  Widget _sectionLabel(String label) => Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w800, color: _txtSub, letterSpacing: 0.6));
}

// ─────────────────────────────────────────────────────────────────────────────
// PALETTE BAR
// ─────────────────────────────────────────────────────────────────────────────
class _PaletteBar extends StatelessWidget {
  final Set<CanvasElemType> presentTypes;
  final ValueChanged<CanvasElemType> onAdd;
  final VoidCallback onReset;

  const _PaletteBar({required this.presentTypes, required this.onAdd, required this.onReset});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _panel,
        border: Border(top: BorderSide(color: _border, width: 0.5)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
          child: Row(children: [
            Text('Bloques disponibles', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w700, color: _txtSub, letterSpacing: 0.3)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: _red.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(4), border: Border.all(color: _red.withValues(alpha: 0.3))),
              child: Text('● REQ', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 8, fontWeight: FontWeight.w800, color: _red)),
            ),
            const Spacer(),
            GestureDetector(
              onTap: onReset,
              child: Text('Restablecer', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w600, color: _red)),
            ),
          ]),
        ),
        SizedBox(
          height: 74,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            itemCount: CanvasElemType.values.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (_, i) {
              final type = CanvasElemType.values[i];
              final def = _defs[type]!;
              final isPresent = presentTypes.contains(type);
              final isMissing = def.isRequired && !isPresent;
              final isDone = def.isRequired && isPresent;
              return GestureDetector(
                onTap: () => onAdd(type),
                child: Container(
                  width: 66,
                  decoration: BoxDecoration(
                    color: isMissing ? _red.withValues(alpha: 0.08)
                      : isDone ? _green.withValues(alpha: 0.07) : _card,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isMissing ? _red.withValues(alpha: 0.45)
                        : isDone ? _green.withValues(alpha: 0.4) : _border,
                      width: 0.8,
                    ),
                  ),
                  child: Stack(children: [
                    Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(def.icon, size: 15, color: isPresent ? def.color : _txtSub),
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(def.label,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 8, fontWeight: FontWeight.w700,
                            color: isPresent ? def.color : _txtSub),
                          textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
                      ),
                    ])),
                    if (isDone)
                      const Positioned(top: 4, right: 4, child: Icon(Icons.check_circle_rounded, size: 8, color: _green)),
                    if (isMissing)
                      const Positioned(top: 4, right: 4, child: Icon(Icons.error_rounded, size: 8, color: _red)),
                  ]),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CTA BUTTON
// ─────────────────────────────────────────────────────────────────────────────
class _CtaButton extends StatelessWidget {
  final bool isValid;
  final int missingCount;
  final VoidCallback onUse;

  const _CtaButton({required this.isValid, required this.missingCount, required this.onUse});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _panel,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
      child: GestureDetector(
        onTap: onUse,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          height: 50,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isValid
                ? [CkColors.primary500, CkColors.primary700]
                : [CkColors.neutral700, CkColors.neutral700],
              begin: Alignment.centerLeft, end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(14),
            boxShadow: isValid
              ? [BoxShadow(color: _accent.withValues(alpha: 0.4), blurRadius: 16, offset: const Offset(0, 4))]
              : [],
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(isValid ? Icons.rocket_launch_rounded : Icons.warning_amber_rounded,
              color: CkColors.neutral0, size: 18),
            const SizedBox(width: 10),
            Text(
              isValid
                ? 'Usar esta plantilla'
                : 'Faltan $missingCount bloque${missingCount == 1 ? '' : 's'} requeridos',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, fontWeight: FontWeight.w700, color: CkColors.neutral0),
            ),
          ]),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PAINTERS
// ─────────────────────────────────────────────────────────────────────────────

// Workspace dot-grid background
class _DotGridPainter extends CustomPainter {
  _DotGridPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = CkColors.neutral800..strokeWidth = 1;
    const spacing = 24.0;
    for (double x = spacing; x < size.width; x += spacing) {
      for (double y = spacing; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1, paint);
      }
    }
  }
  @override bool shouldRepaint(_DotGridPainter o) => false;
}

// Paper grid (snap guide)
class _GridPainter extends CustomPainter {
  final double gs;
  _GridPainter({required this.gs});
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = CkColors.primary600.withValues(alpha: 0.055)..strokeWidth = 0.5;
    for (double x = 0; x <= size.width; x += gs) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = 0; y <= size.height; y += gs) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }
  @override bool shouldRepaint(_GridPainter o) => o.gs != gs;
}

// ─────────────────────────────────────────────────────────────────────────────
// IMAGE PLACEHOLDER (shared by edit + preview renderers)
// ─────────────────────────────────────────────────────────────────────────────
Widget _imagePlaceholder(Color c, double scale) => Container(
  color: c.withValues(alpha: 0.07),
  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
    Icon(HugeIcons.strokeRoundedImage01, size: math.max(18, 28 * scale), color: c.withValues(alpha: 0.35)),
    SizedBox(height: 4 * scale),
    Text('Imagen', style: TextStyle(fontSize: math.max(8, 9 * scale), color: c.withValues(alpha: 0.35))),
  ]),
);

// ─────────────────────────────────────────────────────────────────────────────
// EDIT MODE ELEMENT RENDERER — uses PreviewElem + label overlay
// ─────────────────────────────────────────────────────────────────────────────
class _EditElem extends StatelessWidget {
  final CanvasElem elem;
  final double scale;
  final int zIdx;
  final bool isSelected;
  _EditElem({required this.elem, required this.scale, required this.zIdx, required this.isSelected});

  @override
  Widget build(BuildContext context) {
    final def = _defs[elem.type]!;
    final c = elem.accentColor;

    // Render the professional preview content with a label badge overlay
    return Stack(children: [
      Positioned.fill(child: _PreviewElem(elem: elem, scale: scale)),
      // Type label badge (small, semi-transparent, top-left)
      Positioned(
        left: 2, top: 2,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: math.max(3, 4 * scale), vertical: math.max(1.5, 2 * scale)),
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.75),
            borderRadius: BorderRadius.circular(math.max(2, 3 * scale)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(def.icon, size: math.max(6, 7 * scale), color: CkColors.neutral0),
            SizedBox(width: 2 * scale),
            Text(def.label, style: TextStyle(
              fontSize: math.max(5, 6 * scale), fontWeight: FontWeight.w700,
              color: CkColors.neutral0, letterSpacing: 0.2,
            )),
            if (def.isRequired) ...[
              SizedBox(width: 2 * scale),
              Icon(Icons.lock_rounded, size: math.max(4, 5 * scale), color: CkColors.white70),
            ],
          ]),
        ),
      ),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PREVIEW MODE ELEMENT RENDERER
// ─────────────────────────────────────────────────────────────────────────────
class _PreviewElem extends StatelessWidget {
  final CanvasElem elem;
  final double scale;
  _PreviewElem({required this.elem, required this.scale});

  TextStyle _ts(double size, {FontWeight? weight, Color? color, bool italic = false}) {
    final s = size * scale;
    try {
      return GoogleFonts.getFont(elem.fontFamily, fontSize: s, fontWeight: weight,
        color: color, fontStyle: italic ? FontStyle.italic : FontStyle.normal);
    } catch (_) {
      return TextStyle(fontSize: s, fontWeight: weight, color: color, fontStyle: italic ? FontStyle.italic : FontStyle.normal);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = elem.accentColor;
    final s = scale;

    if (elem.type == CanvasElemType.rectangle) {
      return Container(decoration: BoxDecoration(
        color: c.withValues(alpha: elem.bgOpacity),
        borderRadius: BorderRadius.circular(elem.cornerRadius * s),
        border: elem.showBorder ? Border.all(color: elem.borderColor, width: elem.borderWidth * s) : null,
      ));
    }
    if (elem.type == CanvasElemType.circle) {
      return Container(decoration: BoxDecoration(
        color: c.withValues(alpha: elem.bgOpacity), shape: BoxShape.circle,
        border: elem.showBorder ? Border.all(color: elem.borderColor, width: elem.borderWidth * s) : null,
      ));
    }
    if (elem.type == CanvasElemType.divider) {
      return Center(child: Container(height: 1.5 * s, margin: EdgeInsets.symmetric(horizontal: 6 * s), color: c));
    }
    if (elem.type == CanvasElemType.image) {
      if (elem.imageUrl != null && elem.imageUrl!.isNotEmpty) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(elem.cornerRadius * s),
          child: elem.imageUrl!.startsWith('data:')
            ? Image.memory(
                base64Decode(elem.imageUrl!.split(',').last),
                fit: BoxFit.cover, width: double.infinity, height: double.infinity,
              )
            : CachedNetworkImage(
                imageUrl: elem.imageUrl!,
                fit: BoxFit.cover, width: double.infinity, height: double.infinity,
                placeholder: (_, __) => _imagePlaceholder(c, s),
                errorWidget: (_, __, ___) => _imagePlaceholder(c, s),
              ),
        );
      }
      return _imagePlaceholder(c, s);
    }
    if (elem.type == CanvasElemType.customText) {
      final text = elem.customText?.isNotEmpty == true ? elem.customText! : 'Texto personalizado';
      final tc = elem.textColor;
      return Container(
        color: c.withValues(alpha: elem.bgOpacity),
        padding: EdgeInsets.all(6 * s),
        alignment: _align(elem.textAlign),
        child: Text(text, textAlign: elem.textAlign,
          style: _ts(elem.fontSize, weight: elem.boldText ? FontWeight.w700 : FontWeight.w400, color: tc, italic: elem.italicText),
          maxLines: 8, overflow: TextOverflow.ellipsis),
      );
    }

    return switch (elem.type) {
      CanvasElemType.header         => _header(c, s),
      CanvasElemType.bizInfo        => _infoBlock('EMISOR',    ['Empresa Demo S.A.', 'Calle Principal 123', '+1 555 000 0000', 'info@empresa.com'], c, s),
      CanvasElemType.clientInfo     => _infoBlock('RECEPTOR',  ['Juan García López', 'Av. Cliente 456', 'cliente@email.com'], c, s),
      CanvasElemType.invoiceDetails => _invoiceDetails(c, s),
      CanvasElemType.itemsTable     => _table(c, s),
      CanvasElemType.totals         => _totals(c, s),
      CanvasElemType.notes          => _notes(c, s),
      CanvasElemType.signatureLine  => _signature(c, s),
      _                             => const SizedBox(),
    };
  }

  Widget _header(Color c, double s) {
    final tc = elem.textColor;
    return Container(
      color: c.withValues(alpha: elem.bgOpacity),
      padding: EdgeInsets.symmetric(horizontal: 10 * s, vertical: 7 * s),
      child: Row(children: [
        Container(width: 38 * s, height: 38 * s, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(8 * s)),
          child: Center(child: Text('E', style: _ts(18, weight: FontWeight.w900, color: CkColors.neutral0)))),
        SizedBox(width: 9 * s),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('Empresa Demo', style: _ts(12, weight: FontWeight.w800, color: elem.bgOpacity > 0.5 ? CkColors.neutral0 : tc)),
          Text('info@empresa.com · +1 555 000 0000', style: _ts(7.5, color: (elem.bgOpacity > 0.5 ? CkColors.neutral0 : tc).withValues(alpha: 0.65))),
        ])),
        Container(padding: EdgeInsets.symmetric(horizontal: 9 * s, vertical: 4 * s), decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(5 * s)),
          child: Text('FACTURA', style: _ts(10, weight: FontWeight.w900, color: CkColors.neutral0))),
      ]),
    );
  }

  Widget _infoBlock(String title, List<String> lines, Color c, double s) {
    final tc = elem.textColor;
    return Container(
      color: c.withValues(alpha: elem.bgOpacity),
      padding: EdgeInsets.all(8 * s),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: _ts(7, weight: FontWeight.w800, color: c)),
        SizedBox(height: 4 * s),
        ...lines.map((l) => Padding(padding: EdgeInsets.only(bottom: 2 * s),
          child: Text(l, style: _ts(7.5, color: tc), overflow: TextOverflow.ellipsis))),
      ]),
    );
  }

  Widget _invoiceDetails(Color c, double s) => Container(
    color: c.withValues(alpha: elem.bgOpacity),
    padding: EdgeInsets.symmetric(horizontal: 10 * s, vertical: 5 * s),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
      _detailCell('FACTURA N°', 'FAC-0001', c, s),
      Container(width: 0.5, height: 26 * s, color: c.withValues(alpha: 0.25)),
      _detailCell('EMISIÓN', '12 Abr 2026', c, s),
      Container(width: 0.5, height: 26 * s, color: c.withValues(alpha: 0.25)),
      _detailCell('VENCE', '12 May 2026', c, s),
    ]),
  );

  Widget _detailCell(String label, String val, Color c, double s) => Column(mainAxisAlignment: MainAxisAlignment.center, children: [
    Text(label, style: _ts(6.5, weight: FontWeight.w700, color: elem.textColor.withValues(alpha: 0.5))),
    SizedBox(height: 2 * s),
    Text(val, style: _ts(9, weight: FontWeight.w800, color: elem.textColor)),
  ]);

  Widget _table(Color c, double s) {
    final tc = elem.textColor;
    const rows = [
      ['Consultoría profesional', '2', '\$150', '\$300'],
      ['Diseño de logo', '1', '\$200', '\$200'],
      ['Soporte mensual', '3', '\$75', '\$225'],
    ];
    return Column(children: [
      Container(color: c, padding: EdgeInsets.symmetric(horizontal: 7 * s, vertical: 4 * s),
        child: Row(children: [
          Expanded(flex: 5, child: Text('DESCRIPCIÓN', style: _ts(6.5, weight: FontWeight.w800, color: CkColors.neutral0))),
          SizedBox(width: 24 * s, child: Text('CANT', style: _ts(6.5, weight: FontWeight.w800, color: CkColors.neutral0), textAlign: TextAlign.center)),
          SizedBox(width: 36 * s, child: Text('PRECIO', style: _ts(6.5, weight: FontWeight.w800, color: CkColors.neutral0), textAlign: TextAlign.right)),
          SizedBox(width: 36 * s, child: Text('TOTAL', style: _ts(6.5, weight: FontWeight.w800, color: CkColors.neutral0), textAlign: TextAlign.right)),
        ])),
      ...rows.asMap().entries.map((e) => Container(
        color: e.key.isEven ? c.withValues(alpha: 0.04) : Colors.transparent,
        padding: EdgeInsets.symmetric(horizontal: 7 * s, vertical: 4 * s),
        child: Row(children: [
          Expanded(flex: 5, child: Text(e.value[0], style: _ts(7.5, color: tc), overflow: TextOverflow.ellipsis)),
          SizedBox(width: 24 * s, child: Text(e.value[1], style: _ts(7.5, color: tc.withValues(alpha: 0.6)), textAlign: TextAlign.center)),
          SizedBox(width: 36 * s, child: Text(e.value[2], style: _ts(7.5, color: tc.withValues(alpha: 0.6)), textAlign: TextAlign.right)),
          SizedBox(width: 36 * s, child: Text(e.value[3], style: _ts(7.5, weight: FontWeight.w700, color: tc), textAlign: TextAlign.right)),
        ]),
      )),
    ]);
  }

  Widget _totals(Color c, double s) {
    final tc = elem.textColor;
    return Container(
    color: c.withValues(alpha: elem.bgOpacity), padding: EdgeInsets.all(9 * s),
    child: Column(children: [
      _tRow('Subtotal', '\$725.00', c, s), SizedBox(height: 4 * s),
      _tRow('IVA (16%)', '\$116.00', c, s), SizedBox(height: 5 * s),
      Divider(height: 0.5, color: c.withValues(alpha: 0.35)), SizedBox(height: 5 * s),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text('TOTAL', style: _ts(9, weight: FontWeight.w800, color: tc)),
        Text('\$841.00', style: _ts(13, weight: FontWeight.w900, color: tc)),
      ]),
    ]),
  );
  }

  Widget _tRow(String l, String v, Color c, double s) => Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
    Text(l, style: _ts(7.5, color: elem.textColor.withValues(alpha: 0.55))),
    Text(v, style: _ts(7.5, color: elem.textColor)),
  ]);

  Widget _notes(Color c, double s) => Container(
    color: c.withValues(alpha: elem.bgOpacity),
    padding: EdgeInsets.symmetric(horizontal: 8 * s, vertical: 6 * s),
    child: Row(children: [
      Icon(Icons.info_outline_rounded, size: 11 * s, color: elem.textColor.withValues(alpha: 0.4)),
      SizedBox(width: 5 * s),
      Expanded(child: Text('Gracias por su confianza. Pago en 30 días hábiles.', style: _ts(7.5, color: elem.textColor.withValues(alpha: 0.6), italic: true))),
    ]),
  );

  Widget _signature(Color c, double s) => Container(
    color: c.withValues(alpha: elem.bgOpacity),
    padding: EdgeInsets.all(8 * s),
    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
      Row(children: [
        Expanded(child: Column(children: [
          Divider(color: c.withValues(alpha: 0.4), height: 1), SizedBox(height: 3 * s),
          Text('Firma autorizada', style: _ts(6.5, color: elem.textColor.withValues(alpha: 0.45))),
          Text('Empresa Demo S.A.', style: _ts(6.5, weight: FontWeight.w600, color: elem.textColor)),
        ])),
        SizedBox(width: 16 * s),
        Expanded(child: Column(children: [
          Divider(color: c.withValues(alpha: 0.4), height: 1), SizedBox(height: 3 * s),
          Text('Sello / Stamp', style: _ts(6.5, color: elem.textColor.withValues(alpha: 0.45))),
        ])),
      ]),
    ]),
  );

  Alignment _align(TextAlign a) => switch (a) {
    TextAlign.center => Alignment.center,
    TextAlign.right  => Alignment.centerRight,
    _                => Alignment.centerLeft,
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// COLOR PICKER SHEET
// ─────────────────────────────────────────────────────────────────────────────
class _ColorPickerSheet extends StatefulWidget {
  final Color initial;
  const _ColorPickerSheet({required this.initial});

  @override
  State<_ColorPickerSheet> createState() => _ColorPickerSheetState();
}

class _ColorPickerSheetState extends State<_ColorPickerSheet> {
  late double _hue, _sat, _val, _alpha;
  late TextEditingController _hexCtrl;

  @override
  void initState() {
    super.initState();
    final hsv = HSVColor.fromColor(widget.initial);
    _hue = hsv.hue; _sat = hsv.saturation; _val = hsv.value; _alpha = hsv.alpha;
    _hexCtrl = TextEditingController(text: _toHex(_color));
  }

  @override
  void dispose() { _hexCtrl.dispose(); super.dispose(); }

  Color get _color => HSVColor.fromAHSV(_alpha, _hue, _sat, _val).toColor();
  String _toHex(Color c) => '#${c.value.toRadixString(16).substring(2).toUpperCase()}';

  void _fromHex(String s) {
    final clean = s.replaceAll('#', '').trim();
    if (clean.length == 6) {
      try {
        final parsed = Color(int.parse('FF$clean', radix: 16));
        final hsv = HSVColor.fromColor(parsed);
        setState(() { _hue = hsv.hue; _sat = hsv.saturation; _val = hsv.value; });
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(24)),
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: _border, borderRadius: BorderRadius.circular(2)))),
        const SizedBox(height: 16),
        Row(children: [
          Text('Elegir color', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 17, fontWeight: FontWeight.w800, color: _txtPri)),
          const Spacer(),
          Container(width: 36, height: 36, decoration: BoxDecoration(color: _color, borderRadius: BorderRadius.circular(10), border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.15)))),
        ]),
        const SizedBox(height: 16),
        _SVPicker(hue: _hue, sat: _sat, val: _val,
          onChanged: (s, v) => setState(() { _sat = s; _val = v; _hexCtrl.text = _toHex(_color); })),
        const SizedBox(height: 12),
        _GradientSlider(
          value: _hue / 360,
          gradient: const LinearGradient(colors: [CkColors.error500, Color(0xFFFFFF00), Color(0xFF00FF00), Color(0xFF00FFFF), Color(0xFF0000FF), Color(0xFFFF00FF), CkColors.error500]),
          onChanged: (v) => setState(() { _hue = v * 360; _hexCtrl.text = _toHex(_color); }),
        ),
        const SizedBox(height: 8),
        _GradientSlider(
          value: _alpha,
          gradient: LinearGradient(colors: [Colors.transparent, HSVColor.fromAHSV(1, _hue, _sat, _val).toColor()]),
          onChanged: (v) => setState(() { _alpha = v; _hexCtrl.text = _toHex(_color); }),
          checkerBg: true,
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: TextField(
            controller: _hexCtrl, onSubmitted: _fromHex,
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w600, color: _txtPri),
            cursorColor: _accent,
            decoration: InputDecoration(
              prefixText: '#', prefixStyle: TextStyle(color: _txtSub),
              filled: true, fillColor: _card,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _border)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _accent)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            ),
          )),
          const SizedBox(width: 10),
          ...[CkColors.neutral0, CkColors.neutral1000, CkColors.error500, CkColors.success500, CkColors.info500, CkColors.warning500].map((q) =>
            GestureDetector(
              onTap: () {
                final hsv = HSVColor.fromColor(q);
                setState(() { _hue = hsv.hue; _sat = hsv.saturation; _val = hsv.value; _hexCtrl.text = _toHex(q); });
              },
              child: Container(width: 24, height: 24, margin: const EdgeInsets.only(left: 5),
                decoration: BoxDecoration(color: q, shape: BoxShape.circle, border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.2)))),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        SizedBox(width: double.infinity, child: FilledButton(
          onPressed: () => Navigator.of(context).pop(_color),
          style: FilledButton.styleFrom(
            backgroundColor: _color, padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: Text('Aplicar color',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700,
              color: _color.computeLuminance() > 0.5 ? CkColors.neutral1000 : CkColors.neutral0)),
        )),
      ]),
    );
  }
}

class _SVPicker extends StatelessWidget {
  final double hue, sat, val;
  final void Function(double s, double v) onChanged;
  _SVPicker({required this.hue, required this.sat, required this.val, required this.onChanged});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onPanDown: (d) => _handle(d.localPosition, context),
    onPanUpdate: (d) => _handle(d.localPosition, context),
    child: CustomPaint(painter: _SVPainter(hue: hue, sat: sat, val: val), size: const Size(double.infinity, 180)),
  );

  void _handle(Offset p, BuildContext ctx) {
    final box = ctx.findRenderObject() as RenderBox;
    final s = (p.dx / box.size.width).clamp(0.0, 1.0);
    final v = 1.0 - (p.dy / box.size.height).clamp(0.0, 1.0);
    onChanged(s, v);
  }
}

class _SVPainter extends CustomPainter {
  final double hue, sat, val;
  _SVPainter({required this.hue, required this.sat, required this.val});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(rect, const Radius.circular(12));
    canvas.clipRRect(rr);
    canvas.drawRect(rect, Paint()..shader = LinearGradient(colors: [CkColors.neutral0, HSVColor.fromAHSV(1, hue, 1, 1).toColor()]).createShader(rect));
    canvas.drawRect(rect, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, CkColors.neutral1000]).createShader(rect));
    final tx = sat * size.width, ty = (1 - val) * size.height;
    canvas.drawCircle(Offset(tx, ty), 9, Paint()..color = CkColors.neutral0..style = PaintingStyle.fill);
    canvas.drawCircle(Offset(tx, ty), 9, Paint()..color = CkColors.black38..style = PaintingStyle.stroke..strokeWidth = 1.5);
  }

  @override bool shouldRepaint(_SVPainter o) => o.hue != hue || o.sat != sat || o.val != val;
}

class _GradientSlider extends StatelessWidget {
  final double value;
  final LinearGradient gradient;
  final ValueChanged<double> onChanged;
  final bool checkerBg;
  _GradientSlider({required this.value, required this.gradient, required this.onChanged, this.checkerBg = false});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onPanDown: (d) => _handle(d.localPosition, context),
    onPanUpdate: (d) => _handle(d.localPosition, context),
    child: CustomPaint(painter: _GradSliderPainter(value: value, gradient: gradient, checkerBg: checkerBg), size: const Size(double.infinity, 22)),
  );

  void _handle(Offset p, BuildContext ctx) {
    final box = ctx.findRenderObject() as RenderBox;
    onChanged((p.dx / box.size.width).clamp(0.0, 1.0));
  }
}

class _GradSliderPainter extends CustomPainter {
  final double value;
  final LinearGradient gradient;
  final bool checkerBg;
  _GradSliderPainter({required this.value, required this.gradient, required this.checkerBg});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 4, size.width, size.height - 8);
    final rr = RRect.fromRectAndRadius(rect, const Radius.circular(6));
    if (checkerBg) {
      final p = Paint()..color = CkColors.neutral500.withValues(alpha: 0.3);
      for (int i = 0; i < (size.width / 8).ceil(); i++) {
        for (int j = 0; j < 2; j++) {
          if ((i + j) % 2 == 0) canvas.drawRect(Rect.fromLTWH(i * 8.0, 4 + j * 7.0, 8, 7), p);
        }
      }
    }
    canvas.drawRRect(rr, Paint()..shader = gradient.createShader(rect));
    final tx = value * size.width;
    canvas.drawCircle(Offset(tx, size.height / 2), 10, Paint()..color = CkColors.neutral0..style = PaintingStyle.fill);
    canvas.drawCircle(Offset(tx, size.height / 2), 10, Paint()..color = CkColors.black26..style = PaintingStyle.stroke..strokeWidth = 1);
  }

  @override bool shouldRepaint(_GradSliderPainter o) => o.value != value;
}

// ─────────────────────────────────────────────────────────────────────────────
// FONT PICKER SHEET
// ─────────────────────────────────────────────────────────────────────────────
class _FontPickerSheet extends StatelessWidget {
  final String current;
  const _FontPickerSheet({required this.current});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.6),
      decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(24)),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Row(children: [
            Container(width: 36, height: 4, decoration: BoxDecoration(color: _border, borderRadius: BorderRadius.circular(2))),
            const Spacer(),
            Text('Tipo de letra', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 17, fontWeight: FontWeight.w800, color: _txtPri)),
            const Spacer(),
            const SizedBox(width: 36),
          ]),
        ),
        Expanded(child: ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          itemCount: _fontFamilies.length,
          itemBuilder: (ctx, i) {
            final family = _fontFamilies[i];
            final isSelected = family == current;
            return GestureDetector(
              onTap: () => Navigator.of(context).pop(family),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: isSelected ? _accent.withValues(alpha: 0.12) : _card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected ? _accent.withValues(alpha: 0.5) : _border,
                  ),
                ),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Aa — El zorro veloz', style: () {
                      try { return GoogleFonts.getFont(family, fontSize: 14, fontWeight: FontWeight.w500, color: _txtPri); }
                      catch (_) { return TextStyle(fontSize: 14, color: _txtPri); }
                    }()),
                    Text(family, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: _txtSub)),
                  ])),
                  if (isSelected) const Icon(Icons.check_circle_rounded, color: _accentL, size: 18),
                ]),
              ),
            );
          },
        )),
      ]),
    );
  }
}
