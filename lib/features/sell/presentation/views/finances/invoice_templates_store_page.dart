import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../../core/network/api_client.dart';
import 'invoice_canvas_editor.dart';
import 'invoice_creator_page.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

const _defaultTemplateKey = 'invoice_default_template_id';
const _defaultStyleKey = 'invoice_default_style_id';

// ── Colors ───────────────────────────────────────────────────────────────────
const _indigo = CkColors.primary600;
const _purple = CkColors.secondary600;
const _green = CkColors.success500;
const _blue = CkColors.info500;
const _amber = CkColors.warning500;
const _pink = CkColors.secondary500;
const _cyan = CkColors.info500;
const _red = CkColors.error500;
const _slate = CkColors.neutral500;
const _emerald = CkColors.success600;
const _rose = CkColors.error500;
const _sky = CkColors.info500;
const _lime = CkColors.success400;
const _orange = CkColors.warning500;
const _teal = CkColors.success500;
const _violet = CkColors.secondary500;
const _fuchsia = Color(0xFFD946EF);
const _stone = CkColors.neutral500;

/// Visual style for the PDF preview
class InvoiceStyle {
  final Color primaryColor;
  final Color accentColor;
  final Color headerBg;
  final Color headerText;
  final Color tableBg;
  final bool darkHeader;
  final bool showStripe;
  final bool roundedTable;
  final String fontFamily;

  const InvoiceStyle({
    required this.primaryColor,
    required this.accentColor,
    this.headerBg = CkColors.neutral800,
    this.headerText = CkColors.neutral0,
    this.tableBg = CkColors.neutral50,
    this.darkHeader = false,
    this.showStripe = false,
    this.roundedTable = true,
    this.fontFamily = 'inter',
  });
}

// ── Pre-defined styles ───────────────────────────────────────────────────────
const _styleConnek = InvoiceStyle(
  primaryColor: CkColors.primary600,
  accentColor: CkColors.secondary600,
  headerBg: CkColors.primary600,
  headerText: CkColors.neutral0,
  darkHeader: true,
  showStripe: true,
  fontFamily: 'GoogleSansFlex',
);

const _styleService = InvoiceStyle(
  primaryColor: CkColors.info600,
  accentColor: CkColors.info500,
  headerBg: CkColors.info50,
  headerText: CkColors.info800,
  tableBg: CkColors.info50,
  fontFamily: 'GoogleSansFlex',
);

const _styleSpa = InvoiceStyle(
  primaryColor: CkColors.secondary600,
  accentColor: CkColors.secondary300,
  headerBg: CkColors.secondary50,
  headerText: CkColors.secondary800,
  tableBg: CkColors.secondary100,
  showStripe: true,
  fontFamily: 'GoogleSansFlex',
);

const _styleConstruction = InvoiceStyle(
  primaryColor: CkColors.warning600,
  accentColor: CkColors.warning500,
  headerBg: CkBnk.bnk2,
  headerText: CkColors.neutral0,
  tableBg: CkColors.warning50,
  darkHeader: true,
  fontFamily: 'GoogleSansFlex',
);

const _styleCleaning = InvoiceStyle(
  primaryColor: CkColors.info600,
  accentColor: CkColors.info500,
  headerBg: CkColors.info50,
  headerText: CkColors.info900,
  tableBg: CkColors.success50,
  roundedTable: true,
  fontFamily: 'GoogleSansFlex',
);

const _styleFreelance = InvoiceStyle(
  primaryColor: CkColors.success600,
  accentColor: CkColors.success500,
  headerBg: CkColors.success50,
  headerText: CkColors.success800,
  tableBg: CkColors.success50,
  showStripe: true,
  fontFamily: 'mono',
);

const _styleRestaurant = InvoiceStyle(
  primaryColor: CkColors.error600,
  accentColor: CkColors.error500,
  headerBg: CkBnk.bnk2,
  headerText: CkColors.neutral0,
  tableBg: CkColors.error50,
  darkHeader: true,
  showStripe: true,
  fontFamily: 'GoogleSansFlex',
);

const _stylePhoto = InvoiceStyle(
  primaryColor: CkColors.secondary600,
  accentColor: CkColors.secondary400,
  headerBg: CkColors.secondary50,
  headerText: CkColors.secondary800,
  tableBg: CkColors.secondary100,
  fontFamily: 'GoogleSansFlex',
);

const _styleTutor = InvoiceStyle(
  primaryColor: CkColors.primary600,
  accentColor: CkColors.primary500,
  headerBg: CkColors.primary50,
  headerText: CkColors.primary800,
  tableBg: CkColors.primary100,
  roundedTable: true,
  fontFamily: 'GoogleSansFlex',
);

const _styleMedical = InvoiceStyle(
  primaryColor: CkColors.info600,
  accentColor: Color(0xFF22D3EE),
  headerBg: CkColors.neutral0,
  headerText: Color(0xFF0E7490),
  tableBg: CkColors.info50,
  roundedTable: true,
  fontFamily: 'GoogleSansFlex',
);

const _styleLegal = InvoiceStyle(
  primaryColor: CkBnk.bnk2,
  accentColor: CkColors.neutral600,
  headerBg: CkBnk.bnk1,
  headerText: CkColors.neutral0,
  tableBg: CkColors.neutral100,
  darkHeader: true,
  fontFamily: 'GoogleSansFlex',
);

