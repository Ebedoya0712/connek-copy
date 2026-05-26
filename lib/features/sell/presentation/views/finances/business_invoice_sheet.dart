import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:printing/printing.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../core/theme/locale_provider.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import '../../../services/fiscal_service.dart';
import '../../../../office/services/ocr_invoice_service.dart';
import '../../../../chat/presentation/providers/chat_provider.dart';

import '../../providers/business_provider.dart';
import '../../sheets/business_service_sheet.dart';
import '../services/business_resource_sheet.dart';
import '../../../../leads/models/lead_model.dart';
import 'package:connek_frontend/features/booking/providers/booking_provider.dart';
import 'business_invoice_details_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessInvoiceSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic>? initialData;
  // Pre-fill from a completed booking. Keys: booking_id (int?), service_name, price_cents (int), client_name, lead_id (int?)
  final Map<String, dynamic>? prefilledBooking;
  /// Pre-select document type: 'factura' or 'estimacion'.
  final String? initialDocType;

  const BusinessInvoiceSheet({
    super.key,
    this.initialData,
    this.prefilledBooking,
    this.initialDocType,
  });

  @override
  ConsumerState<BusinessInvoiceSheet> createState() =>
      _BusinessInvoiceSheetState();
}

class _BusinessInvoiceSheetState extends ConsumerState<BusinessInvoiceSheet> {
  // State
  // Multi-client: list of selected lead IDs (single element for edit mode)
  final List<int> _selectedLeadIds = [];
  // Quick-created leads (not yet persisted to provider)
  final List<Lead> _extraLeads = [];
  final List<BusinessInvoiceItem> _items = [];
  bool _isLoading = false;
  bool _isOcrLoading = false;
  DateTime? _invoiceDate;
  bool _leadAutoMatched = false;
  bool _hasPersistedChanges = false;
  int? _lastQuoteId;
  String _documentType = 'factura';
  int _itemsPage = 0;
  static const int _kItemsPerPage = 5;
  List<Map<String, dynamic>> _catalogItems = [];
  bool _applyTax = true;
  double _taxRate = 0.18; // ITBIS standard 18%
  
  // Fiscal (NCF) State
  bool _isFiscal = false;
  NCFType _ncfType = NCFType.creditoFiscal;
  final TextEditingController _rncController = TextEditingController();
  // Per-lead details cache: leadId → {email, phone, address}
  final Map<int, Map<String, dynamic>> _clientDetailsMap = {};

  // Quick-add bar state
  final _qaNameCtrl  = TextEditingController();
  final _qaQtyCtrl   = TextEditingController(text: '1');
  final _qaPriceCtrl = TextEditingController();
  final _qaNameFocus = FocusNode();
  Set<BusinessInvoiceItem>? _recentlyAddedStore;
  Set<BusinessInvoiceItem> get _recentlyAdded => _recentlyAddedStore ??= {};

  // Quick-add dropdown
  List<Map<String, dynamic>>? _qaSuggestionsStore;
  List<Map<String, dynamic>> get _qaSuggestions => _qaSuggestionsStore ??= [];
  set _qaSuggestions(List<Map<String, dynamic>> v) => _qaSuggestionsStore = v;
  bool _qaShowDropdown = false;

  void _closeSheetToInvoices() {
    Navigator.pop(context, {
      'refreshInvoices': _hasPersistedChanges,
      'createdQuoteId': _lastQuoteId,
    });
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialDocType != null) {
      _documentType = widget.initialDocType!;
    }
    if (widget.initialData != null) {
      _initFormData();
    } else if (widget.prefilledBooking != null) {
      final bk = widget.prefilledBooking!;
      final priceCents = (bk['price_cents'] as num?)?.toInt() ?? 0;
      _items.add(
        BusinessInvoiceItem(
          title: (bk['service_name'] as String?)?.isNotEmpty == true
              ? bk['service_name'] as String
              : 'Servicio',
          price: priceCents / 100.0,
          qty: 1,
        ),
      );
      final leadId = bk['lead_id'] as int?;
      if (leadId != null) {
        _selectedLeadIds.add(leadId);
        _leadAutoMatched = true;
      }
      // Load consumed resources if booking_id is provided
      final bookingId = bk['booking_id'] as int?;
      if (bookingId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _loadConsumedResources(bookingId));
      }
    } else {
      _items.add(BusinessInvoiceItem());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCatalog());
  }

  @override
  void dispose() {
    _qaNameCtrl.dispose();
    _qaQtyCtrl.dispose();
    _qaPriceCtrl.dispose();
    _qaNameFocus.dispose();
    _rncController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    // Use .future so we always get fresh data even after ref.invalidate()
    final businessData = await ref.read(businessProvider.future);
    final businessId = businessData.businessProfile?['id'];
    if (businessId == null) return;

    final items = <Map<String, dynamic>>[];

    for (final s in businessData.services) {
      final name = (s['name'] as String? ?? '').trim();
      if (name.isEmpty) continue;
      items.add({
        'name': name,
        'price': ((s['price_cents'] ?? 0) as num) / 100.0,
        'type': 'service',
        'description': s['description'] ?? '',
        'imageUrl': '',
        'resourceId': null,
      });
    }

    try {
      final intId = businessId is int ? businessId : int.tryParse('$businessId');
      if (intId != null) {
        final db = Supabase.instance.client;

        // Query resources table filtered by type=Material
        try {
          final rawResources = await db
              .from('resources')
              .select()
              .eq('business_id', intId)
              .eq('resource_type', 'Material')
              .order('name');
          for (final r in (rawResources as List)) {
            final name = (r['name'] as String? ?? '').trim();
            if (name.isEmpty) continue;
            items.add({
              'name': name,
              'price': ((r['unit_price_cents'] ?? r['price_cents'] ?? 0) as num) / 100.0,
              'type': 'material',
              'description': r['description'] ?? '',
              'imageUrl': r['profile_image'] ?? '',
              'resourceId': r['id'],
            });
          }
        } catch (e) {
          debugPrint('Error loading resources: $e');
        }

        // Query materials table (legacy)
        try {
          final rawMaterials = await db
              .from('materials')
              .select()
              .eq('business_id', intId)
              .order('name');
          for (final m in (rawMaterials as List)) {
            final name = (m['name'] as String? ?? '').trim();
            if (name.isEmpty) continue;
            // Avoid duplicates
            if (items.any((x) => x['type'] == 'material' && x['name'] == name)) continue;
            items.add({
              'name': name,
              'price': ((m['price_cents'] ?? m['unit_price_cents'] ?? 0) as num) / 100.0,
              'type': 'material',
              'description': m['description'] ?? '',
              'imageUrl': m['profile_image'] ?? m['image_url'] ?? '',
              'resourceId': m['resource_id'] ?? m['id'],
            });
          }
        } catch (e) {
          debugPrint('Error loading legacy materials: $e');
        }
      }
    } catch (e) {
      debugPrint('Error loading catalog: $e');
    }

    if (mounted) setState(() => _catalogItems = items);
  }

  Future<void> _loadConsumedResources(int bookingId) async {
    try {
      final usages = await ref.read(bookingResourceUsagesProvider('booking_$bookingId').future);
      final billableUsages = usages.where((u) => u.billable == true).toList();
      if (billableUsages.isNotEmpty && mounted) {
        setState(() {
          for (final usage in billableUsages) {
            final price = usage.unitPriceCents != null ? usage.unitPriceCents! / 100.0 : 0.0;
            _items.add(
              BusinessInvoiceItem(
                title: usage.resourceName,
                price: price,
                qty: usage.quantity.round().clamp(1, 9999),
                itemType: 'material',
                resourceId: usage.resourceId,
                description: usage.notes ?? '',
              ),
            );
          }
        });
      }
    } catch (e) {
      debugPrint('Error loading consumed resources: $e');
    }
  }

  /// Add a lead to the selection (multi-client). No-op if already selected.
  void _addSelectedLead(int leadId, {int? clientId}) {
    if (_selectedLeadIds.contains(leadId)) return;
    setState(() => _selectedLeadIds.add(leadId));
    final resolvedClientId = clientId ?? (() {
      final all = [...(ref.read(businessProvider).value?.recentLeads ?? []), ..._extraLeads];
      return all.cast<Lead?>().firstWhere((l) => l?.id == leadId, orElse: () => null)?.clientId;
    })();
    if (resolvedClientId != null) _fetchClientDetailsForLead(leadId, resolvedClientId);
  }

  /// Remove a lead from the selection.
  void _removeSelectedLead(int leadId) {
    setState(() {
      _selectedLeadIds.remove(leadId);
      _clientDetailsMap.remove(leadId);
    });
  }

  Future<void> _fetchClientDetailsForLead(int leadId, int clientId) async {
    try {
      final data = await Supabase.instance.client
          .from('client')
          .select('email, phone, address')
          .eq('id', clientId)
          .maybeSingle();
      if (mounted && data != null) {
        setState(() => _clientDetailsMap[leadId] = Map<String, dynamic>.from(data as Map));
      }
    } catch (_) {}
  }

  void _initFormData() {
    final data = widget.initialData!;

    // Lead ID (may be int or numeric string in both raw and display formats)
    final rawLeadId = data['lead_id'];
    if (rawLeadId != null) {
      final leadId = int.tryParse(rawLeadId.toString());
      if (leadId != null) _selectedLeadIds.add(leadId);
    }

    // Document type
    if (data['document_type'] != null) {
      _documentType = data['document_type'].toString();
    }

    // Tax flags from display map (may be overwritten after full fetch)
    _applyTax = data['isTaxApplied'] == true;

    // Placeholder item so the list is never empty before async load
    final amountCents = (data['amountCents'] ?? data['raw_amount_cents'] ?? 0) as num;
    _items.add(BusinessInvoiceItem(
      title: data['title'] ?? data['description'] ?? 'Servicio',
      price: amountCents / 100.0,
      qty: 1,
    ));

    // Fetch the actual line items asynchronously
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadFullQuoteForEdit());
  }

  /// Fetches the full quote and replaces the placeholder item with real line items.
  Future<void> _loadFullQuoteForEdit() async {
    final rawId = widget.initialData?['raw_id'];
    if (rawId == null || !mounted) return;
    final quoteId = int.tryParse(rawId.toString());
    if (quoteId == null) return;

    try {
      final repo = ref.read(businessRepositoryProvider);
      final full = await repo.getFullQuote(quoteId);
      if (full == null || !mounted) return;

      // Normalize line_items — Supabase may return JSONB as a decoded List or as a JSON string
      dynamic rawLineItems = full['line_items'] ?? full['items'];
      if (rawLineItems is String && rawLineItems.isNotEmpty) {
        try { rawLineItems = jsonDecode(rawLineItems); } catch (_) { rawLineItems = null; }
      }

      // Fall back: items may be encoded inside the description field as JSON
      if ((rawLineItems == null || (rawLineItems is List && rawLineItems.isEmpty))) {
        final descRaw = full['description']?.toString() ?? '';
        if (descRaw.startsWith('{"_i":')) {
          try {
            final decoded = jsonDecode(descRaw) as Map<String, dynamic>;
            if (decoded['_i'] is List) rawLineItems = decoded['_i'] as List;
          } catch (_) {}
        }
      }

      if (rawLineItems is List && rawLineItems.isNotEmpty) {
        // Total amount so we can infer price when old items lack it
        final totalCents = (full['amountCents'] ?? full['amount_cents'] ?? 0) as num;
        final totalAmt = totalCents / 100.0;

        final parsed = rawLineItems.map<BusinessInvoiceItem>((i) {
          // Description: prefer description, fall back to title/name
          final desc = i['description']?.toString().isNotEmpty == true
              ? i['description'].toString()
              : (i['title']?.toString().isNotEmpty == true
                  ? i['title'].toString()
                  : (i['name']?.toString() ?? 'Ítem'));

          final qty = ((i['quantity'] ?? i['qty'] ?? 1) as num).toInt().clamp(1, 9999);

          // Unit price: try all known field names; if zero, fall back to totalAmt / itemCount
          double unitP = ((i['unit_price'] ?? i['price'] ?? i['unitPrice'] ?? 0) as num).toDouble();
          if (unitP == 0 && rawLineItems.length == 1) unitP = totalAmt;

          return BusinessInvoiceItem(
            title: desc,
            price: unitP,
            qty: qty,
            itemType: i['type']?.toString() ?? 'manual',
            resourceId: (i['resourceId'] ?? i['resource_id']) as int?,
          );
        }).toList();

        if (mounted) {
          setState(() {
            _items
              ..clear()
              ..addAll(parsed);
          });
        }
      }

      // Reload tax/fiscal settings from full quote
      final isTax = full['isTaxApplied'] == true || full['is_tax_applied'] == true;
      final taxCents = ((full['taxAmountCents'] ?? full['tax_amount_cents'] ?? 0) as num).toDouble();
      final isFiscal = full['isFiscal'] == true || full['is_fiscal'] == true;
      final rnc = full['rnc']?.toString() ?? '';

      if (mounted) {
        setState(() {
          _applyTax = isTax;
          if (isTax && taxCents > 0 && _subTotal > 0) {
            _taxRate = (taxCents / 100.0) / _subTotal;
          }
          _isFiscal = isFiscal;
          if (rnc.isNotEmpty) _rncController.text = rnc;
        });
      }
    } catch (e) {
      debugPrint('Error loading full quote for edit: $e');
    }
  }

  // --- Logic ---

  Future<void> _scanInvoice() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
        withData: true,
      );
      if (result == null) return;
      final file = result.files.single;
      if (file.bytes == null) return;

      setState(() => _isOcrLoading = true);

      final businessId = ref
          .read(businessProvider)
          .value
          ?.businessProfile?['id'];
      if (businessId == null) {
        setState(() => _isOcrLoading = false);
        return;
      }

      final ocr = await OcrInvoiceService.readFromBytes(
        bytes: file.bytes!,
        ext: file.extension ?? 'pdf',
        businessId: businessId as int,
      );

      if (!mounted) return;
      setState(() => _isOcrLoading = false);

      if (ocr == null || !ocr.hasUsefulData) {
        await AppDialog.alert(
          context,
          title: 'Sin datos',
          description:
              'No se pudo extraer información de la factura. Intenta con una imagen más clara o agrega los items manualmente.',
        );
        return;
      }

      // Show confirmation dialog with extracted items
      if (!mounted) return;
      final confirmed = await _showOcrConfirmDialog(ocr);
      if (confirmed == true && mounted) {
        setState(() {
          for (final item in ocr.items) {
            _items.add(
              BusinessInvoiceItem(
                title: item.name,
                price: item.unitPrice ?? (item.totalPrice ?? 0),
                qty: item.quantity.round().clamp(1, 999),
              ),
            );
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isOcrLoading = false);
        await AppDialog.alert(
          context,
          title: 'Error al escanear',
          description: e.toString(),
        );
      }
    }
  }

  Future<bool?> _showOcrConfirmDialog(OcrInvoiceData ocr) {
    return showShadDialog<bool>(
      context: context,
      builder: (ctx) => ShadDialog.alert(
        title: const Row(
          children: [
            Icon(HugeIcons.strokeRoundedSparkles, size: 18),
            SizedBox(width: 8),
            Text('Factura detectada'),
          ],
        ),
        description: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (ocr.supplier != null)
                Text(
                  'Proveedor: ${ocr.supplier}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              if (ocr.invoiceNumber != null)
                Text('Número: ${ocr.invoiceNumber}'),
              if (ocr.total != null)
                Text('Total detectado: \$${ocr.total!.toStringAsFixed(2)}'),
              const SizedBox(height: 8),
              Text(
                '${ocr.items.length} item${ocr.items.length != 1 ? 's' : ''} detectado${ocr.items.length != 1 ? 's' : ''}:',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              ...ocr.items
                  .take(8)
                  .map(
                    (i) => Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        '• ${i.name}'
                        '${i.quantity != 1 ? ' ×${i.quantity.toStringAsFixed(i.quantity == i.quantity.roundToDouble() ? 0 : 1)}' : ''}'
                        '${i.unitPrice != null ? '  —  \$${i.unitPrice!.toStringAsFixed(2)}' : ''}',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
              if (ocr.items.length > 8)
                Text(
                  '… y ${ocr.items.length - 8} más',
                  style: const TextStyle(fontSize: 12, color: CkColors.neutral500),
                ),
            ],
          ),
        ),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ShadButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Importar items'),
          ),
        ],
      ),
    );
  }

  void _removeItem(int index) {
    setState(() {
      _items.removeAt(index);
      final maxPage = _items.isEmpty ? 0 : ((_items.length - 1) ~/ _kItemsPerPage);
      if (_itemsPage > maxPage) _itemsPage = maxPage;
    });
  }

  // Quick-entry parser: "Concrete 3x120" → {name, qty, price}
  static Map<String, dynamic>? _parseQuickEntry(String text) {
    final t = text.trim();
    for (final rx in [
      RegExp(r'^(.+?)\s+(\d+(?:\.\d+)?)[x×\*](\d+(?:\.\d+)?)\s*$', caseSensitive: false),
      RegExp(r'^(.+?)\s+(\d+(?:\.\d+)?)\s*@\s*(\d+(?:\.\d+)?)\s*$'),
      RegExp(r'^(.+?)\s+(\d+(?:\.\d+)?)\s+(\d+(?:\.\d+)?)\s*$'),
    ]) {
      final m = rx.firstMatch(t);
      if (m != null) {
        return {
          'name': m.group(1)!.trim(),
          'qty': double.parse(m.group(2)!).round().clamp(1, 9999),
          'price': double.parse(m.group(3)!),
        };
      }
    }
    return null;
  }

  void _qaOnTextChanged(String q) {
    if (q.trim().isEmpty) {
      if (_qaShowDropdown) setState(() { _qaShowDropdown = false; _qaSuggestions = []; });
      return;
    }
    final ql = q.trim().toLowerCase();
    final results = _catalogItems.where((c) {
      final name = (c['name'] as String? ?? '').toLowerCase();
      final desc = (c['description'] as String? ?? '').toLowerCase();
      return name.contains(ql) || desc.contains(ql);
    }).take(8).toList();
    setState(() { _qaSuggestions = results; _qaShowDropdown = true; });
  }

  void _qaApplyCatalogItem(Map<String, dynamic> s) {
    final qty = (int.tryParse(_qaQtyCtrl.text.trim()) ?? 1).clamp(1, 9999);
    final newItem = BusinessInvoiceItem(
      title: s['name'] as String? ?? '',
      price: ((s['price'] as num?) ?? 0).toDouble(),
      qty: qty,
      itemType: s['type'] as String? ?? 'manual',
      resourceId: s['resourceId'] as int?,
      description: s['description'] as String? ?? '',
      imageUrl: s['imageUrl'] as String? ?? '',
    );
    setState(() {
      _items.insert(0, newItem);
      _recentlyAdded.add(newItem);
      _itemsPage = 0;
      _qaNameCtrl.clear();
      _qaQtyCtrl.text = '1';
      _qaShowDropdown = false;
      _qaSuggestions = [];
    });
    Future.delayed(const Duration(milliseconds: 450), () {
      if (mounted) setState(() => _recentlyAdded.remove(newItem));
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) { if (mounted) _qaNameFocus.requestFocus(); },
    );
  }

  Future<void> _qaShowCreateDialog(String query) async {
    final theme = ShadTheme.of(context);
    setState(() { _qaShowDropdown = false; _qaSuggestions = []; });

    // Step 1: pick type via a card-list picker
    final selectedType = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(
              width: 40, height: 4, margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(color: theme.colorScheme.border, borderRadius: BorderRadius.circular(2)),
            )),
            Text('¿Qué tipo de concepto?',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: theme.colorScheme.foreground)),
            const SizedBox(height: 4),
            Text('Selecciona para usar el formulario correcto.',
              style: TextStyle(fontSize: 13, color: theme.colorScheme.mutedForeground)),
            const SizedBox(height: 18),
            for (final e in [
              ('item',     'Ítem manual',  'Agrega precio y cantidad directo',  HugeIcons.strokeRoundedTag01),
              ('service',  'Servicio',     'Usa el creador de servicios',       HugeIcons.strokeRoundedSettings01),
              ('material', 'Material',     'Usa el creador de recursos',        HugeIcons.strokeRoundedPackage),
            ])
              InkWell(
                onTap: () => Navigator.pop(ctx, e.$1),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: theme.colorScheme.border),
                  ),
                  child: Row(children: [
                    Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(e.$4, size: 20, color: theme.colorScheme.primary),
                    ),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.$2, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: theme.colorScheme.foreground)),
                      Text(e.$3, style: TextStyle(fontSize: 12, color: theme.colorScheme.mutedForeground)),
                    ])),
                    Icon(HugeIcons.strokeRoundedArrowRight01, color: theme.colorScheme.mutedForeground),
                  ]),
                ),
              ),
          ],
        ),
      ),
    );

    if (selectedType == null || !mounted) return;

    // Step 2a: Servicio → abre BusinessServiceSheet real
    if (selectedType == 'service') {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => DraggableScrollableSheet(
          initialChildSize: 0.92, minChildSize: 0.5, maxChildSize: 0.97,
          builder: (_, __) => ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            child: BusinessServiceSheet(type: 'service'),
          ),
        ),
      );
      if (!mounted) return;
      await _loadCatalog();
      if (query.trim().isNotEmpty) { _qaNameCtrl.text = query.trim(); _qaOnTextChanged(query.trim()); }
      return;
    }

    // Step 2b: Material → abre BusinessResourceSheet real
    if (selectedType == 'material') {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => DraggableScrollableSheet(
          initialChildSize: 0.92, minChildSize: 0.5, maxChildSize: 0.97,
          builder: (_, __) => ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            child: const BusinessResourceSheet(),
          ),
        ),
      );
      if (!mounted) return;
      await _loadCatalog();
      if (query.trim().isNotEmpty) { _qaNameCtrl.text = query.trim(); _qaOnTextChanged(query.trim()); }
      return;
    }

    // Step 2c: Ítem manual → formulario simple
    String name = query;
    String description = '';
    final priceCtrl = TextEditingController();
    final qtyDialogCtrl = TextEditingController(text: _qaQtyCtrl.text.trim().isEmpty ? '1' : _qaQtyCtrl.text.trim());

    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.background,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40, height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(color: theme.colorScheme.border, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  Text('Nuevo ítem',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: theme.colorScheme.foreground)),
                  const SizedBox(height: 14),
                  TextFormField(
                    initialValue: name,
                    onChanged: (v) => name = v,
                    decoration: InputDecoration(
                      labelText: 'Nombre *',
                      border: const OutlineInputBorder(),
                      isDense: true,
                      fillColor: theme.colorScheme.card,
                      filled: true,
                    ),
                    textCapitalization: TextCapitalization.sentences,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      SizedBox(
                        width: 80,
                        child: TextField(
                          controller: qtyDialogCtrl,
                          textAlign: TextAlign.center,
                          decoration: InputDecoration(
                            labelText: 'Cant.',
                            border: const OutlineInputBorder(),
                            isDense: true,
                            fillColor: theme.colorScheme.card,
                            filled: true,
                          ),
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: priceCtrl,
                          decoration: InputDecoration(
                            labelText: 'Precio (\$)',
                            border: const OutlineInputBorder(),
                            isDense: true,
                            fillColor: theme.colorScheme.card,
                            filled: true,
                          ),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    initialValue: description,
                    onChanged: (v) => description = v,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Descripción (opcional)',
                      border: const OutlineInputBorder(),
                      isDense: true,
                      fillColor: theme.colorScheme.card,
                      filled: true,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        if (name.trim().isEmpty) return;
                        Navigator.pop(ctx, {
                          'name': name.trim(),
                          'qty': (int.tryParse(qtyDialogCtrl.text.trim()) ?? 1).clamp(1, 9999),
                          'price': double.tryParse(priceCtrl.text.trim().replaceAll(',', '.')) ?? 0.0,
                          'description': description,
                        });
                      },
                      child: const Text('Agregar ítem'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (result == null || !mounted) return;

    final newItem = BusinessInvoiceItem(
      title: result['name'] as String,
      price: result['price'] as double,
      qty: (result['qty'] as int?) ?? 1,
      itemType: 'manual',
      description: result['description'] as String? ?? '',
    );

    setState(() {
      _items.insert(0, newItem);
      _recentlyAdded.add(newItem);
      _itemsPage = 0;
      _qaNameCtrl.clear();
    });
    Future.delayed(const Duration(milliseconds: 450), () {
      if (mounted) setState(() => _recentlyAdded.remove(newItem));
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) { if (mounted) _qaNameFocus.requestFocus(); },
    );
  }

  void _commitQuickAdd() {
    final raw = _qaNameCtrl.text.trim();
    if (raw.isEmpty) return;

    final parsed = _parseQuickEntry(raw);
    final String name;
    final int qty;
    final double price;

    final qtyFromField = int.tryParse(_qaQtyCtrl.text.trim()) ?? 1;

    if (parsed != null) {
      name  = parsed['name'] as String;
      qty   = parsed['qty'] as int;
      price = parsed['price'] as double;
    } else {
      name  = raw;
      qty   = qtyFromField.clamp(1, 9999);
      price = 0.0;
    }

    final newItem = BusinessInvoiceItem(title: name, qty: qty, price: price);
    setState(() {
      _items.insert(0, newItem);
      _recentlyAdded.add(newItem);
      _itemsPage = 0;
      _qaNameCtrl.clear();
      _qaQtyCtrl.text = '1';
    });
    Future.delayed(const Duration(milliseconds: 450), () {
      if (mounted) setState(() => _recentlyAdded.remove(newItem));
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) { if (mounted) _qaNameFocus.requestFocus(); },
    );
  }

  double get _subTotal => _items.fold(0, (sum, item) => sum + item.total);
  double get _taxAmount => _applyTax ? _subTotal * _taxRate : 0.0;
  double get _total => _subTotal + _taxAmount;

  void _previewInvoice() {
    final businessData = ref.read(businessProvider).value;
    final allLeads = [...businessData?.recentLeads ?? [], ..._extraLeads];
    final firstLeadId = _selectedLeadIds.firstOrNull;
    final selectedLead = firstLeadId != null
        ? allLeads.cast<Lead?>().firstWhere(
            (l) => l?.id == firstLeadId,
            orElse: () => null,
          )
        : null;
    final firstDetails = firstLeadId != null ? _clientDetailsMap[firstLeadId] : null;

    final amountCents = (_total * 100).toInt();
    final amountText = NumberFormat.currency(
      symbol: '\$',
      decimalDigits: 2,
    ).format(_total);

    final description = _items.isEmpty
        ? (_documentType == 'estimacion' ? 'Estimación' : 'Factura')
        : _items.map((e) => e.qty > 1 ? '${e.title} (x${e.qty})' : e.title).join(', ');

    final taxAmountCents = (_taxAmount * 100).toInt();
    final previewMap = {
      'id': '#INV-PREVIEW',
      'raw_id': null,
      'title': description,
      'amount': amountText,
      'amountCents': amountCents,
      'raw_amount_cents': amountCents,
      'taxAmountCents': taxAmountCents,
      'tax_amount_cents': taxAmountCents,
      'isTaxApplied': _applyTax,
      'document_type': _documentType,
      'rawDate': DateTime.now().toIso8601String(),
      'line_items': _items.where((e) => e.title.trim().isNotEmpty && e.price > 0).map((e) => {
        'title': e.title.trim(),
        'description': e.description.trim().isNotEmpty ? e.description.trim() : e.title.trim(),
        'detail': e.description.trim(),
        'quantity': e.qty,
        'unit_price': e.price,
        'total_price': e.price * e.qty,
      }).toList(),
      'client': {
        'id': selectedLead?.id,
        'name': selectedLead == null
            ? 'Cliente'
            : '${selectedLead.clientFirstName} ${selectedLead.clientLastName}'.trim(),
        'email': firstDetails?['email'],
        'phone': selectedLead?.clientPhone ?? firstDetails?['phone'],
        'image': selectedLead?.clientImageUrl,
      },
      'business': businessData?.businessProfile,
      'business_name': businessData?.businessProfile?['name'] ?? 'Mi Negocio',
    };

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.95,
        child: BusinessInvoiceDetailsSheet(invoice: previewMap),
      ),
    );
  }

  int? _extractQuoteId(Map<String, dynamic>? result) {
    if (result == null) return null;
    final direct = result['id'] ?? result['quote_id'] ?? result['raw_id'];
    if (direct is num) return direct.toInt();
    if (direct is String) return int.tryParse(direct);

    final nested = result['quote'];
    if (nested is Map) {
      final nestedId = nested['id'] ?? nested['quote_id'];
      if (nestedId is num) return nestedId.toInt();
      if (nestedId is String) return int.tryParse(nestedId);
    }
    return null;
  }

  Map<String, dynamic> _buildInvoiceMapForActions({
    required int quoteId,
    required int amountCents,
    required String description,
    required Lead? lead,
    required Map<String, dynamic>? businessProfile,
  }) {
    final amountText = NumberFormat.currency(
      symbol: '\$',
      decimalDigits: 2,
    ).format(amountCents / 100);

    final taxAmountCents = (_taxAmount * 100).toInt();
    return {
      'id': '#INV-${quoteId.toString().padLeft(6, '0')}',
      'raw_id': quoteId,
      'title': description.isEmpty ? 'Factura de Servicio' : description,
      'amount': amountText,
      'raw_amount_cents': amountCents,
      'taxAmountCents': taxAmountCents,
      'tax_amount_cents': taxAmountCents,
      'isTaxApplied': _applyTax,
      'rawDate': DateTime.now().toIso8601String(),
      'line_items': _items.where((e) => e.title.trim().isNotEmpty && e.price > 0).map((e) => {
        'title': e.title.trim(),
        'description': e.description.trim().isNotEmpty ? e.description.trim() : e.title.trim(),
        'detail': e.description.trim(),
        'quantity': e.qty,
        'unit_price': e.price,
        'total_price': e.price * e.qty,
      }).toList(),
      'client': {
        'id': lead?.id,
        'name': lead == null
            ? 'Cliente'
            : '${lead.clientFirstName} ${lead.clientLastName}'.trim(),
        'email': null,
        'phone': lead?.clientPhone,
        'image': lead?.clientImageUrl,
      },
      'business': businessProfile,
      'business_name': businessProfile?['name'] ?? 'Mi Negocio',
    };
  }

  Future<void> _downloadInvoicePdf(int quoteId) async {
    final repo = ref.read(businessRepositoryProvider);
    final bytes = await repo.getQuotePdfBytes(quoteId);
    if (bytes == null || bytes.length < 50) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo generar el PDF de la factura'),
        ),
      );
      return;
    }
    await Printing.layoutPdf(
      onLayout: (_) => bytes,
      name: 'Factura-${quoteId.toString().padLeft(6, '0')}',
    );
  }

  /// Auto-sends the invoice/estimate inside Connek chat.
  /// If no conversation exists with the client, shows an error — Connek is the only mandatory channel.
  Future<void> _autoSendDocument({
    required int quoteId,
    required Lead? lead,
    required String docType,
  }) async {
    if (lead == null) return;

    final docLabel = docType == 'estimacion' ? 'Estimación' : 'Factura';
    final description = _items.isEmpty
        ? docLabel
        : _items.map((e) => '${e.title} (x${e.qty})').join(', ');

    final content = jsonEncode({
      'quoteId': quoteId,
      'amount': _total,
      'currency': 'USD',
      'description': description,
      'status': 'pending',
      'created_at': DateTime.now().toIso8601String(),
    });

    // Find conversation with this client inside Connek
    try {
      final convs = await ref.read(chatProvider.future);
      final match = convs.cast<ChatConversation?>().firstWhere(
        (c) => c!.contactId == lead.clientId,
        orElse: () => null,
      );
      if (match != null) {
        await ref.read(chatProvider.notifier).sendMessage(
          match.id, content, contentType: 'invoice_request',
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$docLabel enviada a ${lead.clientFirstName} en Connek ✓'),
              backgroundColor: CkColors.success600,
              duration: const Duration(seconds: 3),
            ),
          );
        }
        return;
      }
    } catch (_) {}

    // No conversation found — try to create one and send automatically
    try {
      final businessData = await ref.read(businessProvider.future);
      final businessId = businessData.businessProfile?['id'] as int?;
      if (businessId != null) {
        final convId = await ref.read(chatProvider.notifier).createConversation(
              clientId: lead.clientId,
              businessId: businessId,
            );
        if (convId != null) {
          await ref.read(chatProvider.notifier).sendMessage(
                convId,
                content,
                contentType: 'invoice_request',
              );
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('$docLabel enviada a ${lead.clientFirstName} en Connek ✓'),
                backgroundColor: CkColors.success600,
                duration: const Duration(seconds: 3),
              ),
            );
          }
          return;
        }
      }
    } catch (_) {}

    // No conversation found — inform the business user
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$docLabel creada, pero ${lead.clientFirstName} no tiene chat en Connek. '
            'Compártela manualmente desde las opciones.',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }

  Future<void> _shareInsideConnek(int quoteId) async {
    final pdfUrl = await ref
        .read(businessRepositoryProvider)
        .getQuotePdfUrl(quoteId);
    final conversations = await ref.read(chatProvider.future);
    if (!mounted) return;

    if (conversations.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No tienes conversaciones disponibles')),
      );
      return;
    }

    final selectedConversationId = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Compartir en mensajes de Connek',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: conversations.length,
                itemBuilder: (_, index) {
                  final conv = conversations[index];
                  return ListTile(
                    leading: const Icon(HugeIcons.strokeRoundedMessage01),
                    title: Text(conv.displayName),
                    onTap: () => Navigator.pop(ctx, conv.id),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    if (selectedConversationId == null) return;

    final message = pdfUrl == null
        ? 'Factura #INV-${quoteId.toString().padLeft(6, '0')}'
        : 'Te comparto la factura #INV-${quoteId.toString().padLeft(6, '0')}: $pdfUrl';

    await ref
        .read(chatProvider.notifier)
        .sendMessage(selectedConversationId, message, contentType: 'text');

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Factura compartida en Connek')),
    );
  }

  Future<void> _shareExternalInvoice(int quoteId) async {
    final pdfUrl = await ref
        .read(businessRepositoryProvider)
        .getQuotePdfUrl(quoteId);
    final text = pdfUrl == null
        ? 'Factura #INV-${quoteId.toString().padLeft(6, '0')}'
        : 'Factura #INV-${quoteId.toString().padLeft(6, '0')}: $pdfUrl';

    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Compartir externamente',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedMessage01),
              title: const Text('WhatsApp'),
              onTap: () async {
                final uri = Uri.parse(
                  'https://wa.me/?text=${Uri.encodeComponent(text)}',
                );
                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
            ),
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedSent),
              title: const Text('Telegram'),
              onTap: () async {
                final uri = Uri.parse(
                  'https://t.me/share/url?url=${Uri.encodeComponent(pdfUrl ?? '')}&text=${Uri.encodeComponent(text)}',
                );
                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
            ),
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedCopy01),
              title: const Text('Copiar enlace/texto'),
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: text));
                if (!mounted || !ctx.mounted) return;
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Copiado al portapapeles')),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showInvoicePostCreateActions(
    Map<String, dynamic> invoiceMap,
  ) async {
    if (!mounted) return;
    final quoteId = (invoiceMap['raw_id'] as int?) ?? 0;
    if (quoteId <= 0) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                title: Text(
                  'Que deseas hacer ahora?',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text('Factura creada correctamente'),
              ),
              ListTile(
                leading: const Icon(HugeIcons.strokeRoundedReceiptDollar),
                title: const Text('Visualizar factura'),
                onTap: () {
                  Navigator.pop(ctx);
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => FractionallySizedBox(
                      heightFactor: 0.95,
                      child: BusinessInvoiceDetailsSheet(invoice: invoiceMap),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(HugeIcons.strokeRoundedDownload01),
                title: const Text('Descargar PDF'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _downloadInvoicePdf(quoteId);
                },
              ),
              ListTile(
                leading: const Icon(HugeIcons.strokeRoundedMessage01),
                title: const Text('Compartir con cliente'),
                subtitle: const Text('Enviar por mensajes'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _shareInsideConnek(quoteId);
                },
              ),
              ListTile(
                leading: const Icon(HugeIcons.strokeRoundedShare01),
                title: const Text('Compartir en apps externas'),
                subtitle: const Text('WhatsApp, Telegram y mas'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _shareExternalInvoice(quoteId);
                },
              ),
              ListTile(
                leading: const Icon(HugeIcons.strokeRoundedArrowLeft01),
                title: const Text('Volver a mis facturas'),
                onTap: () {
                  Navigator.pop(ctx);
                  _closeSheetToInvoices();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveDraft() => _saveInvoice(asDraft: true);

  Future<void> _saveInvoice({bool asDraft = false}) async {
    if (!asDraft && widget.initialData == null && _selectedLeadIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ref.read(translationProvider).value?['business_invoice_select_client_error'] ??
                'Selecciona al menos un cliente',
          ),
        ),
      );
      return;
    }

    if (_items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ref.read(translationProvider).value?['business_invoice_add_item_error'] ??
                'Agrega al menos un ítem',
          ),
        ),
      );
      return;
    }

    // Validate: all items must have a title and price > 0
    final invalidItems = _items.where((e) => e.title.trim().isEmpty || e.price <= 0).toList();
    if (invalidItems.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Todos los ítems deben tener nombre y precio')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final businessData = ref.read(businessProvider).value;
      if (businessData?.businessProfile == null) return;
      final allLeads = [...businessData?.recentLeads ?? [], ..._extraLeads];

      final amountCents = (_total * 100).toInt();
      // Only include valid items in the description string sent to backend
      final description = _items
          .where((e) => e.title.trim().isNotEmpty)
          .map((e) => e.qty > 1 ? '${e.title} (x${e.qty})' : e.title)
          .join(', ');
      final repo = ref.read(businessRepositoryProvider);

      // ── EDIT MODE: update existing single invoice ──────────────────────────
      if (widget.initialData != null) {
        final rawId = widget.initialData!['raw_id'];
        if (rawId != null) {
          final editPayload = <String, dynamic>{
            'amountCents': amountCents,
            'description': description,
            'document_type': _documentType,
            'taxAmountCents': (_taxAmount * 100).toInt(),
            'isTaxApplied': _applyTax,
            'isFiscal': _isFiscal,
            'items': _items.where((e) => e.title.trim().isNotEmpty && e.price > 0).map((e) => {
              'resourceId': e.resourceId,
              'qty': e.qty,
              'quantity': e.qty,
              'type': e.itemType,
              'title': e.title.trim(),
              'name': e.title.trim(),
              'description': e.description.trim().isNotEmpty ? e.description.trim() : e.title.trim(),
              'detail': e.description.trim(),
              'price': e.price,
              'unit_price': e.price,
              'total_price': e.price * e.qty,
            }).toList(),
          };
          if (asDraft) editPayload['status'] = 'draft';
          if (_isFiscal) {
            editPayload['ncf'] = ref.read(fiscalServiceProvider).generateNCF(_ncfType, DateTime.now().millisecond);
            editPayload['rnc'] = _rncController.text;
          }
          final updated = await repo.updateQuote(int.parse(rawId.toString()), editPayload);
          if (updated == null) throw Exception('No se pudo actualizar la factura');
        }
        _hasPersistedChanges = true;
        ref.invalidate(businessProvider);
        if (mounted) {
          final messenger = ScaffoldMessenger.of(context);
          final savedLabel = ref.read(translationProvider).value?['generic_saved'] ?? 'Guardado';
          _closeSheetToInvoices();
          messenger.showSnackBar(SnackBar(content: Text(savedLabel)));
        }
        return;
      }

      // ── CREATE MODE: one invoice per selected client ────────────────────────
      final bookingId = widget.prefilledBooking?['booking_id'] as int?;
      final createdIds = <int>[];

      for (final leadId in _selectedLeadIds) {
        int? quoteId;

        if (bookingId != null && _selectedLeadIds.first == leadId) {
          // Booking-linked quote only for the first (pre-matched) lead
          final result = await repo.createQuoteFromBooking(
            leadId: leadId,
            bookingId: bookingId,
            amountCents: amountCents,
            description: description,
            expiring: _invoiceDate,
          );
          quoteId = _extractQuoteId(result);
        } else {
          final payload = <String, dynamic>{
            'lead_id': leadId,
            'amountCents': amountCents,
            'description': description,
            'document_type': _documentType,
            'status': asDraft ? 'draft' : 'pending',
            'taxAmountCents': (_taxAmount * 100).toInt(),
            'isTaxApplied': _applyTax,
            'isFiscal': _isFiscal,
            'ncf': _isFiscal ? ref.read(fiscalServiceProvider).generateNCF(_ncfType, DateTime.now().millisecond) : null,
            'rnc': _isFiscal ? _rncController.text : null,
            'items': _items.where((e) => e.title.trim().isNotEmpty && e.price > 0).map((e) => {
              'resourceId': e.resourceId,
              'qty': e.qty,
              'quantity': e.qty,
              'type': e.itemType,
              'title': e.title.trim(),
              'name': e.title.trim(),
              'description': e.description.trim().isNotEmpty ? e.description.trim() : e.title.trim(),
              'detail': e.description.trim(),
              'price': e.price,
              'unit_price': e.price,
              'total_price': e.price * e.qty,
            }).toList(),
          };
          if (businessData!.services.isNotEmpty) {
            payload['service_id'] = businessData.services.first['id'];
          }
          final created = await repo.createQuote(payload);
          quoteId = _extractQuoteId(created);
        }

        if (quoteId != null && quoteId > 0) {
          createdIds.add(quoteId);
          final lead = allLeads.cast<Lead?>().firstWhere(
            (l) => l?.id == leadId,
            orElse: () => null,
          );
          await _autoSendDocument(quoteId: quoteId, lead: lead, docType: _documentType);
        }
      }

      if (createdIds.isEmpty) throw Exception('No se pudo guardar ninguna factura');

      _hasPersistedChanges = true;
      _lastQuoteId = createdIds.last;
      ref.invalidate(businessProvider);

      if (!mounted) return;

      // Single client → show post-create options sheet as before
      if (_selectedLeadIds.length == 1) {
        final lead = allLeads.cast<Lead?>().firstWhere(
          (l) => l?.id == _selectedLeadIds.first,
          orElse: () => null,
        );
        final invoiceMap = _buildInvoiceMapForActions(
          quoteId: createdIds.first,
          amountCents: amountCents,
          description: description,
          lead: lead,
          businessProfile: businessData?.businessProfile,
        );
        if (mounted) await _showInvoicePostCreateActions(invoiceMap);
      } else {
        // Multi-client → summary snackbar, close sheet
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${createdIds.length} ${_documentType == 'estimacion' ? 'estimaciones' : 'facturas'} '
                'creadas y enviadas ✓',
              ),
              backgroundColor: CkColors.success600,
              duration: const Duration(seconds: 4),
            ),
          );
          _closeSheetToInvoices();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};
    final businessData = ref.watch(businessProvider).value;
    final allLeads = <Lead>[...businessData?.recentLeads ?? [], ..._extraLeads];
    final businessClients = businessData?.clients ?? [];
    final theme = ShadTheme.of(context);

    // Auto-match lead by client name when opening from a booking
    if (widget.prefilledBooking != null && !_leadAutoMatched && allLeads.isNotEmpty) {
      final targetName = ((widget.prefilledBooking!['client_name'] as String?) ?? '').toLowerCase().trim();
      if (targetName.isNotEmpty) {
        for (final lead in allLeads) {
          final leadName = '${lead.clientFirstName} ${lead.clientLastName}'.toLowerCase().trim();
          if (leadName == targetName) {
            WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _addSelectedLead(lead.id); });
            break;
          }
        }
      }
      _leadAutoMatched = true;
    }

    final isEdit = widget.initialData != null;
    final invoiceId = isEdit ? '#INV-${widget.initialData!['raw_id']}' : 'NUEVA';
    final dateStr = DateFormat('dd MMM yyyy', 'es').format(_invoiceDate ?? DateTime.now());
    final businessProfile = businessData?.businessProfile;
    final String? businessLogo = businessProfile?['profile_image'];
    final String businessName = businessProfile?['name'] ?? 'Mi Negocio';
    final docLabel = _documentType == 'estimacion' ? 'Estimación' : 'Factura';

    return PopScope(
      canPop: !_isLoading,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_isLoading) return;
        // Mostrar confirmación antes de cerrar si hay cambios sin guardar
        if (_items.isNotEmpty && !_hasPersistedChanges && !isEdit) {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('¿Descartar cambios?'),
              content: const Text('Tienes cambios sin guardar. ¿Deseas abandonar la factura?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    Navigator.pop(context);
                  },
                  child: const Text('Descartar', style: TextStyle(color: CkColors.error500)),
                ),
              ],
            ),
          );
        } else {
          _closeSheetToInvoices();
        }
      },
      child: Scaffold(
        backgroundColor: theme.colorScheme.background,
        extendBodyBehindAppBar: true,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(kToolbarHeight + 60),
        child: Padding(
          padding: const EdgeInsets.only(top: 60),
          child: AppBar(
            backgroundColor: theme.colorScheme.background,
            elevation: 0,
            surfaceTintColor: Colors.transparent,
            leading: IconButton(
              icon: Icon(HugeIcons.strokeRoundedCancel01, color: theme.colorScheme.foreground),
              onPressed: _closeSheetToInvoices,
            ),
            title: Text(
              isEdit ? 'Editar $docLabel' : 'Nueva $docLabel',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: theme.colorScheme.foreground),
            ),
            actions: [
              IconButton(
                icon: Icon(HugeIcons.strokeRoundedEye, color: theme.colorScheme.mutedForeground),
                tooltip: 'Vista previa',
                onPressed: _previewInvoice,
              ),
              const SizedBox(width: 6),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildDocTypeSegment(theme),
                    const SizedBox(height: 14),
                    _buildInvoiceHeaderCard(theme, businessName, businessLogo, invoiceId, dateStr),
                    const SizedBox(height: 14),
                    _buildClientCard(allLeads, businessClients, theme, t),
                    const SizedBox(height: 14),
                    _buildItemsCard(theme, t),
                    const SizedBox(height: 14),
                    _buildTotalsCard(theme, t),
                  ],
                ),
              ),
            ),
            // Footer
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              decoration: BoxDecoration(
                color: theme.colorScheme.card,
                border: Border(top: BorderSide(color: theme.colorScheme.border)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_items.isNotEmpty) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${_items.length} concepto${_items.length == 1 ? '' : 's'}',
                          style: TextStyle(fontSize: 12, color: theme.colorScheme.mutedForeground),
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              'Total ',
                              style: TextStyle(fontSize: 12, color: theme.colorScheme.mutedForeground),
                            ),
                            Text(
                              NumberFormat.currency(locale: 'en_CA', symbol: '\$').format(_total),
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: theme.colorScheme.foreground,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    children: [
                      if (!isEdit)
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _isLoading ? null : _saveDraft,
                            icon: const Icon(HugeIcons.strokeRoundedBookmark01, size: 16),
                            label: const Text('Borrador'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                      if (!isEdit) const SizedBox(width: 10),
                      Expanded(
                        flex: isEdit ? 1 : 2,
                        child: AppButton.primary(
                          text: isEdit
                              ? (t['business_invoices_save_changes'] ?? 'Guardar Cambios')
                              : (t['business_invoice_create_button'] ?? 'Crear $docLabel'),
                          onPressed: _isLoading ? null : _saveInvoice,
                          isLoading: _isLoading,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  // ── UI helpers ────────────────────────────────────────────────────────────

  Widget _buildDocTypeSegment(ShadThemeData theme) {
    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: theme.colorScheme.secondary.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(13),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final entry in [
            ('factura', 'Factura', HugeIcons.strokeRoundedReceiptDollar),
            ('estimacion', 'Estimación', HugeIcons.strokeRoundedCalculator),
          ])
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _documentType = entry.$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  decoration: BoxDecoration(
                    color: _documentType == entry.$1 ? theme.colorScheme.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: _documentType == entry.$1
                        ? [BoxShadow(color: CkColors.black12, blurRadius: 4, offset: const Offset(0, 2))]
                        : [],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(entry.$3, size: 15,
                        color: _documentType == entry.$1 ? theme.colorScheme.primaryForeground : theme.colorScheme.mutedForeground),
                      const SizedBox(width: 6),
                      Text(entry.$2,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                          color: _documentType == entry.$1 ? theme.colorScheme.primaryForeground : theme.colorScheme.foreground)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInvoiceHeaderCard(ShadThemeData theme, String businessName, String? businessLogo, String invoiceId, String dateStr) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.border),
      ),
      child: Row(
        children: [
          Container(
            width: 46, height: 46,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
              image: (businessLogo?.isNotEmpty == true)
                  ? DecorationImage(image: CachedNetworkImageProvider(businessLogo!), fit: BoxFit.cover)
                  : null,
            ),
            child: (businessLogo?.isEmpty ?? true)
                ? Icon(HugeIcons.strokeRoundedStore01, color: theme.colorScheme.primary, size: 22)
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(businessName,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: theme.colorScheme.foreground)),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(invoiceId,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: theme.colorScheme.primary, letterSpacing: 0.5)),
                ),
              ],
            ),
          ),
          // Date picker
          GestureDetector(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _invoiceDate ?? DateTime.now(),
                firstDate: DateTime(2020),
                lastDate: DateTime(2030),
              );
              if (picked != null && mounted) setState(() => _invoiceDate = picked);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.secondary.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(HugeIcons.strokeRoundedCalendar01, size: 15, color: theme.colorScheme.mutedForeground),
                  const SizedBox(height: 3),
                  Text(
                    _invoiceDate != null
                        ? DateFormat('dd MMM', 'es').format(_invoiceDate!)
                        : dateStr.split(' ').take(2).join(' '),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: theme.colorScheme.mutedForeground),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildClientCard(List<Lead> allLeads, List<Map<String, dynamic>> businessClients, ShadThemeData theme, Map<String, dynamic> t) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                Icon(HugeIcons.strokeRoundedUser, size: 16, color: theme.colorScheme.mutedForeground),
                const SizedBox(width: 8),
                Text(t['business_invoice_sheet_client_label'] ?? 'Cliente',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: theme.colorScheme.foreground)),
                if (_selectedLeadIds.length > 1) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: theme.colorScheme.primary, borderRadius: BorderRadius.circular(99)),
                    child: Text('${_selectedLeadIds.length}',
                      style: const TextStyle(color: CkColors.neutral0, fontSize: 10, fontWeight: FontWeight.w700)),
                  ),
                ],
                const Spacer(),
                TextButton.icon(
                  onPressed: _showNewClientDialog,
                  icon: const Icon(HugeIcons.strokeRoundedUserAdd01, size: 14),
                  label: Text(t['business_invoice_new_client'] ?? 'Nuevo', style: const TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: theme.colorScheme.border),
          Padding(
            padding: const EdgeInsets.all(12),
            child: _selectedLeadIds.isEmpty
                ? GestureDetector(
                    onTap: () => _showClientPicker(allLeads, businessClients, theme),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.secondary.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: theme.colorScheme.border),
                      ),
                      child: Row(
                        children: [
                          Icon(HugeIcons.strokeRoundedUserSearch01, size: 16, color: theme.colorScheme.mutedForeground),
                          const SizedBox(width: 10),
                          Text(
                            t['business_invoice_sheet_client_hint'] ?? 'Seleccionar cliente...',
                            style: TextStyle(fontSize: 14, color: theme.colorScheme.mutedForeground),
                          ),
                          const Spacer(),
                          Icon(HugeIcons.strokeRoundedArrowRight01, size: 18, color: theme.colorScheme.mutedForeground),
                        ],
                      ),
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final leadId in _selectedLeadIds) ...[
                        _buildClientChip(leadId, allLeads, theme),
                        const SizedBox(height: 8),
                      ],
                      // Show "add another" if there are still unselected leads or direct clients
                      Builder(builder: (_) {
                        final selectedClientIds = allLeads
                            .where((l) => _selectedLeadIds.contains(l.id))
                            .map((l) => l.clientId).toSet();
                        final leadClientIds = allLeads.map((l) => l.clientId).toSet();
                        final hasMoreLeads = allLeads.any((l) => !_selectedLeadIds.contains(l.id));
                        final hasMoreDirect = businessClients.any((c) {
                          final cId = (c['client_id'] ?? c['id']) as int?;
                          return cId != null && !leadClientIds.contains(cId) && !selectedClientIds.contains(cId);
                        });
                        if (!hasMoreLeads && !hasMoreDirect) return const SizedBox.shrink();
                        return GestureDetector(
                          onTap: () => _showClientPicker(allLeads, businessClients, theme),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withValues(alpha: 0.05),
                              border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.3)),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(HugeIcons.strokeRoundedAdd01, size: 15, color: theme.colorScheme.primary),
                                const SizedBox(width: 6),
                                Text('Agregar otro cliente',
                                  style: TextStyle(fontSize: 13, color: theme.colorScheme.primary, fontWeight: FontWeight.w500)),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickAddRow(ShadThemeData theme) {
    final showDrop = _qaShowDropdown &&
        (_qaSuggestions.isNotEmpty || _qaNameCtrl.text.trim().isNotEmpty);

    // Type icon/label constants (mirror _InvoiceItemCard)
    const typeLabel = {'service': 'Servicios', 'material': 'Materiales', 'event': 'Eventos'};
    const typeIcon = {
      'service': HugeIcons.strokeRoundedSettings01,
      'material': HugeIcons.strokeRoundedPackage,
      'event': HugeIcons.strokeRoundedCalendar01,
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _qaNameCtrl,
                  focusNode: _qaNameFocus,
                  onChanged: _qaOnTextChanged,
                  decoration: InputDecoration(
                    hintText: 'Buscar o escribir concepto...',
                    hintStyle: TextStyle(fontSize: 13, color: theme.colorScheme.mutedForeground),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    filled: true,
                    fillColor: theme.colorScheme.background,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: theme.colorScheme.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: theme.colorScheme.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: theme.colorScheme.primary, width: 1.5),
                    ),
                  ),
                  style: const TextStyle(fontSize: 13),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _commitQuickAdd(),
                ),
              ),
              const SizedBox(width: 8),
              // Qty field
              SizedBox(
                width: 52,
                height: 38,
                child: TextField(
                  controller: _qaQtyCtrl,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    hintText: 'Qty',
                    hintStyle: TextStyle(fontSize: 11, color: theme.colorScheme.mutedForeground),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                    filled: true,
                    fillColor: theme.colorScheme.background,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: theme.colorScheme.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: theme.colorScheme.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: theme.colorScheme.primary, width: 1.5),
                    ),
                  ),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _commitQuickAdd(),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _commitQuickAdd,
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(HugeIcons.strokeRoundedAdd01, color: CkColors.neutral0, size: 22),
                ),
              ),
            ],
          ),
        ),
        if (showDrop)
          Container(
            margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.colorScheme.border),
              boxShadow: [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Grouped catalog results
                  if (_qaSuggestions.isNotEmpty) ...[
                    for (final entry in (() {
                      final byType = <String, List<Map<String, dynamic>>>{};
                      for (final s in _qaSuggestions) {
                        byType.putIfAbsent(s['type'] as String? ?? 'item', () => []).add(s);
                      }
                      return byType.entries;
                    })()) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        color: theme.colorScheme.secondary.withValues(alpha: 0.5),
                        child: Row(
                          children: [
                            Icon(typeIcon[entry.key] ?? HugeIcons.strokeRoundedTag01,
                              size: 11, color: theme.colorScheme.mutedForeground),
                            const SizedBox(width: 5),
                            Text(typeLabel[entry.key] ?? 'Ítems',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                                color: theme.colorScheme.mutedForeground, letterSpacing: 0.4)),
                          ],
                        ),
                      ),
                      for (final s in entry.value)
                        InkWell(
                          onTap: () => _qaApplyCatalogItem(s),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                            child: Row(
                              children: [
                                if ((s['imageUrl'] as String? ?? '').isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 10),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: Image.network(s['imageUrl'] as String,
                                        width: 28, height: 28, fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => const SizedBox(width: 28, height: 28)),
                                    ),
                                  ),
                                Expanded(
                                  child: Text(s['name'] as String? ?? '',
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500,
                                      color: theme.colorScheme.foreground)),
                                ),
                                Text(
                                  NumberFormat.currency(symbol: '\$').format(s['price'] ?? 0),
                                  style: TextStyle(fontSize: 12, color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                    Divider(height: 1, thickness: 1, color: theme.colorScheme.border),
                  ],
                  // Always show "create new" at the bottom
                  InkWell(
                    onTap: () => _qaShowCreateDialog(_qaNameCtrl.text.trim()),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      child: Row(
                        children: [
                          Icon(HugeIcons.strokeRoundedAddCircle, size: 16,
                            color: theme.colorScheme.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _qaNameCtrl.text.trim().isEmpty
                                  ? 'Crear concepto nuevo...'
                                  : 'Crear "${_qaNameCtrl.text.trim()}" como nuevo...',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500,
                                color: theme.colorScheme.primary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildItemsCard(ShadThemeData theme, Map<String, dynamic> t) {
    final startIdx = _itemsPage * _kItemsPerPage;
    final endIdx = (startIdx + _kItemsPerPage).clamp(0, _items.length);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                Icon(HugeIcons.strokeRoundedTask01, size: 16, color: theme.colorScheme.mutedForeground),
                const SizedBox(width: 8),
                Text(t['business_invoice_sheet_concepts_title'] ?? 'Conceptos',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: theme.colorScheme.foreground)),
                if (_items.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: theme.colorScheme.secondary, borderRadius: BorderRadius.circular(99)),
                    child: Text('${_items.length}',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: theme.colorScheme.mutedForeground)),
                  ),
                ],
                const Spacer(),
                if (_isOcrLoading)
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
                TextButton.icon(
                  onPressed: _isOcrLoading ? null : _scanInvoice,
                  icon: const Icon(HugeIcons.strokeRoundedTask01, size: 14),
                  label: const Text('Leer', style: TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: theme.colorScheme.border),
          _buildQuickAddRow(theme),
          Divider(height: 1, thickness: 1, color: theme.colorScheme.border),
          if (_items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  t['business_invoice_sheet_no_items'] ?? 'Sin conceptos — escribe arriba para agregar',
                  style: TextStyle(fontSize: 12, color: theme.colorScheme.mutedForeground),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ..._items.sublist(startIdx, endIdx).asMap().entries.map((e) {
                    final card = _InvoiceItemCard(
                      key: ObjectKey(e.value),
                      item: e.value,
                      catalog: _catalogItems,
                      t: t,
                      index: startIdx + e.key + 1,
                      onRemove: () => _removeItem(startIdx + e.key),
                      onChanged: () => setState(() {}),
                    );
                    if (_recentlyAdded.contains(e.value)) {
                      return TweenAnimationBuilder<double>(
                        key: ObjectKey(e.value),
                        tween: Tween(begin: 0.0, end: 1.0),
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, child) => Transform.translate(
                          offset: Offset(0, -16 * (1 - v)),
                          child: Opacity(opacity: v, child: child),
                        ),
                        child: card,
                      );
                    }
                    return card;
                  }),
                  if (_items.length > _kItemsPerPage)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          icon: const Icon(HugeIcons.strokeRoundedArrowLeft01),
                          onPressed: _itemsPage > 0 ? () => setState(() => _itemsPage--) : null,
                          visualDensity: VisualDensity.compact, iconSize: 20,
                        ),
                        Text('${_itemsPage + 1} / ${((_items.length - 1) ~/ _kItemsPerPage) + 1}',
                          style: TextStyle(fontSize: 12, color: theme.colorScheme.mutedForeground)),
                        IconButton(
                          icon: const Icon(HugeIcons.strokeRoundedArrowRight01),
                          onPressed: _itemsPage < (_items.length - 1) ~/ _kItemsPerPage ? () => setState(() => _itemsPage++) : null,
                          visualDensity: VisualDensity.compact, iconSize: 20,
                        ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTotalsCard(ShadThemeData theme, Map<String, dynamic> t) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                Icon(HugeIcons.strokeRoundedCalculator, size: 16, color: theme.colorScheme.mutedForeground),
                const SizedBox(width: 8),
                Text('Resumen',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: theme.colorScheme.foreground)),
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: theme.colorScheme.border),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              children: [
                _buildTotalRow(t['business_invoice_subtotal'] ?? 'Subtotal', _subTotal),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Text('ITBIS (18%)', 
                          style: TextStyle(fontSize: 13, color: theme.colorScheme.mutedForeground)),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 20,
                          child: Transform.scale(
                            scale: 0.7,
                            child: Switch(
                              value: _applyTax,
                              onChanged: (v) => setState(() => _applyTax = v),
                              activeColor: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(NumberFormat.currency(symbol: '\$').format(_taxAmount),
                      style: TextStyle(
                        fontSize: 14, 
                        fontWeight: FontWeight.w600, 
                        color: _applyTax ? theme.colorScheme.foreground : theme.colorScheme.mutedForeground.withValues(alpha: 0.5)
                      )),
                  ],
                ),
                const SizedBox(height: 12),
                
                // Fiscal (NCF) Toggle
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(HugeIcons.strokeRoundedSettings01, size: 14, color: theme.colorScheme.primary),
                        const SizedBox(width: 8),
                        Text('Comprobante Fiscal', 
                          style: TextStyle(fontSize: 13, color: theme.colorScheme.mutedForeground)),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 20,
                          child: Transform.scale(
                            scale: 0.65,
                            child: Switch(
                              value: _isFiscal,
                              onChanged: (val) => setState(() => _isFiscal = val),
                              activeColor: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_isFiscal)
                      DropdownButton<NCFType>(
                        value: _ncfType,
                        underline: const SizedBox(),
                        icon: const Icon(HugeIcons.strokeRoundedArrowDown01, size: 16),
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.colorScheme.primary),
                        onChanged: (val) => setState(() => _ncfType = val!),
                        items: [
                          const DropdownMenuItem(value: NCFType.creditoFiscal, child: Text('B01 (Crédito)')),
                          const DropdownMenuItem(value: NCFType.consumo, child: Text('B02 (Consumo)')),
                        ],
                      ),
                  ],
                ),
                if (_isFiscal) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _rncController,
                    decoration: InputDecoration(
                      hintText: 'RNC o Cédula del Cliente',
                      prefixIcon: const Icon(HugeIcons.strokeRoundedIdentityCard, size: 16),
                      filled: true,
                      fillColor: theme.colorScheme.secondary.withValues(alpha: 0.3),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    style: const TextStyle(fontSize: 13),
                  ),
                ],
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.07),
              border: Border(top: BorderSide(color: theme.colorScheme.primary.withValues(alpha: 0.15))),
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(t['business_invoice_sheet_total_pay'] ?? 'Total a Pagar',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: theme.colorScheme.foreground)),
                Text(NumberFormat.currency(symbol: '\$').format(_total),
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: theme.colorScheme.primary)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _clientInfoRow(IconData icon, String text, ShadThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          Icon(icon, size: 13, color: theme.colorScheme.mutedForeground),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, color: theme.colorScheme.mutedForeground),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  /// Compact client chip with avatar + name + contact details + remove button.
  Widget _buildClientChip(int leadId, List<Lead> allLeads, ShadThemeData theme) {
    final lead = allLeads.cast<Lead?>().firstWhere(
      (l) => l?.id == leadId,
      orElse: () => null,
    );
    final details = _clientDetailsMap[leadId];
    final name = lead != null
        ? '${lead.clientFirstName} ${lead.clientLastName}'.trim()
        : 'Cliente';
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'C';
    final phone = lead?.clientPhone ?? details?['phone'] as String?;
    final email = details?['email'] as String?;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.15),
            backgroundImage: (lead?.clientImageUrl?.isNotEmpty == true)
                ? CachedNetworkImageProvider(lead!.clientImageUrl!)
                : null,
            child: (lead?.clientImageUrl?.isEmpty ?? true)
                ? Text(initial,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: theme.colorScheme.primary))
                : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: theme.colorScheme.foreground)),
                if (phone != null) _clientInfoRow(HugeIcons.strokeRoundedCall, phone, theme),
                if (email?.isNotEmpty == true) _clientInfoRow(HugeIcons.strokeRoundedMail01, email!, theme),
              ],
            ),
          ),
          GestureDetector(
            onTap: () => _removeSelectedLead(leadId),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: theme.colorScheme.destructive.withValues(alpha: 0.1),
              ),
              child: Icon(HugeIcons.strokeRoundedCancel01, size: 13, color: theme.colorScheme.destructive),
            ),
          ),
        ],
      ),
    );
  }

  /// Unified client picker — shows leads AND direct business clients with search.
  void _showClientPicker(
    List<Lead> allLeads,
    List<Map<String, dynamic>> businessClients,
    ShadThemeData theme,
  ) {
    final leadClientIds = allLeads.map((l) => l.clientId).toSet();
    final availableLeads = allLeads.where((l) => !_selectedLeadIds.contains(l.id)).toList();
    final directClients = businessClients.where((c) {
      final cId = (c['client_id'] ?? c['id']) as int?;
      return cId != null && !leadClientIds.contains(cId);
    }).toList();

    if (availableLeads.isEmpty && directClients.isEmpty) return;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ClientPickerSheet(
        availableLeads: availableLeads,
        directClients: directClients,
        theme: theme,
        onLeadSelected: (leadId) => _addSelectedLead(leadId),
        onClientSelected: (client) => _addDirectClient(client),
      ),
    );
  }

  /// Creates a request+lead for a direct client (no existing lead) then selects them.
  Future<void> _addDirectClient(Map<String, dynamic> client) async {
    final businessData = ref.read(businessProvider).value;
    final rawBizId = businessData?.businessProfile?['id'];
    if (rawBizId == null) return;
    final intBizId = rawBizId is int ? rawBizId : int.tryParse('$rawBizId') ?? 0;
    final clientId = (client['client_id'] ?? client['id']) as int?;
    if (clientId == null) return;

    try {
      final db = Supabase.instance.client;
      final reqRow = await db.from('requests').insert({
        'client_id': clientId,
        'is_direct': true,
        'obo_business_id': intBizId,
        'description': 'Cliente agregado desde factura',
        'status': 'pending',
      }).select().single();
      final requestId = reqRow['id'] as int;

      final leadRow = await db.from('leads').insert({
        'business_id': intBizId,
        'request_id': requestId,
        'status': 'pending',
      }).select().single();
      final leadId = leadRow['id'] as int;

      final newLead = Lead(
        id: leadId,
        requestId: requestId,
        createdAt: DateTime.now(),
        seen: false,
        clientContacted: false,
        bookingMade: false,
        paymentMade: false,
        proposalSent: false,
        proposalAccepted: false,
        status: 'pending',
        clientId: clientId,
        serviceId: 0,
        clientFirstName: client['first_name']?.toString() ?? '',
        clientLastName: client['last_name']?.toString() ?? '',
        requestDescription: 'Cliente desde factura',
        requestIsDirect: true,
        clientPhone: client['phone']?.toString(),
        clientImageUrl: (client['profile_url'] ?? client['avatar_url'])?.toString(),
      );

      if (mounted) {
        setState(() => _extraLeads.add(newLead));
        _addSelectedLead(leadId, clientId: clientId);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error seleccionando cliente: $e')),
        );
      }
    }
  }

  Widget _buildTotalRow(String label, dynamic value) {
    final displayValue = value is String
        ? value
        : NumberFormat.currency(symbol: '\$').format(value);
    final theme = ShadTheme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 13, color: theme.colorScheme.mutedForeground)),
        Text(displayValue, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: theme.colorScheme.foreground)),
      ],
    );
  }

  Future<void> _showNewClientDialog() async {
    final firstNameCtrl = TextEditingController();
    final lastNameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    bool creating = false;

    await showShadDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => ShadDialog(
          title: const Row(
            children: [
              Icon(HugeIcons.strokeRoundedUserAdd01, size: 18),
              SizedBox(width: 8),
              Text('Nuevo Cliente'),
            ],
          ),
          description: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ShadInput(
                  controller: firstNameCtrl,
                  placeholder: const Text('Nombre *'),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 10),
                ShadInput(
                  controller: lastNameCtrl,
                  placeholder: const Text('Apellido *'),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 10),
                ShadInput(
                  controller: phoneCtrl,
                  placeholder: const Text('Teléfono'),
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 10),
                ShadInput(
                  controller: emailCtrl,
                  placeholder: const Text('Correo electrónico'),
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 10),
                ShadInput(
                  controller: addressCtrl,
                  placeholder: const Text('Dirección'),
                  textCapitalization: TextCapitalization.sentences,
                ),
              ],
            ),
          ),
          actions: [
            ShadButton.outline(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            ShadButton(
              onPressed: creating
                  ? null
                  : () async {
                      final first = firstNameCtrl.text.trim();
                      final last = lastNameCtrl.text.trim();
                      if (first.isEmpty || last.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Nombre y apellido son requeridos'),
                          ),
                        );
                        return;
                      }
                      setD(() => creating = true);
                      try {
                        final db = Supabase.instance.client;
                        final businessId =
                            ref
                                    .read(businessProvider)
                                    .value
                                    ?.businessProfile?['id']
                                as int?;
                        if (businessId == null) throw Exception('No business');

                        // 1. Create client record
                        final clientRes = await db
                            .from('client')
                            .insert({
                              'first_name': first,
                              'last_name': last,
                              if (phoneCtrl.text.trim().isNotEmpty)
                                'phone': phoneCtrl.text.trim(),
                              if (emailCtrl.text.trim().isNotEmpty)
                                'email': emailCtrl.text.trim(),
                              if (addressCtrl.text.trim().isNotEmpty)
                                'address': addressCtrl.text.trim(),
                            })
                            .select()
                            .single();
                        final clientId = clientRes['id'] as int;

                        // 2. Create a direct request
                        final reqRes = await db
                            .from('requests')
                            .insert({
                              'client_id': clientId,
                              'is_direct': true,
                              'obo_business_id': businessId,
                              'description': 'Cliente creado desde factura',
                              'status': 'pending',
                            })
                            .select()
                            .single();
                        final requestId = reqRes['id'] as int;

                        // 3. Create lead
                        final leadRes = await db
                            .from('leads')
                            .insert({
                              'business_id': businessId,
                              'request_id': requestId,
                              'status': 'pending',
                            })
                            .select()
                            .single();
                        final leadId = leadRes['id'] as int;

                        // 4. Build a Lead object and add to extra list
                        final newLead = Lead(
                          id: leadId,
                          requestId: requestId,
                          createdAt: DateTime.now(),
                          seen: false,
                          clientContacted: false,
                          bookingMade: false,
                          paymentMade: false,
                          proposalSent: false,
                          proposalAccepted: false,
                          status: 'pending',
                          clientId: clientId,
                          serviceId: 0,
                          clientFirstName: first,
                          clientLastName: last,
                          requestDescription: '',
                          requestIsDirect: true,
                          clientPhone: phoneCtrl.text.trim().isNotEmpty
                              ? phoneCtrl.text.trim()
                              : null,
                        );

                        if (mounted) {
                          _extraLeads.add(newLead);
                          _addSelectedLead(leadId, clientId: clientId);
                          // cache the just-entered details immediately
                          setState(() => _clientDetailsMap[leadId] = {
                            if (phoneCtrl.text.trim().isNotEmpty) 'phone': phoneCtrl.text.trim(),
                            if (emailCtrl.text.trim().isNotEmpty) 'email': emailCtrl.text.trim(),
                            if (addressCtrl.text.trim().isNotEmpty) 'address': addressCtrl.text.trim(),
                          });
                        }
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setD(() => creating = false);
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text('Error al crear cliente: $e'),
                            ),
                          );
                        }
                      }
                    },
              child: creating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Crear'),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Inline item card with live autocomplete ────────────────────────────────