const _styleTech = InvoiceStyle(
  primaryColor: CkColors.primary500,
  accentColor: CkColors.primary400,
  headerBg: CkColors.primary900,
  headerText: CkColors.neutral0,
  tableBg: CkColors.primary50,
  darkHeader: true,
  showStripe: true,
  fontFamily: 'mono',
);

const _styleRetail = InvoiceStyle(
  primaryColor: CkColors.warning600,
  accentColor: CkColors.warning500,
  headerBg: CkColors.warning50,
  headerText: CkColors.warning800,
  tableBg: CkColors.warning50,
  fontFamily: 'GoogleSansFlex',
);

const _styleElegant = InvoiceStyle(
  primaryColor: CkBnk.bnk1,
  accentColor: CkColors.warning400,
  headerBg: CkBnk.bnk1,
  headerText: CkColors.warning400,
  tableBg: CkColors.neutral50,
  darkHeader: true,
  showStripe: true,
  fontFamily: 'GoogleSansFlex',
);

const _styleNature = InvoiceStyle(
  primaryColor: CkColors.success800,
  accentColor: CkColors.success500,
  headerBg: CkColors.success50,
  headerText: CkColors.success900,
  tableBg: CkColors.success100,
  showStripe: true,
  fontFamily: 'GoogleSansFlex',
);

const _styleMinimal = InvoiceStyle(
  primaryColor: CkBnk.bnk1,
  accentColor: CkColors.neutral500,
  headerBg: CkColors.neutral0,
  headerText: CkColors.neutral900,
  tableBg: CkColors.neutral50,
  fontFamily: 'GoogleSansFlex',
);

/// Get style by ID — safe, always returns a valid style
InvoiceStyle getInvoiceStyleById(String? id) {
  switch (id) {
    case 'service':      return _styleService;
    case 'spa':          return _styleSpa;
    case 'construction': return _styleConstruction;
    case 'cleaning':     return _styleCleaning;
    case 'freelance':    return _styleFreelance;
    case 'restaurant':   return _styleRestaurant;
    case 'photo':        return _stylePhoto;
    case 'tutor':        return _styleTutor;
    case 'medical':      return _styleMedical;
    case 'legal':        return _styleLegal;
    case 'tech':         return _styleTech;
    case 'retail':       return _styleRetail;
    case 'elegant':      return _styleElegant;
    case 'nature':       return _styleNature;
    case 'minimal':      return _styleMinimal;
    default:             return _styleConnek;
  }
}

/// Invoice template definition
class InvoiceTemplate {
  final String id;
  final String name;
  final String description;
  final IconData icon;
  final Color color;
  final List<Color> gradient;
  final List<_PrefilledItem> items;
  final String? defaultDescription;
  final bool isFree;
  final String tag;
  final String styleId;
  final String category;

  const InvoiceTemplate({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.color,
    required this.gradient,
    this.items = const [],
    this.defaultDescription,
    this.isFree = true,
    this.tag = '',
    this.styleId = 'connek',
    this.category = '',
  });
}

class _PrefilledItem {
  final String description;
  final double quantity;
  final double unitPrice;
  const _PrefilledItem({required this.description, this.quantity = 1, this.unitPrice = 0});
}

// ── Categories ──────────────────────────────────────────────────────────────
const _categories = [
  'Todos',
  'General',
  'Servicios',
];

// ── Default fallback templates (used if backend is unavailable) ─────────────
final _defaultTemplates = <InvoiceTemplate>[
  InvoiceTemplate(id: 'blank', name: 'En Blanco (Connek)', description: 'Plantilla por defecto de Connek', icon: HugeIcons.strokeRoundedAdd01, color: _indigo, gradient: [_indigo, _purple], styleId: 'connek', tag: 'default', category: 'General'),
  InvoiceTemplate(id: 'service', name: 'Servicio Profesional', description: 'Consultorías, asesorías, desarrollo', icon: HugeIcons.strokeRoundedBriefcase01, color: _blue, gradient: [_blue, CkColors.info600], tag: 'popular', styleId: 'service', category: 'Servicios', defaultDescription: 'Servicio profesional', items: [_PrefilledItem(description: 'Consultoría / Servicio profesional'), _PrefilledItem(description: 'Materiales adicionales')]),
];

// ── Store Page ───────────────────────────────────────────────────────────────

class InvoiceTemplatesStore extends ConsumerStatefulWidget {
  final int? businessId;
  const InvoiceTemplatesStore({super.key, this.businessId});

  @override
  ConsumerState<InvoiceTemplatesStore> createState() => _InvoiceTemplatesStoreState();
}

class _InvoiceTemplatesStoreState extends ConsumerState<InvoiceTemplatesStore> {
  String _selectedCategory = 'Todos';
  final _searchController = TextEditingController();
  String? _defaultTemplateId;
  String? _defaultStyleId;
  List<InvoiceTemplate>? _dbTemplates; // Templates from Supabase
  bool _loadingTemplates = true;

  @override
  void initState() {
    super.initState();
    _loadDefaultTemplate();
    _loadTemplatesFromDB();
  }