class _InvoiceItemCard extends StatefulWidget {
  final BusinessInvoiceItem item;
  final List<Map<String, dynamic>> catalog;
  final Map<String, dynamic> t;
  final int index;
  final VoidCallback onRemove;
  final VoidCallback onChanged;

  const _InvoiceItemCard({
    super.key,
    required this.item,
    required this.catalog,
    required this.t,
    required this.index,
    required this.onRemove,
    required this.onChanged,
  });

  @override
  State<_InvoiceItemCard> createState() => _InvoiceItemCardState();
}

class _InvoiceItemCardState extends State<_InvoiceItemCard> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _descCtrl;
  final FocusNode _titleFocus = FocusNode();
  List<Map<String, dynamic>> _suggestions = [];
  bool _showSuggestions = false;

  static const _kTypeLabel = {
    'service': 'Servicios',
    'material': 'Materiales',
    'event': 'Eventos',
  };
  static const _kTypeIcon = {
    'service': HugeIcons.strokeRoundedSettings01,
    'material': HugeIcons.strokeRoundedPackage,
    'event': HugeIcons.strokeRoundedCalendar01,
  };

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.item.title);
    _priceCtrl = TextEditingController(text: widget.item.price.toStringAsFixed(2));
    _qtyCtrl = TextEditingController(text: widget.item.qty.toString());
    _descCtrl = TextEditingController(text: widget.item.description);
    _titleFocus.addListener(() {
      if (!_titleFocus.hasFocus && mounted) {
        Future.delayed(const Duration(milliseconds: 150),
            () { if (mounted) setState(() => _showSuggestions = false); });
      }
    });
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _priceCtrl.dispose();
    _qtyCtrl.dispose();
    _descCtrl.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  void _onTitleChanged(String q) {
    widget.item.title = q;
    widget.onChanged();
    final ql = q.trim().toLowerCase();
    if (ql.isEmpty) {
      setState(() { _showSuggestions = false; _suggestions = []; });
      return;
    }
    final results = widget.catalog.where((c) {
      final name = (c['name'] as String? ?? '').toLowerCase();
      final desc = (c['description'] as String? ?? '').toLowerCase();
      return name.contains(ql) || desc.contains(ql);
    }).take(8).toList();
    // Always show dropdown while typing (even if no catalog matches — "Agregar manualmente" is always shown)
    setState(() {
      _suggestions = results;
      _showSuggestions = true;
    });
  }

  void _showManualAddDialog() {
    final query = _titleCtrl.text.trim();
    String selectedType = 'item';
    final priceCtrl = TextEditingController();
    final nameCtrl = TextEditingController(text: query);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setS) {
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: Container(
                decoration: BoxDecoration(
                  color: ShadTheme.of(ctx).colorScheme.background,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: ShadTheme.of(ctx).colorScheme.border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Agregar concepto',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: ShadTheme.of(ctx).colorScheme.foreground,
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Type selector
                      Row(
                        children: [
                          for (final entry in [
                            ('item', 'Ítem', HugeIcons.strokeRoundedTag01),
                            ('service', 'Servicio', HugeIcons.strokeRoundedSettings01),
                            ('material', 'Material', HugeIcons.strokeRoundedPackage),
                          ])
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                    right: entry.$1 == 'material' ? 0 : 8),
                                child: GestureDetector(
                                  onTap: () => setS(() => selectedType = entry.$1),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 150),
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    decoration: BoxDecoration(
                                      color: selectedType == entry.$1
                                          ? ShadTheme.of(ctx).colorScheme.primary
                                          : ShadTheme.of(ctx).colorScheme.card,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: selectedType == entry.$1
                                            ? ShadTheme.of(ctx).colorScheme.primary
                                            : ShadTheme.of(ctx).colorScheme.border,
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        Icon(
                                          entry.$3,
                                          size: 18,
                                          color: selectedType == entry.$1
                                              ? CkColors.neutral0
                                              : ShadTheme.of(ctx)
                                                  .colorScheme
                                                  .mutedForeground,
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          entry.$2,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: selectedType == entry.$1
                                                ? CkColors.neutral0
                                                : ShadTheme.of(ctx)
                                                    .colorScheme
                                                    .foreground,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: nameCtrl,
                        decoration: InputDecoration(
                          labelText: 'Nombre',
                          border: const OutlineInputBorder(),
                          isDense: true,
                          fillColor: ShadTheme.of(ctx).colorScheme.card,
                          filled: true,
                        ),
                        textCapitalization: TextCapitalization.sentences,
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: priceCtrl,
                        decoration: InputDecoration(
                          labelText: 'Precio (\$)',
                          border: const OutlineInputBorder(),
                          isDense: true,
                          fillColor: ShadTheme.of(ctx).colorScheme.card,
                          filled: true,
                        ),
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () {
                            final name = nameCtrl.text.trim();
                            if (name.isEmpty) return;
                            final price = double.tryParse(
                                  priceCtrl.text.trim().replaceAll(',', '.'),
                                ) ??
                                0.0;
                            _applySuggestion({
                              'name': name,
                              'price': price,
                              'type': selectedType,
                              'description': '',
                              'imageUrl': '',
                              'resourceId': null,
                            });
                            Navigator.pop(ctx);
                          },
                          child: const Text('Agregar'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    // priceCtrl / nameCtrl are local variables — no manual dispose needed,
    // GC handles them. Calling dispose() in whenComplete() crashed because the
    // sheet's closing animation still references the controllers for one more frame.
  }

  void _applySuggestion(Map<String, dynamic> s) {
    widget.item.title       = s['name'] as String? ?? '';
    widget.item.price       = ((s['price'] as num?) ?? 0).toDouble();
    widget.item.itemType    = s['type'] as String? ?? 'manual';
    widget.item.resourceId  = s['resourceId'] as int?;
    widget.item.description = s['description'] as String? ?? '';
    widget.item.imageUrl    = s['imageUrl'] as String? ?? '';
    _titleCtrl.text = widget.item.title;
    _priceCtrl.text = widget.item.price.toStringAsFixed(2);
    _descCtrl.text  = widget.item.description;
    setState(() => _showSuggestions = false);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final cs = theme.colorScheme;
    final item = widget.item;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(12),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: cs.background,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cs.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: index badge + title input + remove
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 24, height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Text('${widget.index}',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.primary)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShadInput(
                        controller: _titleCtrl,
                        focusNode: _titleFocus,
                        placeholder: Text(widget.t['business_invoice_item_name_hint'] ?? 'Nombre del ítem'),
                        onChanged: _onTitleChanged,
                      ),
                      if (_showSuggestions) ...[
                        const SizedBox(height: 4),
                        _buildDropdown(theme),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: widget.onRemove,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: cs.destructive.withValues(alpha: 0.08),
                    ),
                    child: Icon(HugeIcons.strokeRoundedCancel01, size: 14, color: cs.destructive),
                  ),
                ),
              ],
            ),
            // Detail / description row (all item types)
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (item.imageUrl.isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.network(item.imageUrl, width: 32, height: 32, fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        width: 32, height: 32,
                        decoration: BoxDecoration(color: cs.secondary, borderRadius: BorderRadius.circular(6)),
                        child: Icon(HugeIcons.strokeRoundedPackage, size: 14, color: cs.mutedForeground),
                      )),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: ShadInput(
                    controller: _descCtrl,
                    placeholder: Text(
                      'Detalle (opcional)',
                      style: TextStyle(fontSize: 12, color: cs.mutedForeground),
                    ),
                    style: const TextStyle(fontSize: 12),
                    onChanged: (val) {
                      item.description = val;
                      widget.onChanged();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Row 2: Qty / Price / Total
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Cant.', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: cs.mutedForeground)),
                      const SizedBox(height: 4),
                      ShadInput(
                        controller: _qtyCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (val) {
                          setState(() => item.qty = int.tryParse(val) ?? 1);
                          widget.onChanged();
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Precio', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: cs.mutedForeground)),
                      const SizedBox(height: 4),
                      ShadInput(
                        controller: _priceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        leading: Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Text('\$', style: TextStyle(color: cs.mutedForeground, fontWeight: FontWeight.w600)),
                        ),
                        onChanged: (val) {
                          setState(() {
                            item.price = double.tryParse(val.trim().replaceAll(',', '.').replaceAll(' ', '')) ?? 0.0;
                          });
                          widget.onChanged();
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Total', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: cs.mutedForeground)),
                      const SizedBox(height: 4),
                      Container(
                        height: 40,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: cs.primary.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: cs.primary.withValues(alpha: 0.15)),
                        ),
                        child: Text(
                          NumberFormat.currency(symbol: '\$').format(item.total),
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cs.primary),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDropdown(ShadThemeData theme) {
    // Group by type
    final byType = <String, List<Map<String, dynamic>>>{};
    for (final s in _suggestions) {
      byType.putIfAbsent(s['type'] as String? ?? 'item', () => []).add(s);
    }

    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(14),
      shadowColor: CkColors.black26,
      color: theme.colorScheme.card,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in byType.entries) ...[
              // Category header
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                color: theme.colorScheme.secondary.withValues(alpha: 0.6),
                child: Row(
                  children: [
                    Icon(
                      _kTypeIcon[entry.key] ?? HugeIcons.strokeRoundedTag01,
                      size: 12,
                      color: theme.colorScheme.mutedForeground,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _kTypeLabel[entry.key] ?? 'Ítems',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.mutedForeground,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
              ),
              // Rows
              for (final s in entry.value)
                InkWell(
                  onTap: () => _applySuggestion(s),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        if ((s['imageUrl'] as String? ?? '').isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: Image.network(
                                s['imageUrl'] as String,
                                width: 32, height: 32,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const SizedBox(width: 32, height: 32),
                              ),
                            ),
                          ),
                        Expanded(
                          child: Text(
                            s['name'] as String? ?? '',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: theme.colorScheme.foreground,
                            ),
                          ),
                        ),
                        Text(
                          NumberFormat.currency(symbol: '\$').format(s['price'] ?? 0),
                          style: TextStyle(
                            fontSize: 13,
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            // Always show manual add at the bottom
            InkWell(
              onTap: _showManualAddDialog,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(
                  children: [
                    Icon(HugeIcons.strokeRoundedAddCircle, size: 16, color: theme.colorScheme.primary),
                    const SizedBox(width: 8),
                    Text(
                      'Agregar "${_titleCtrl.text}" manualmente',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
            ),           // Column
          ),             // SingleChildScrollView
        ),               // ConstrainedBox
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────────────────────

class _ItemSearchSheet extends ConsumerStatefulWidget {
  final Function(BusinessInvoiceItem) onSelected;

  const _ItemSearchSheet({required this.onSelected});

  @override
  ConsumerState<_ItemSearchSheet> createState() => __ItemSearchSheetState();
}

class __ItemSearchSheetState extends ConsumerState<_ItemSearchSheet> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  int _selectedTab = 0; // 0: Services, 1: Materials, 2: Events

  bool _loadingCatalog = false;
  List<Map<String, dynamic>> _materials = const [];

  @override
  void initState() {
    super.initState();
    _loadMaterialsCatalog();
  }

  int? _businessId() {
    final id = ref.read(businessProvider).value?.businessProfile?['id'];
    if (id is int) return id;
    if (id is num) return id.toInt();
    return int.tryParse('$id');
  }

  Future<void> _loadMaterialsCatalog() async {
    final businessId = _businessId();
    if (businessId == null) return;

    setState(() => _loadingCatalog = true);
    try {
      final repo = ref.read(businessRepositoryProvider);
      final resources = await repo.getResources(businessId);

      final fromResources = resources.where((r) {
        final type = (r['resource_type'] ?? '').toString().toLowerCase();
        return type == 'material' || type.contains('material');
      }).map((r) {
        return <String, dynamic>{
          'resource_id': r['id'],
          'name': r['name'] ?? 'Material',
          'description': r['description'] ?? '',
          'image': r['profile_image'] ?? r['image_url'] ?? '',
          'price_cents': r['unit_price_cents'] ?? r['price_cents'] ?? 0,
          'unit': r['unit'] ?? '',
          'stock_quantity': r['stock_quantity'] ?? 0,
          'source': 'resources',
        };
      }).toList();

      List<Map<String, dynamic>> fromMaterials = const [];
      try {
        final raw = await Supabase.instance.client
            .from('materials')
            .select('*')
            .eq('business_id', businessId)
            .order('name');
        fromMaterials = List<Map<String, dynamic>>.from(raw as List).map((m) {
          return <String, dynamic>{
            'id': m['id'],
            'resource_id': m['resource_id'],
            'name': m['name'] ?? 'Material',
            'description': m['description'] ?? '',
            'image': m['profile_image'] ?? m['image_url'] ?? '',
            'price_cents': m['price_cents'] ?? m['unit_price_cents'] ?? 0,
            'unit': m['unit'] ?? '',
            'stock_quantity': m['stock_quantity'] ?? 0,
            'source': 'materials',
          };
        }).toList();
      } catch (_) {
        // Optional mirror table. If it does not exist, we still support resources.
      }

      final merged = <String, Map<String, dynamic>>{};
      for (final m in [...fromResources, ...fromMaterials]) {
        final key =
            'r:${m['resource_id'] ?? ''}|n:${(m['name'] ?? '').toString().toLowerCase()}';
        merged[key] = m;
      }

      if (!mounted) return;
      setState(() => _materials = merged.values.toList());
    } finally {
      if (mounted) setState(() => _loadingCatalog = false);
    }
  }

  int _toCents(double value) => (value * 100).round();

  double _materialPrice(Map<String, dynamic> item) {
    final cents = item['price_cents'];
    if (cents is int) return cents / 100.0;
    if (cents is num) return cents.toDouble() / 100.0;

    final raw = item['unit_price'] ?? item['price'];
    if (raw is num) return raw.toDouble();
    return double.tryParse('${raw ?? 0}') ?? 0.0;
  }

  Future<void> _syncMaterialMirror({
    required int businessId,
    required int resourceId,
    required String name,
    required String description,
    required String image,
    required int priceCents,
    required String unit,
    required int stockQuantity,
  }) async {
    final db = Supabase.instance.client;
    final fullPayload = <String, dynamic>{
      'business_id': businessId,
      'resource_id': resourceId,
      'name': name,
      'description': description,
      'image_url': image,
      'profile_image': image,
      'price_cents': priceCents,
      'unit_price_cents': priceCents,
      'unit': unit,
      'stock_quantity': stockQuantity,
      'active': true,
    };

    try {
      await db.from('materials').upsert(fullPayload, onConflict: 'resource_id');
      return;
    } catch (_) {}

    try {
      await db.from('materials').update({
        'name': name,
        'description': description,
        'price_cents': priceCents,
      }).eq('resource_id', resourceId);
      return;
    } catch (_) {}

    try {
      await db.from('materials').insert({
        'business_id': businessId,
        'resource_id': resourceId,
        'name': name,
      });
    } catch (_) {
      // Optional mirror table: ignore to keep invoice flow functional.
    }
  }

  Future<void> _showCreateOrEditMaterialDialog({
    Map<String, dynamic>? initial,
    bool createAndSelect = false,
  }) async {
    final businessId = _businessId();
    if (businessId == null) return;

    String name = (initial?['name'] ?? '').toString();
    String description = (initial?['description'] ?? '').toString();
    String image = (initial?['image'] ?? '').toString();
    String unit = (initial?['unit'] ?? '').toString();
    String priceText = _materialPrice(initial ?? const {}).toStringAsFixed(2);
    String stockText = '${initial?['stock_quantity'] ?? 0}';
    var saving = false;
    var uploadingPhoto = false;

    Future<String?> pickAndUploadMaterialPhoto({required bool fromCamera}) async {
      try {
        final picker = ImagePicker();
        final xfile = await picker.pickImage(
          source: fromCamera ? ImageSource.camera : ImageSource.gallery,
          imageQuality: 88,
          maxWidth: 1800,
        );
        if (xfile == null) return null;

        final bytes = await xfile.readAsBytes();
        final fileName = xfile.name;
        final ext = fileName.contains('.')
            ? fileName.split('.').last.toLowerCase()
            : 'jpg';
        final path =
            'materials/$businessId/material_${DateTime.now().millisecondsSinceEpoch}.$ext';

        await Supabase.instance.client.storage.from('business').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(upsert: true),
        );

        return Supabase.instance.client.storage.from('business').getPublicUrl(path);
      } catch (e) {
        if (!mounted) return null;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo subir la foto: $e')),
        );
        return null;
      }
    }

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setD) {
            return AlertDialog(
              title: Text(initial == null ? 'Crear material' : 'Editar material'),
              content: SingleChildScrollView(
                child: SizedBox(
                  width: 420,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        initialValue: name,
                        onChanged: (v) => name = v,
                        decoration: const InputDecoration(
                          labelText: 'Nombre *',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        initialValue: description,
                        onChanged: (v) => description = v,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Descripcion',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (image.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.network(
                                image,
                                width: 88,
                                height: 88,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) => Container(
                                  width: 88,
                                  height: 88,
                                  color: CkColors.neutral200,
                                  child: const Icon(HugeIcons.strokeRoundedImageNotFound01),
                                ),
                              ),
                            ),
                          ),
                        ),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: uploadingPhoto
                                  ? null
                                  : () async {
                                      setD(() => uploadingPhoto = true);
                                      final url = await pickAndUploadMaterialPhoto(
                                        fromCamera: true,
                                      );
                                      if (url != null && ctx.mounted) {
                                        setD(() => image = url);
                                      }
                                      if (ctx.mounted) {
                                        setD(() => uploadingPhoto = false);
                                      }
                                    },
                              icon: const Icon(HugeIcons.strokeRoundedCamera01, size: 16),
                              label: Text(uploadingPhoto ? 'Subiendo...' : 'Tomar foto'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: uploadingPhoto
                                  ? null
                                  : () async {
                                      setD(() => uploadingPhoto = true);
                                      final url = await pickAndUploadMaterialPhoto(
                                        fromCamera: false,
                                      );
                                      if (url != null && ctx.mounted) {
                                        setD(() => image = url);
                                      }
                                      if (ctx.mounted) {
                                        setD(() => uploadingPhoto = false);
                                      }
                                    },
                              icon: const Icon(HugeIcons.strokeRoundedImageAdd01, size: 16),
                              label: const Text('Galeria'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        initialValue: image,
                        onChanged: (v) => image = v,
                        decoration: const InputDecoration(
                          labelText: 'Imagen (URL)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              initialValue: priceText,
                              onChanged: (v) => priceText = v,
                              keyboardType: const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Precio',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              initialValue: unit,
                              onChanged: (v) => unit = v,
                              decoration: const InputDecoration(
                                labelText: 'Unidad',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        initialValue: stockText,
                        onChanged: (v) => stockText = v,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Stock inicial',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                        final normalizedName = name.trim();
                        if (normalizedName.isEmpty) return;

                        final normalizedDescription = description.trim();
                        final normalizedImage = image.trim();
                        final normalizedUnit = unit.trim();
                        final price =
                          double.tryParse(priceText.trim().replaceAll(',', '.')) ??
                            0.0;
                        final stock = int.tryParse(stockText.trim()) ?? 0;
                          final priceCents = _toCents(price);

                          setD(() => saving = true);

                          try {
                            final repo = ref.read(businessRepositoryProvider);
                            final resourcePayload = <String, dynamic>{
                              'business_id': businessId,
                              'name': normalizedName,
                              'description': normalizedDescription,
                              'resource_type': 'Material',
                              'active': true,
                              'track_stock': true,
                              'stock_quantity': stock,
                              if (normalizedUnit.isNotEmpty)
                                'unit': normalizedUnit,
                              'unit_price_cents': priceCents,
                              if (normalizedImage.isNotEmpty)
                                'profile_image': normalizedImage,
                            };

                            final existingResourceId = initial?['resource_id'];
                            final int? resourceId = (existingResourceId is num)
                                ? existingResourceId.toInt()
                                : int.tryParse('$existingResourceId');

                            Map<String, dynamic>? resourceResult;
                            if (resourceId != null) {
                              resourceResult = await repo.updateResource(
                                resourceId,
                                resourcePayload,
                              );
                            } else {
                              resourceResult = await repo.createResource(resourcePayload);
                            }

                            final rawRid = resourceResult?['id'] ?? resourceId;
                            final createdResourceId = rawRid is num
                                ? rawRid.toInt()
                                : int.tryParse('$rawRid');

                            if (createdResourceId == null) {
                              throw Exception('No se pudo guardar el material en resources');
                            }

                            await _syncMaterialMirror(
                              businessId: businessId,
                              resourceId: createdResourceId,
                              name: normalizedName,
                              description: normalizedDescription,
                              image: normalizedImage,
                              priceCents: priceCents,
                              unit: normalizedUnit,
                              stockQuantity: stock,
                            );

                            if (!ctx.mounted) return;
                            Navigator.pop(ctx, <String, dynamic>{
                              'resource_id': createdResourceId,
                              'name': normalizedName,
                              'description': normalizedDescription,
                              'image': normalizedImage,
                              'price_cents': priceCents,
                              'unit': normalizedUnit,
                              'stock_quantity': stock,
                            });
                          } catch (e) {
                            if (!ctx.mounted) return;
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text('No se pudo guardar material: $e')),
                            );
                            setD(() => saving = false);
                          }
                        },
                  child: Text(
                    createAndSelect ? 'Guardar y cargar' : 'Guardar',
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (result == null) return;

    await _loadMaterialsCatalog();

    if (createAndSelect && mounted) {
      widget.onSelected(
        BusinessInvoiceItem(
          title: (result['name'] ?? 'Material').toString(),
          price: _materialPrice(result),
          qty: 1,
          itemType: 'material',
          resourceId: (result['resource_id'] as num?)?.toInt(),
          description: (result['description'] ?? '').toString(),
          imageUrl: (result['image'] ?? '').toString(),
        ),
      );
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final businessData = ref.watch(businessProvider).value;
    final services = businessData?.services ?? [];
    final events = businessData?.events ?? [];

    final theme = ShadTheme.of(context);
    final bgColor = theme.colorScheme.background;

    final filteredServices = services.where((s) {
      final name = (s['name'] ?? '').toString().toLowerCase();
      return name.contains(_searchQuery.toLowerCase());
    }).toList();

    final filteredEvents = events.where((e) {
      final name = (e['name'] ?? e['title'] ?? '').toString().toLowerCase();
      return name.contains(_searchQuery.toLowerCase());
    }).toList();

    final filteredMaterials = _materials.where((m) {
      final name = (m['name'] ?? '').toString().toLowerCase();
      final description = (m['description'] ?? '').toString().toLowerCase();
      final q = _searchQuery.toLowerCase();
      return name.contains(q) || description.contains(q);
    }).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Drag Handle
          Center(
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: CkColors.neutral300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                AppText.h3('Agregar Concepto'),
                Row(
                  children: [
                    if (_selectedTab == 1)
                      AppButton.ghost(
                        text: 'Crear material',
                        onPressed: () => _showCreateOrEditMaterialDialog(
                          createAndSelect: true,
                        ),
                      )
                    else
                      AppButton.ghost(
                        text: 'Crear manual',
                        onPressed: () {
                          widget.onSelected(BusinessInvoiceItem());
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),

          // Search Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: AppInput.text(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val),
              placeholder: 'Buscar servicios, materiales o eventos...',
              leading: const Icon(HugeIcons.strokeRoundedSearch01, color: CkColors.neutral500),
            ),
          ),

          // Tabs
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                _buildTabButton('Servicios', 0),
                const SizedBox(width: 12),
                _buildTabButton('Materiales', 1),
                const SizedBox(width: 12),
                _buildTabButton('Eventos', 2),
              ],
            ),
          ),
          const Divider(),

          // Content
          Expanded(
            child: _selectedTab == 0
                ? _buildServiceList(filteredServices)
                : _selectedTab == 1
                    ? _buildMaterialList(filteredMaterials)
                    : _buildEventList(filteredEvents),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton(String label, int index) {
    final theme = ShadTheme.of(context);
    final isSelected = _selectedTab == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedTab = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.primary
              : theme.colorScheme.secondary,
          borderRadius: BorderRadius.circular(20),
        ),
        child: AppText.small(
          label,
          color: isSelected
              ? theme.colorScheme.primaryForeground
              : theme.colorScheme.foreground,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  Widget _buildMaterialList(List<Map<String, dynamic>> items) {
    if (_loadingCatalog) {
      return const Center(child: CircularProgressIndicator());
    }
    if (items.isEmpty) {
      return Center(
        child: AppText.p('No hay materiales. Crea uno aqui mismo.', color: CkColors.neutral500),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final name = (item['name'] ?? 'Material').toString();
        final description = (item['description'] ?? '').toString();
        final image = (item['image'] ?? '').toString();
        final price = _materialPrice(item);

        return ListTile(
          onTap: () {
            widget.onSelected(
              BusinessInvoiceItem(
                title: name,
                price: price,
                qty: 1,
                itemType: 'material',
                resourceId: (item['resource_id'] as num?)?.toInt(),
                description: description,
                imageUrl: image,
              ),
            );
          },
          contentPadding: const EdgeInsets.only(bottom: 16),
          leading: image.isNotEmpty
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    image,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: ShadTheme.of(context).colorScheme.secondary,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        HugeIcons.strokeRoundedPackage,
                        color: ShadTheme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                )
              : Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: ShadTheme.of(context).colorScheme.secondary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    HugeIcons.strokeRoundedPackage,
                    color: ShadTheme.of(context).colorScheme.primary,
                  ),
                ),
          title: AppText.p(
            name,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: AppText(
            description.isEmpty ? 'Sin descripcion' : description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: CkColors.neutral500),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppText.p(
                NumberFormat.currency(symbol: '\$').format(price),
                color: CkColors.success500,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Editar material',
                icon: const Icon(HugeIcons.strokeRoundedEdit01, size: 18),
                onPressed: () => _showCreateOrEditMaterialDialog(
                  initial: item,
                  createAndSelect: false,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildServiceList(List<Map<String, dynamic>> items) {
    if (items.isEmpty) {
      return Center(
        child: AppText.p('No hay servicios encontrados', color: CkColors.neutral500),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final name = item['name'] ?? 'Servicio';
        final priceCents = item['price_cents'] ?? 0;
        final price = priceCents / 100.0;
        final description = item['description'] ?? '';

        return ListTile(
          onTap: () {
            widget.onSelected(
              BusinessInvoiceItem(title: name, price: price, qty: 1),
            );
          },
          contentPadding: const EdgeInsets.only(bottom: 16),
          leading: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: ShadTheme.of(context).colorScheme.secondary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              HugeIcons.strokeRoundedPenTool01,
              color: ShadTheme.of(context).colorScheme.primary,
            ),
          ),
          title: AppText.p(
            name,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: AppText(
            description,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: CkColors.neutral500),
          ),
          trailing: AppText.p(
            NumberFormat.currency(symbol: '\$').format(price),
            color: CkColors.success500,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        );
      },
    );
  }

  Widget _buildEventList(List<Map<String, dynamic>> items) {
    if (items.isEmpty) {
      return Center(
        child: AppText.p('No hay eventos encontrados', color: CkColors.neutral500),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final name = item['name'] ?? item['title'] ?? 'Evento';
        dynamic rawPrice =
            item['ticket_price'] ?? item['price'] ?? item['price_cents'] ?? 0;
        double price = 0.0;
        if (rawPrice is int) price = rawPrice / 100.0;
        if (rawPrice is double) price = rawPrice;

        return ListTile(
          onTap: () {
            widget.onSelected(
              BusinessInvoiceItem(title: name, price: price, qty: 1),
            );
          },
          contentPadding: const EdgeInsets.only(bottom: 16),
          leading: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: ShadTheme.of(context).colorScheme.secondary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              HugeIcons.strokeRoundedCalendar01,
              color: ShadTheme.of(context).colorScheme.primary,
            ),
          ),
          title: AppText.p(
            name,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: AppText(
            item['location'] ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: CkColors.neutral500),
          ),
          trailing: AppText.p(
            NumberFormat.currency(symbol: '\$').format(price),
            color: CkColors.success500,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
}

class BusinessInvoiceItem {
  String title;
  int qty;
  double price;
  String itemType;
  int? resourceId;
  String description;
  String imageUrl;

  BusinessInvoiceItem({
    this.title = '',
    this.qty = 1,
    this.price = 0.0,
    this.itemType = 'manual',
    this.resourceId,
    this.description = '',
    this.imageUrl = '',
  });

  double get total => qty * price;
}

// ─── Client Picker Sheet ──────────────────────────────────────────────────────

class _ClientPickerSheet extends StatefulWidget {
  final List<Lead> availableLeads;
  final List<Map<String, dynamic>> directClients;
  final ShadThemeData theme;
  final void Function(int leadId) onLeadSelected;
  final void Function(Map<String, dynamic> client) onClientSelected;

  const _ClientPickerSheet({
    required this.availableLeads,
    required this.directClients,
    required this.theme,
    required this.onLeadSelected,
    required this.onClientSelected,
  });

  @override
  State<_ClientPickerSheet> createState() => _ClientPickerSheetState();
}

class _ClientPickerSheetState extends State<_ClientPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final theme = widget.theme;

    final filteredLeads = q.isEmpty
        ? widget.availableLeads
        : widget.availableLeads.where((l) {
            final name = '${l.clientFirstName} ${l.clientLastName}'.toLowerCase();
            return name.contains(q) || (l.clientPhone?.toLowerCase().contains(q) ?? false);
          }).toList();

    final filteredDirect = q.isEmpty
        ? widget.directClients
        : widget.directClients.where((c) {
            final name = '${c['first_name'] ?? ''} ${c['last_name'] ?? ''}'.toLowerCase();
            final phone = (c['phone'] ?? '').toString().toLowerCase();
            final email = (c['email'] ?? '').toString().toLowerCase();
            return name.contains(q) || phone.contains(q) || email.contains(q);
          }).toList();

    final total = filteredLeads.length + filteredDirect.length;

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      expand: false,
      builder: (_, sc) => Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(children: [
          // Handle
          Container(
            width: 36, height: 4,
            margin: const EdgeInsets.only(top: 12, bottom: 4),
            decoration: BoxDecoration(color: CkColors.neutral400, borderRadius: BorderRadius.circular(2)),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
            child: Row(children: [
              Expanded(child: Text('Seleccionar cliente',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: theme.colorScheme.foreground))),
              Text('$total disponibles',
                style: TextStyle(fontSize: 12, color: theme.colorScheme.mutedForeground)),
            ]),
          ),
          // Search
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: true,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Buscar por nombre, teléfono o email...',
                prefixIcon: const Icon(HugeIcons.strokeRoundedSearch01, size: 18),
                filled: true,
                fillColor: theme.colorScheme.secondary.withValues(alpha: 0.4),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
            ),
          ),
          Divider(height: 1, color: theme.colorScheme.border),
          // List
          Expanded(
            child: total == 0
                ? Center(child: Text('Sin resultados',
                    style: TextStyle(color: theme.colorScheme.mutedForeground)))
                : ListView(controller: sc, children: [
                    if (filteredLeads.isNotEmpty) ...[
                      _sectionHeader('Leads activos', theme),
                      for (final l in filteredLeads) _leadTile(l, theme),
                    ],
                    if (filteredDirect.isNotEmpty) ...[
                      _sectionHeader('Clientes del negocio', theme),
                      for (final c in filteredDirect) _directTile(c, theme),
                    ],
                    const SizedBox(height: 24),
                  ]),
          ),
        ]),
      ),
    );
  }

  Widget _sectionHeader(String label, ShadThemeData theme) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
    child: Text(label.toUpperCase(),
      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
        letterSpacing: 0.9, color: theme.colorScheme.mutedForeground)),
  );

  Widget _leadTile(Lead l, ShadThemeData theme) {
    final name = '${l.clientFirstName} ${l.clientLastName}'.trim();
    return ListTile(
      leading: CircleAvatar(
        radius: 20,
        backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.12),
        backgroundImage: (l.clientImageUrl?.isNotEmpty == true)
            ? CachedNetworkImageProvider(l.clientImageUrl!) : null,
        child: (l.clientImageUrl?.isEmpty ?? true)
            ? Text(name.isNotEmpty ? name[0].toUpperCase() : 'C',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700,
                  color: theme.colorScheme.primary))
            : null,
      ),
      title: Text(name.isEmpty ? 'Sin nombre' : name,
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
          color: theme.colorScheme.foreground)),
      subtitle: l.clientPhone != null
          ? Text(l.clientPhone!, style: TextStyle(fontSize: 12,
              color: theme.colorScheme.mutedForeground))
          : null,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: theme.colorScheme.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text('Lead', style: TextStyle(fontSize: 10,
          color: theme.colorScheme.primary, fontWeight: FontWeight.w600)),
      ),
      onTap: () {
        Navigator.pop(context);
        widget.onLeadSelected(l.id);
      },
    );
  }

  Widget _directTile(Map<String, dynamic> c, ShadThemeData theme) {
    final name = '${c['first_name'] ?? ''} ${c['last_name'] ?? ''}'.trim();
    final phone = c['phone']?.toString() ?? '';
    final email = c['email']?.toString() ?? '';
    final sub = phone.isNotEmpty ? phone : email;
    final imageUrl = (c['profile_url'] ?? c['avatar_url'])?.toString() ?? '';
    const accent = CkColors.success500;

    return ListTile(
      leading: CircleAvatar(
        radius: 20,
        backgroundColor: accent.withValues(alpha: 0.12),
        backgroundImage: imageUrl.isNotEmpty
            ? CachedNetworkImageProvider(imageUrl) : null,
        child: imageUrl.isEmpty
            ? Text(name.isNotEmpty ? name[0].toUpperCase() : 'C',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: accent))
            : null,
      ),
      title: Text(name.isEmpty ? 'Sin nombre' : name,
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
          color: theme.colorScheme.foreground)),
      subtitle: sub.isNotEmpty
          ? Text(sub, style: TextStyle(fontSize: 12,
              color: theme.colorScheme.mutedForeground))
          : null,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Text('Cliente', style: TextStyle(fontSize: 10,
          color: accent, fontWeight: FontWeight.w600)),
      ),
      onTap: () {
        Navigator.pop(context);
        widget.onClientSelected(c);
      },
    );
  }
}