  Future<void> _loadTemplatesFromDB() async {
    try {
      // Try API first
      final api = ref.read(apiClientProvider);
      final bizId = widget.businessId;
      final endpoint = bizId != null
          ? '/business/invoice-templates?business_id=$bizId'
          : '/business/invoice-templates';
      final resp = await api.get(endpoint);

      List<dynamic> rows = [];
      if (resp != null && resp['success'] == true && resp['data'] is List) {
        rows = resp['data'] as List;
      } else {
        // Fallback: direct Supabase query
        final data = await Supabase.instance.client
            .from('invoice_templates')
            .select('*')
            .or('is_global.eq.true${bizId != null ? ',business_id.eq.$bizId' : ''}')
            .order('created_at');
        rows = data as List;
      }

      final list = rows.map((row) {
        final items = <_PrefilledItem>[];
        final rawItems = row['items'];
        if (rawItems is List) {
          for (final item in rawItems) {
            if (item is Map) {
              items.add(_PrefilledItem(
                description: (item['description'] ?? '').toString(),
                quantity: ((item['quantity'] as num?) ?? 1).toDouble(),
                unitPrice: ((item['unit_price'] as num?) ?? 0).toDouble(),
              ));
            }
          }
        }
        return InvoiceTemplate(
          id: row['id'] ?? '',
          name: row['name'] ?? '',
          description: row['description'] ?? '',
          icon: _iconFromName(row['icon']),
          color: _colorFromHex(row['color'] ?? '#4F46E5'),
          gradient: _gradientFromRow(row),
          styleId: row['style_id'] ?? 'connek',
          category: row['category'] ?? 'General',
          defaultDescription: row['default_description'],
          items: items,
          tag: row['tag'] ?? '',
        );
      }).toList();

      if (mounted) setState(() { _dbTemplates = list; _loadingTemplates = false; });
      debugPrint('✅ Loaded ${list.length} invoice templates from backend');
    } catch (e) {
      debugPrint('⚠️ Failed to load templates from backend: $e — using defaults');
      if (mounted) setState(() => _loadingTemplates = false);
    }
  }

  static IconData _iconFromName(String? name) {
    switch (name) {
      case 'add': return HugeIcons.strokeRoundedAdd01;
      case 'briefcase': return HugeIcons.strokeRoundedBriefcase01;
      case 'store': return HugeIcons.strokeRoundedStore01;
      case 'construction': return HugeIcons.strokeRoundedBuilding06;
      case 'cleaning': return HugeIcons.strokeRoundedClean;
      case 'design': return HugeIcons.strokeRoundedPaintBoard;
      case 'restaurant': return HugeIcons.strokeRoundedRestaurant01;
      case 'camera': return HugeIcons.strokeRoundedCamera01;
      case 'medical': return HugeIcons.strokeRoundedFirstAidKit;
      case 'legal': return HugeIcons.strokeRoundedCourtLaw;
      case 'tech': return HugeIcons.strokeRoundedSourceCodeCircle;
      case 'retail': return HugeIcons.strokeRoundedShoppingBag01;
      case 'education': return HugeIcons.strokeRoundedBookOpen01;
      case 'clock': return HugeIcons.strokeRoundedClock01;
      case 'home': return HugeIcons.strokeRoundedHome01;
      case 'car': return HugeIcons.strokeRoundedCar01;
      case 'heart': return HugeIcons.strokeRoundedHeartAdd;
      case 'shield': return HugeIcons.strokeRoundedShield01;
      case 'truck': return HugeIcons.strokeRoundedTruck;
      case 'calculator': return HugeIcons.strokeRoundedCalculator;
      case 'user': return HugeIcons.strokeRoundedUserMultiple;
      case 'settings': return HugeIcons.strokeRoundedSettings01;
      default: return HugeIcons.strokeRoundedInvoice01;
    }
  }

  static Color _colorFromHex(String hex) {
    hex = hex.replaceAll('#', '');
    if (hex.length == 6) hex = 'FF$hex';
    return Color(int.parse(hex, radix: 16));
  }

  static List<Color> _gradientFromRow(Map<String, dynamic> row) {
    final arr = row['gradient'];
    if (arr is List && arr.length >= 2) {
      return arr.map((h) => _colorFromHex(h.toString())).toList();
    }
    final primary = _colorFromHex(row['primary_color'] ?? '#4F46E5');
    final accent = _colorFromHex(row['accent_color'] ?? '#7C3AED');
    return [primary, accent];
  }

  Future<void> _loadDefaultTemplate() async {
    // Try backend first
    if (widget.businessId != null) {
      try {
        final api = ref.read(apiClientProvider);
        final resp = await api.get('/business/${widget.businessId}/invoice-template-pref');
        if (resp != null && resp['success'] == true) {
          final data = resp['data'] as Map<String, dynamic>? ?? {};
          final tplId = data['default_invoice_template'] as String? ?? 'blank';
          final styleId = data['default_invoice_style'] as String? ?? 'connek';
          // Cache locally
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_defaultTemplateKey, tplId);
          await prefs.setString(_defaultStyleKey, styleId);
          if (mounted) setState(() { _defaultTemplateId = tplId; _defaultStyleId = styleId; });
          return;
        }
      } catch (_) {}
    }
    // Fallback to local
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _defaultTemplateId = prefs.getString(_defaultTemplateKey) ?? 'blank';
        _defaultStyleId = prefs.getString(_defaultStyleKey) ?? 'connek';
      });
    }
  }

  Future<void> _setDefaultTemplate(String templateId, String styleId) async {
    // Save locally
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_defaultTemplateKey, templateId);
    await prefs.setString(_defaultStyleKey, styleId);
    setState(() { _defaultTemplateId = templateId; _defaultStyleId = styleId; });

    // Sync to backend
    if (widget.businessId != null) {
      try {
        final api = ref.read(apiClientProvider);
        await api.put('/business/${widget.businessId}/invoice-template-pref', body: {
          'template_id': templateId,
          'style_id': styleId,
        });
      } catch (_) {
        // Saved locally, will sync next time
      }
    }
  }

  /// Use DB templates if loaded, fallback to hardcoded
  List<InvoiceTemplate> get _allTemplates => _dbTemplates ?? _defaultTemplates;

  List<InvoiceTemplate> get _filteredTemplates {
    List<InvoiceTemplate> list = List<InvoiceTemplate>.from(_allTemplates);
    if (_selectedCategory != 'Todos') {
      list = list.where((InvoiceTemplate t) => t.category == _selectedCategory).toList();
    }
    final query = _searchController.text.toLowerCase().trim();
    if (query.isNotEmpty) {
      list = list.where((InvoiceTemplate t) =>
        t.name.toLowerCase().contains(query) ||
        t.description.toLowerCase().contains(query) ||
        t.category.toLowerCase().contains(query)
      ).toList();
    }
    return list;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final textClr = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final subClr = isDark ? CkColors.white54 : CkColors.neutral500!;
    final filtered = _filteredTemplates;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: CustomScrollView(
        slivers: [
          // ── Back + Title ─────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral0, borderRadius: BorderRadius.circular(12)),
                      child: Icon(Icons.arrow_back_ios_new_rounded, size: 16, color: textClr),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: Text('Plantillas de Factura', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 22, fontWeight: FontWeight.w800, color: textClr, letterSpacing: -0.5))),
                ],
              ),
            ),
          ),
          // ── Hero ──────────────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [_indigo, _purple], begin: Alignment.topLeft, end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Icon(HugeIcons.strokeRoundedReceiptDollar, color: CkColors.neutral0, size: 28),
                    const SizedBox(width: 12),
                    Text('Invoice Studio', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 24, fontWeight: FontWeight.w900, color: CkColors.neutral0)),
                  ]),
                  const SizedBox(height: 8),
                  Text(
                    '${_allTemplates.length} plantillas profesionales. Elige una y crea tu factura en segundos.',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: CkColors.white70, height: 1.5),
                  ),
                ],
              ),
            ),
          ),

          // ── Search bar ────────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Container(
                height: 44,
                decoration: BoxDecoration(
                  color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: isDark ? CkColors.white10 : CkColors.neutral1000.withValues(alpha: 0.06)),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: textClr),
                  decoration: InputDecoration(
                    hintText: 'Buscar plantilla...',
                    hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: subClr),
                    prefixIcon: Icon(HugeIcons.strokeRoundedSearch01, size: 18, color: subClr),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ),
          ),

          // ── Category chips ────────────────────────────────────────────
          SliverToBoxAdapter(
            child: SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                itemCount: _categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (ctx, i) {
                  final cat = _categories[i];
                  final active = _selectedCategory == cat;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedCategory = cat),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: active ? _indigo : (isDark ? CkBnk.bnk1 : CkColors.neutral100),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        cat,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                          color: active ? CkColors.neutral0 : subClr,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          // ── "Crear mi plantilla" canvas CTA ──────────────────────────
          SliverToBoxAdapter(
            child: GestureDetector(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => InvoiceCanvasEditor(businessId: widget.businessId),
              )),
              child: Container(
                margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isDark
                      ? [CkColors.neutral900, CkColors.neutral800]
                      : [CkColors.info50, CkColors.primary50],
                    begin: Alignment.topLeft, end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _indigo.withValues(alpha: 0.25)),
                ),
                child: Row(children: [
                  Container(
                    width: 48, height: 48,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [_indigo, _purple]),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(HugeIcons.strokeRoundedPaintBrush01, color: CkColors.neutral0, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Crear mi propia plantilla', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, fontWeight: FontWeight.w800, color: isDark ? CkColors.neutral0 : CkColors.neutral800)),
                    const SizedBox(height: 2),
                    Text('Canvas drag & drop — diseña desde cero', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: subClr)),
                  ])),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: _indigo.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                    child: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: _indigo),
                  ),
                ]),
              ),
            ),
          ),

          // ── Count label ───────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              child: Text(
                '${filtered.length} plantilla${filtered.length == 1 ? '' : 's'}',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600, color: subClr),
              ),
            ),
          ),

          // ── Templates grid ────────────────────────────────────────────
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 0.82,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              delegate: SliverChildBuilderDelegate(
                (ctx, i) => _TemplateCard(
                  template: filtered[i],
                  isDark: isDark,
                  isDefault: _defaultTemplateId == filtered[i].id,
                  onTap: () => _openTemplate(context, filtered[i]),
                ),
                childCount: filtered.length,
              ),
            ),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
      ),
    );
  }

  void _openTemplate(BuildContext context, InvoiceTemplate template) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDefault = _defaultTemplateId == template.id;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
        final textClr = isDark ? CkColors.neutral0 : CkColors.neutral800;
        final subClr = isDark ? CkColors.white54 : CkColors.neutral600!;

        return Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(24),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Handle bar
                Container(
                  width: 40, height: 4,
                  decoration: BoxDecoration(color: subClr.withOpacity(0.3), borderRadius: BorderRadius.circular(2)),
                ),
                const SizedBox(height: 20),

                // Icon + Name
                Container(
                  width: 64, height: 64,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: template.gradient, begin: Alignment.topLeft, end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Icon(template.icon, color: CkColors.neutral0, size: 32),
                ),
                const SizedBox(height: 16),
                Text(template.name, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 20, fontWeight: FontWeight.w700, color: textClr)),
                const SizedBox(height: 6),
                Text(template.description, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: subClr), textAlign: TextAlign.center),
                const SizedBox(height: 6),

                // Default badge
                if (isDefault)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _green.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('Predeterminado', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600, color: _green)),
                  ),

                // Mini Invoice Preview
                const SizedBox(height: 16),
                _MiniInvoicePreview(template: template, isDark: isDark),

                // Items preview
                if (template.items.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? CkColors.neutral0.withOpacity(0.05) : CkColors.neutral100,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Items incluidos:', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600, color: subClr)),
                        const SizedBox(height: 6),
                        ...template.items.take(4).map((item) => Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Row(
                            children: [
                              Icon(Icons.check_circle_outline, size: 14, color: template.color),
                              const SizedBox(width: 6),
                              Expanded(child: Text(item.description, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: textClr), overflow: TextOverflow.ellipsis)),
                            ],
                          ),
                        )),
                        if (template.items.length > 4)
                          Text('  +${template.items.length - 4} más...', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: subClr)),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 20),

                // Preview full button
                SizedBox(
                  width: double.infinity,
                  height: 40,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute(builder: (_) => _InvoiceFullPreviewPage(template: template)),
                      );
                    },
                    icon: const Icon(HugeIcons.strokeRoundedEye, size: 16),
                    label: Text('Previsualizar factura', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w600)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: template.color,
                      side: BorderSide(color: template.color.withOpacity(0.4)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Set as default button
                if (!isDefault)
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await _setDefaultTemplate(template.id, template.styleId);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('${template.name} guardado como predeterminado. Ahora el botón + te llevará directo a crear factura.'),
                              backgroundColor: _green,
                              behavior: SnackBarBehavior.floating,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              duration: const Duration(seconds: 3),
                            ),
                          );
                          // Go back to invoices - next time "+" will go straight to creator
                          Navigator.of(context).pop();
                        }
                      },
                      icon: const Icon(HugeIcons.strokeRoundedStar, size: 18),
                      label: Text('Guardar como predeterminado', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w600)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _amber,
                        side: BorderSide(color: _amber.withOpacity(0.5)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),

                if (!isDefault) const SizedBox(height: 10),

                // Use now button
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: template.gradient, begin: Alignment.topLeft, end: Alignment.bottomRight),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _navigateToCreator(context, template);
                      },
                      icon: const Icon(HugeIcons.strokeRoundedInvoice01, size: 18),
                      label: Text('Crear Factura', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w700)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        foregroundColor: CkColors.neutral0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  void _navigateToCreator(BuildContext context, InvoiceTemplate template) {
    Map<String, dynamic>? existingData;
    if (template.id != 'blank') {
      existingData = {
        'description': template.defaultDescription ?? '',
        'line_items': template.items.map((item) => {
          'description': item.description,
          'quantity': item.quantity,
          'unit_price': item.unitPrice,
        }).toList(),
        'is_tax_applied': true,
      };
    }
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => InvoiceCreatorPage(existingInvoice: existingData, styleId: template.styleId)),
    );
  }
}

// ── Template Card ────────────────────────────────────────────────────────────

class _TemplateCard extends StatelessWidget {
  final InvoiceTemplate template;
  final bool isDark;
  final bool isDefault;
  final VoidCallback onTap;

  const _TemplateCard({required this.template, required this.isDark, this.isDefault = false, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final borderClr = isDark ? CkColors.neutral0.withValues(alpha: 0.07) : CkColors.neutral1000.withValues(alpha: 0.06);
    final textClr = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final subClr = isDark ? CkColors.white54 : CkColors.neutral500!;

    String tagLabel = '';
    if (template.tag == 'default') tagLabel = 'Default';
    else if (template.tag == 'popular') tagLabel = 'Popular';
    else if (template.tag == 'new') tagLabel = 'Nuevo';
    else if (template.tag == 'pro') tagLabel = 'Pro';

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: isDefault ? _green.withValues(alpha: 0.6) : (template.tag == 'default' ? _indigo.withValues(alpha: 0.5) : borderClr), width: isDefault || template.tag == 'default' ? 2 : 1),
          boxShadow: isDark ? [] : [BoxShadow(color: CkColors.neutral1000.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 3))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 80,
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: template.gradient, begin: Alignment.topLeft, end: Alignment.bottomRight),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(17)),
              ),
              child: Stack(children: [
                Positioned(right: -10, bottom: -10, child: Icon(template.icon, size: 64, color: CkColors.neutral0.withValues(alpha: 0.15))),
                Padding(padding: const EdgeInsets.all(16), child: Icon(template.icon, size: 28, color: CkColors.neutral0)),
                if (isDefault)
                  Positioned(
                    top: 8, right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: _green, borderRadius: BorderRadius.circular(20)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.star_rounded, size: 12, color: CkColors.neutral0),
                        const SizedBox(width: 3),
                        Text('Default', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w800, color: CkColors.neutral0)),
                      ]),
                    ),
                  )
                else if (tagLabel.isNotEmpty)
                  Positioned(
                    top: 10, right: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: CkColors.neutral0.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(20)),
                      child: Text(tagLabel, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w800, color: CkColors.neutral0)),
                    ),
                  ),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(template.name, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w700, color: textClr), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 3),
                    Expanded(child: Text(template.description, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: subClr, height: 1.4), maxLines: 2, overflow: TextOverflow.ellipsis)),
                    if (template.items.isNotEmpty)
                      Row(children: [
                        Icon(HugeIcons.strokeRoundedTextNumberSign, size: 11, color: template.color),
                        const SizedBox(width: 3),
                        Text('${template.items.length} items', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w600, color: template.color)),
                      ]),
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

// ── Mini Invoice Preview (thumbnail in bottom sheet) ─────────────────────────

class _MiniInvoicePreview extends StatelessWidget {
  final InvoiceTemplate template;
  final bool isDark;
  const _MiniInvoicePreview({required this.template, required this.isDark});

  @override
  Widget build(BuildContext context) {
    const dark = CkColors.neutral800;
    const accent = CkColors.info500;
    const gray = CkColors.neutral500;
    const lightBg = CkColors.neutral100;
    final items = template.items.isEmpty
        ? [_PrefilledItem(description: 'Servicio / Producto', quantity: 1, unitPrice: 100)]
        : template.items;
    final total = items.take(3).fold<double>(0, (s, i) => s + i.unitPrice * i.quantity);
    final f = (double v) => v.toStringAsFixed(2);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: CkColors.neutral0,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: isDark ? CkColors.white12 : CkColors.neutral200),
        boxShadow: [BoxShadow(color: CkColors.neutral1000.withOpacity(0.06), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Row 1: Business name (left) + Connek logo & invoice meta (right)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left: business
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Miguel Montilla -\nEspecialista Hipotecario TD', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w800, color: dark, height: 1.3)),
                    const SizedBox(height: 2),
                    Text('7808027648', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 6, color: gray)),
                    Text('No Address', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 6, color: gray)),
                  ],
                )),
                // Right: connek logo + meta
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Image.asset('assets/images/conneck_logo_dark.png', height: 22,
                      errorBuilder: (_, __, ___) => Text('connek', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w800, color: dark, fontStyle: FontStyle.italic))),
                    const SizedBox(height: 6),
                    Text('Invoice number:', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 5, color: gray, fontStyle: FontStyle.italic)),
                    Text('No: INV-000277', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, fontWeight: FontWeight.w700, color: dark)),
                    const SizedBox(height: 2),
                    Text('Issued:', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 5, color: gray, fontStyle: FontStyle.italic)),
                    Text('2026-03-23', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, fontWeight: FontWeight.w700, color: dark)),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // ── Row 2: BILL FROM | BILL TO | AMOUNT DUE
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // BILL FROM
                  Expanded(child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: lightBg, borderRadius: BorderRadius.circular(4), border: Border.all(color: CkColors.neutral200)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('BILL FROM:', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 5, fontWeight: FontWeight.w700, color: gray, letterSpacing: 0.3)),
                      const SizedBox(height: 3),
                      Text('Miguel Montilla -\nEspecialista Hipotecario TD', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 6, fontWeight: FontWeight.w700, color: dark, height: 1.3)),
                      const SizedBox(height: 2),
                      Text('7808027648', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 5, color: gray)),
                      Text('No Address', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 5, color: gray)),
                    ]),
                  )),
                  const SizedBox(width: 6),
                  // BILL TO
                  Expanded(child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: lightBg, borderRadius: BorderRadius.circular(4), border: Border.all(color: CkColors.neutral200)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('BILL TO:', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 5, fontWeight: FontWeight.w700, color: gray, letterSpacing: 0.3)),
                      const SizedBox(height: 3),
                      Text('Pepito pepino', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 6, fontWeight: FontWeight.w700, color: dark)),
                      const SizedBox(height: 2),
                      Text('5141231212', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 5, color: gray)),
                      Text('pepito@gmail.com', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 5, color: gray)),
                    ]),
                  )),
                  const SizedBox(width: 6),
                  // AMOUNT DUE
                  Container(
                    width: 80,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(4)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('AMOUNT DUE', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 5, fontWeight: FontWeight.w700, color: CkColors.white70, letterSpacing: 0.3)),
                      const SizedBox(height: 4),
                      Text('CAD', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 6, color: CkColors.white70)),
                      Text('\$ ${f(total)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w900, color: CkColors.neutral0)),
                      const SizedBox(height: 4),
                      Text('Due: 2026-03-23', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 5, color: CkColors.white60)),
                    ]),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),
          // Divider
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(height: 1, color: CkColors.neutral200),
          ),
          const SizedBox(height: 6),

          // ── Row 3: Items table
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(children: [
              // Header
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(children: [
                  Expanded(flex: 5, child: Text('DESCRIPTION', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 6, fontWeight: FontWeight.w700, color: gray, letterSpacing: 0.5))),
                  SizedBox(width: 28, child: Text('QTY', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 6, fontWeight: FontWeight.w700, color: gray, letterSpacing: 0.5), textAlign: TextAlign.center)),
                  SizedBox(width: 44, child: Text('PRICE', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 6, fontWeight: FontWeight.w700, color: gray, letterSpacing: 0.5), textAlign: TextAlign.right)),
                  SizedBox(width: 44, child: Text('TOTAL', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 6, fontWeight: FontWeight.w700, color: gray, letterSpacing: 0.5), textAlign: TextAlign.right)),
                ]),
              ),
              Container(height: 0.5, color: CkColors.neutral200),
              // Rows
              ...items.take(3).indexed.map((entry) {
                final (i, item) = entry;
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(color: i.isEven ? CkColors.neutral0 : CkColors.neutral50),
                  child: Row(children: [
                    Expanded(flex: 5, child: Text(item.description, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, color: dark), overflow: TextOverflow.ellipsis)),
                    SizedBox(width: 28, child: Text('${item.quantity}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, color: gray), textAlign: TextAlign.center)),
                    SizedBox(width: 44, child: Text('\$ ${f(item.unitPrice)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, color: gray), textAlign: TextAlign.right)),
                    SizedBox(width: 44, child: Text('\$ ${f(item.unitPrice * item.quantity)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, fontWeight: FontWeight.w600, color: dark), textAlign: TextAlign.right)),
                  ]),
                );
              }),
            ]),
          ),

          const SizedBox(height: 8),

          // ── Row 4: Totals (right-aligned)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text('SUBTOTAL:', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 6, color: CkColors.neutral500)),
                  const SizedBox(width: 8),
                  SizedBox(width: 50, child: Text('\$ ${f(total)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, fontWeight: FontWeight.w600, color: dark), textAlign: TextAlign.right)),
                ]),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text('TPS (5.00%):', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 6, color: CkColors.neutral500)),
                  const SizedBox(width: 8),
                  SizedBox(width: 50, child: Text('\$ 0.00', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, fontWeight: FontWeight.w600, color: dark), textAlign: TextAlign.right)),
                ]),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text('TVQ (9.975%):', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 6, color: CkColors.neutral500)),
                  const SizedBox(width: 8),
                  SizedBox(width: 50, child: Text('\$ 0.00', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, fontWeight: FontWeight.w600, color: dark), textAlign: TextAlign.right)),
                ]),
                const SizedBox(height: 4),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text('TOTAL AMOUNT:', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, fontWeight: FontWeight.w700, color: dark)),
                  const SizedBox(width: 8),
                  Text('\$ ${f(total)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w900, color: CkColors.success600)),
                ]),
              ],
            ),
          ),

          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _MiniTotalRow extends StatelessWidget {
  final String label;
  final String value;
  const _MiniTotalRow({required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 1),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 6, color: CkColors.neutral500)),
        const SizedBox(width: 12),
        Text(value, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, fontWeight: FontWeight.w600, color: CkColors.neutral800)),
      ]),
    );
  }
}

// ── Full Preview Page ────────────────────────────────────────────────────────

class _InvoiceFullPreviewPage extends StatelessWidget {
  final InvoiceTemplate template;
  const _InvoiceFullPreviewPage({required this.template});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final textClr = isDark ? CkColors.neutral0 : CkColors.neutral800;
    const dark = CkColors.neutral800;
    const accent = CkColors.info500;
    const gray = CkColors.neutral500;
    const lightBg = CkColors.neutral100;

    final items = template.items.isEmpty
        ? [
            _PrefilledItem(description: 'Servicio profesional', quantity: 1, unitPrice: 250),
            _PrefilledItem(description: 'Materiales', quantity: 2, unitPrice: 75),
            _PrefilledItem(description: 'Impuestos adicionales', quantity: 1, unitPrice: 30),
          ]
        : template.items;
    final subtotal = items.fold<double>(0, (s, i) => s + i.unitPrice * i.quantity);
    final tps = subtotal * 0.05;
    final tvq = subtotal * 0.09975;
    final total = subtotal + tps + tvq;
    final f = (double v) => v.toStringAsFixed(2);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            // Back + title
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Row(children: [
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral0, borderRadius: BorderRadius.circular(12)),
                      child: Icon(Icons.arrow_back_ios_new_rounded, size: 16, color: textClr),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: Text('Vista previa', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 22, fontWeight: FontWeight.w800, color: textClr, letterSpacing: -0.5))),
                ]),
              ),
            ),

            // Invoice card
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 500),
                  decoration: BoxDecoration(
                    color: CkColors.neutral0,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [BoxShadow(color: CkColors.neutral1000.withOpacity(0.08), blurRadius: 16, offset: const Offset(0, 4))],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Header: Business name + Connek logo ──
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Mi Negocio', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w800, color: dark, height: 1.3), maxLines: 2, overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 4),
                                Text('000-000-0000', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: gray)),
                                Text('No Address', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: gray)),
                              ],
                            )),
                            const SizedBox(width: 12),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Image.asset('assets/images/conneck_logo_dark.png', height: 32,
                                  errorBuilder: (_, __, ___) => Text('connek', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 20, fontWeight: FontWeight.w800, color: dark, fontStyle: FontStyle.italic))),
                                const SizedBox(height: 10),
                                Text('Invoice number:', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: gray, fontStyle: FontStyle.italic)),
                                Text('No: INV-000001', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700, color: dark)),
                                const SizedBox(height: 4),
                                Text('Issued:', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: gray, fontStyle: FontStyle.italic)),
                                Text('2026-03-30', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700, color: dark)),
                              ],
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // ── BILL FROM / BILL TO / AMOUNT DUE ──
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: LayoutBuilder(builder: (ctx, constraints) {
                          final narrow = constraints.maxWidth < 400;
                          final billFrom = Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: lightBg, borderRadius: BorderRadius.circular(6), border: Border.all(color: CkColors.neutral200)),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('BILL FROM:', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w700, color: gray, letterSpacing: 0.3)),
                              const SizedBox(height: 4),
                              Text('Mi Negocio', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700, color: dark), maxLines: 2, overflow: TextOverflow.ellipsis),
                              const SizedBox(height: 3),
                              Text('000-000-0000', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: gray)),
                              Text('No Address', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: gray)),
                            ]),
                          );
                          final billTo = Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: lightBg, borderRadius: BorderRadius.circular(6), border: Border.all(color: CkColors.neutral200)),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('BILL TO:', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w700, color: gray, letterSpacing: 0.3)),
                              const SizedBox(height: 4),
                              Text('Cliente Ejemplo', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700, color: dark)),
                              const SizedBox(height: 3),
                              Text('000-000-0000', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: gray)),
                              Text('cliente@email.com', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: gray)),
                            ]),
                          );
                          final amountDue = Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(6)),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('AMOUNT DUE', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w700, color: CkColors.white70, letterSpacing: 0.3)),
                              const SizedBox(height: 6),
                              Text('CAD', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: CkColors.white70)),
                              FittedBox(fit: BoxFit.scaleDown, child: Text('\$ ${f(total)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 20, fontWeight: FontWeight.w900, color: CkColors.neutral0))),
                              const SizedBox(height: 6),
                              Text('Due: 2026-04-23', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: CkColors.white60)),
                            ]),
                          );

                          if (narrow) {
                            return Column(children: [
                              Row(children: [Expanded(child: billFrom), const SizedBox(width: 8), Expanded(child: billTo)]),
                              const SizedBox(height: 8),
                              SizedBox(width: double.infinity, child: amountDue),
                            ]);
                          }
                          return IntrinsicHeight(child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: billFrom),
                              const SizedBox(width: 10),
                              Expanded(child: billTo),
                              const SizedBox(width: 10),
                              SizedBox(width: 130, child: amountDue),
                            ],
                          ));
                        }),
                      ),

                      const SizedBox(height: 20),

                      // Divider
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Container(height: 1, color: CkColors.neutral200),
                      ),
                      const SizedBox(height: 10),

                      // ── Items table ──
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(children: [
                          // Header
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(children: [
                              Expanded(flex: 5, child: Text('DESCRIPTION', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w700, color: gray, letterSpacing: 0.5))),
                              SizedBox(width: 40, child: Text('QTY', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w700, color: gray, letterSpacing: 0.5), textAlign: TextAlign.center)),
                              SizedBox(width: 70, child: Text('PRICE', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w700, color: gray, letterSpacing: 0.5), textAlign: TextAlign.right)),
                              SizedBox(width: 70, child: Text('TOTAL', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w700, color: gray, letterSpacing: 0.5), textAlign: TextAlign.right)),
                            ]),
                          ),
                          Container(height: 1, color: CkColors.neutral200),
                          // Rows
                          ...items.indexed.map((entry) {
                            final (i, item) = entry;
                            return Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: i.isEven ? CkColors.neutral0 : CkColors.neutral50,
                                border: const Border(bottom: BorderSide(color: CkColors.neutral100, width: 0.5)),
                              ),
                              child: Row(children: [
                                Expanded(flex: 5, child: Text(item.description, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: dark))),
                                SizedBox(width: 40, child: Text('${item.quantity}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: gray), textAlign: TextAlign.center)),
                                SizedBox(width: 70, child: Text('\$ ${f(item.unitPrice)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: gray), textAlign: TextAlign.right)),
                                SizedBox(width: 70, child: Text('\$ ${f(item.unitPrice * item.quantity)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600, color: dark), textAlign: TextAlign.right)),
                              ]),
                            );
                          }),
                        ]),
                      ),

                      const SizedBox(height: 16),

                      // ── Totals ──
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          children: [
                            _FullTotalRow(label: 'SUBTOTAL:', value: '\$ ${f(subtotal)}'),
                            _FullTotalRow(label: 'TPS (5.00%):', value: '\$ ${f(tps)}'),
                            _FullTotalRow(label: 'TVQ (9.975%):', value: '\$ ${f(tvq)}'),
                            const SizedBox(height: 8),
                            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                              Text('TOTAL AMOUNT:', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w700, color: dark)),
                              const SizedBox(width: 10),
                              Text('\$ ${f(total)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 22, fontWeight: FontWeight.w900, color: CkColors.success600)),
                            ]),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // ── Connek footer ──
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        color: CkBnk.bnk2,
                        child: Row(children: [
                          Image.asset('assets/images/conneck_logo_white.png', height: 14, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                          const SizedBox(width: 8),
                          Expanded(child: Text(
                            'Powered by Connek · connek.app · All rights reserved © ${DateTime.now().year}',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 8, color: CkColors.white38),
                          )),
                        ]),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 40)),
          ],
        ),
      ),
    );
  }
}

class _FullTotalRow extends StatelessWidget {
  final String label;
  final String value;
  const _FullTotalRow({required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: CkColors.neutral500)),
        const SizedBox(width: 16),
        SizedBox(width: 80, child: Text(value, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600, color: CkColors.neutral800), textAlign: TextAlign.right)),
      ]),
    );
  }
}

// ── Style resolver ───────────────────────────────────────────────────────────

InvoiceStyle _resolveStyle(String styleId) {
  switch (styleId) {
    case 'connek': return _styleConnek;
    case 'service': return _styleService;
    case 'spa': return _styleSpa;
    case 'construction': return _styleConstruction;
    case 'cleaning': return _styleCleaning;
    case 'freelance': return _styleFreelance;
    case 'restaurant': return _styleRestaurant;
    case 'photo': return _stylePhoto;
    case 'tutor': return _styleTutor;
    case 'medical': return _styleMedical;
    case 'legal': return _styleLegal;
    case 'tech': return _styleTech;
    case 'retail': return _styleRetail;
    case 'elegant': return _styleElegant;
    case 'nature': return _styleNature;
    case 'minimal': return _styleMinimal;
    default: return _styleConnek;
  }
}
